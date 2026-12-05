"""Native loopback HTTP orchestration over the serialized CUDA contract."""
from std.ffi import external_call
from aesir import (Gemma4CUDASession, Llama3CUDASession, Dp4aConfig, dp4a_config_from_spec, MmvqConfig, mmvq_config_from_spec, LutConfig, lut_config_from_spec, FlashConfig, flash_config_from_spec, SpecConfig, spec_config_from_spec, BatchConfig, batch_config_from_spec,
                   NativeSamplingConfig, ControlledTextSession, GenerationControl,
                   choose_native_cuda_plan, bounded_decimal, monotonic_milliseconds,
                   llama3_memory_plan)
from cli.hardware import parse_device_index, parse_reserve_bytes
from core.sampling_options import with_sampling_option
from core.tool_use import parse_gemma_zero_arg_call
from cli.sampling import sampling_option_name
from cli.native_settings import resolve_native_settings, native_settings_json, load_native_config, native_config_sampling
from cli.interrupts import ChatInterrupts
from cli.model_reference import resolve_model_reference, lease_resolved_model
from cli.storage import DurableModelStore
from cli.service_lifecycle import register_service
from server.local_protocol import FlatJSON, LocalHTTPHead, resolve_request_token_limit, require_loaded_context
from server.local_transport import (OwnedFD, listen_local, accept_local,
                                    accept_local_ready, client_disconnected,
                                    discard_available_input, load_service_key,
                                    receive_head, receive_body, send_local,
                                    send_native_stream_head, send_stream_head, io_errno, wait_io)
from server.api import build_http_response, json_escape_string
from server.service_status import service_liveness, model_readiness
from server.ollama import (OllamaRequest, OllamaShowRequest, OllamaModelInfo, ollama_version,
                           ollama_catalog_tags, ollama_show, ollama_ps,
                           ollama_generate_response, ollama_chat_response,
                           ollama_generate_chunk, ollama_chat_chunk,
                           ollama_done_reason)
from server.openai import OpenAIRequest, OpenAIGate, openai_created_unix


struct GenerateRequest:
    var prompt: String
    var system: String
    var max_tokens: Int
    var timeout_ms: Int
    var stream: Bool
    var sampling: NativeSamplingConfig

    def __init__(out self, body: String, token_limit: Int, timeout_limit: Int,
                 defaults: NativeSamplingConfig = NativeSamplingConfig(),
                 default_system: String = "You are a helpful assistant. Keep answers concise.") raises:
        defaults.validate()
        if default_system.byte_length() > 65536:
            raise Error("Default system prompt exceeds 64 KiB")
        self.prompt = ""
        self.system = default_system
        self.max_tokens = resolve_request_token_limit(0, token_limit)
        self.timeout_ms = timeout_limit
        self.stream = False
        self.sampling = defaults
        var parser = FlatJSON(body)
        var fields = parser.fields()
        for field in fields:
            if field.name == "prompt" or field.name == "system":
                if field.kind != "string" or field.value.byte_length() > 65536:
                    raise Error("Prompt/system must be strings within 64 KiB")
                if field.name == "prompt":
                    self.prompt = field.value
                else:
                    self.system = field.value
            elif field.name == "stream":
                if field.kind != "boolean":
                    raise Error("Generation stream must be a JSON boolean")
                self.stream = field.value == "true"
            else:
                if field.kind != "number":
                    raise Error("Generation controls must be JSON numbers")
                if field.name == "max_tokens":
                    self.max_tokens = bounded_decimal(field.value)
                elif field.name == "timeout_ms":
                    self.timeout_ms = bounded_decimal(field.value)
                elif field.name == "temperature" or field.name == "seed":
                    self.sampling = with_sampling_option(self.sampling, field.name, field.value)
                elif field.name == "top_k":
                    self.sampling = with_sampling_option(self.sampling, "top-k", field.value)
                elif field.name == "top_p":
                    self.sampling = with_sampling_option(self.sampling, "top-p", field.value)
                elif field.name == "min_p":
                    self.sampling = with_sampling_option(self.sampling, "min-p", field.value)
                elif field.name == "repeat_penalty":
                    self.sampling = with_sampling_option(self.sampling, "repeat-penalty", field.value)
                else:
                    raise Error("Unknown generation field")
        if self.prompt.byte_length() == 0:
            raise Error("Generation requires a nonempty prompt")
        if self.max_tokens < 1:
            raise Error("Generation token count must be positive")
        self.max_tokens = resolve_request_token_limit(self.max_tokens, token_limit)
        if self.timeout_ms < 1 or self.timeout_ms > timeout_limit:
            raise Error("Generation deadline exceeds service limit")
        self.sampling.validate()


def local_response(code: Int, body: String, ollama: Bool = False,
                   content_type: String = "application/json",
                   preserve_body: Bool = False) -> String:
    var reason = String("Error")
    if code == 200:
        reason = "OK"
    elif code == 400:
        reason = "Bad Request"
    elif code == 401:
        reason = "Unauthorized"
    elif code == 403:
        reason = "Forbidden"
    elif code == 404:
        reason = "Not Found"
    elif code == 405:
        reason = "Method Not Allowed"
    elif code == 408:
        reason = "Request Timeout"
    elif code == 411:
        reason = "Length Required"
    elif code == 413:
        reason = "Content Too Large"
    elif code == 415:
        reason = "Unsupported Media Type"
    elif code == 422:
        reason = "Unprocessable Content"
    elif code == 500:
        reason = "Internal Server Error"
    elif code == 503:
        reason = "Service Unavailable"
    elif code == 504:
        reason = "Gateway Timeout"
    var payload = body
    if code != 200 and not preserve_body:
        if ollama:
            payload = "{\"error\":\"" + reason + "\"}"
        else:
            payload = "{\"error\":{\"code\":" + String(code) + ",\"message\":\"" + reason + "\"}}"
    var response = build_http_response(
        code, reason, content_type if code == 200 else "application/json", payload
    )
    var extra = String("Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\n")
    if code == 401:
        extra += "WWW-Authenticate: Bearer\r\n"
    elif code == 503:
        extra += "Retry-After: 1\r\n"
    return response.replace("Connection: close\r\n", extra + "Connection: close\r\n")


struct PendingClient:
    var client: OwnedFD
    var admitted_ms: Int

    def __init__(out self, var owned: OwnedFD, admitted_ms: Int):
        self.client = owned^
        self.admitted_ms = admitted_ms

    def detach(mut self) raises -> OwnedFD:
        var fd = self.client.fd
        self.client.fd = -1
        return OwnedFD(fd)


def admit_pending(listener: Int32, mut pending: List[PendingClient],
                  queue_limit: Int, queue_timeout_ms: Int, io_timeout_ms: Int,
                  interrupt_fd: Int, ollama: Bool,
                  expired_undelivered: Int = 0) raises -> Int:
    """FIFO admission at decoder boundaries, with bounded work per probe.

    Counts expired-slot 503 sends that fail to deliver and reports
    "[queue expired_undelivered=N]" after the sweep when N > 0. The running
    count is returned so callers may thread it back in across sweeps; the
    default keeps all existing call sites compatible.
    """
    var undelivered = expired_undelivered
    var index = 0
    while index < len(pending):
        if client_disconnected(pending[index].client.fd):
            print("[queue cancelled slot=" + String(index) + "]")
            _ = pending.pop(index)
        elif monotonic_milliseconds() - pending[index].admitted_ms >= queue_timeout_ms:
            try:
                discard_available_input(pending[index].client.fd)
                send_local(pending[index].client.fd, local_response(503, "", ollama),
                           min(io_timeout_ms, 500), interrupt_fd)
            except:
                undelivered += 1
            _ = pending.pop(index)
            print("[queue expired]")
        else:
            index += 1
    if undelivered > 0:
        print("[queue expired_undelivered=" + String(undelivered) + "]")
    for _ in range(16):
        var fd = accept_local_ready(listener)
        if fd < 0:
            break
        if len(pending) >= queue_limit:
            try:
                discard_available_input(fd)
                send_local(fd, local_response(503, "", ollama),
                           min(io_timeout_ms, 500), interrupt_fd)
                print("[queue rejected status=503]")
            except:
                print("[queue rejection_not_delivered]")
            _ = external_call["close", Int32](fd)
        else:
            var incoming = OwnedFD(fd)
            pending.append(PendingClient(incoming^, monotonic_milliseconds()))
            print("[queue admitted depth=" + String(len(pending)) + "]")
        _ = external_call["fflush", Int32](Int(0))
    return undelivered


def next_client(listener: Int32, mut pending: List[PendingClient],
                interrupt_fd: Int) raises -> PendingClient:
    if len(pending) > 0:
        return pending.pop(0)
    return PendingClient(accept_local(listener, interrupt_fd), monotonic_milliseconds())


def ollama_model_matches(requested: String, loaded: String) -> Bool:
    return requested == loaded or (":" not in requested and requested + ":latest" == loaded)


def ollama_catalog_models(model_store: String,
                          loaded: OllamaModelInfo) raises -> List[OllamaModelInfo]:
    """Read the current registered weight manifests, not a startup snapshot."""
    var models = List[OllamaModelInfo]()
    for manifest in DurableModelStore(model_store).list_models():
        var name = manifest.name + ":" + manifest.tag
        if manifest.digest.startswith("sha256:") and manifest.size_bytes > 0:
            var same_resident_blob = (name == loaded.name and
                                      manifest.digest == loaded.digest and
                                      manifest.size_bytes == loaded.size_bytes)
            models.append(OllamaModelInfo(
                name, manifest.digest, manifest.size_bytes,
                manifest.quantization,
                manifest.modified_time if manifest.modified_time != "unknown"
                    else "1970-01-01T00:00:00Z",
                manifest.modelfile_content,
                loaded.family if same_resident_blob else "unknown",
                loaded.parameter_size if same_resident_blob else "unknown",
            ))
    return models^


def openai_catalog_names(catalog: List[OllamaModelInfo]) -> List[String]:
    var names = List[String]()
    for model in catalog:
        names.append(model.name)
    return names^


# Long-prompt watching (Janas road J-059) -- host contract for
# this server surface. The progress account lives in
# core/prompt_progress.mojo: plan_prompt_progress() states a
# prompt read's shape under the pre-registered discipline
# (watched iff >= 1024 prompt tokens AND >= 4 chunks;
# boundary-only records; a 10% step throttle, at most 10
# records per read; the final 100% record exactly once),
# progress_record() states one chunk boundary (the caller's
# monotonic elapsed ms rides as the O2 timestamp), and
# render_progress_event() renders one record as the flat JSON
# object a streaming route sends as one NDJSON line (native /
# Ollama routes) or one SSE data payload (OpenAI route)
# between the stream head and the first generated chunk.
# The wiring this contract names: the session gains a
# progress sink that serve_loaded supplies before begin_turn;
# the session's begin_turn loop takes one record per boundary
# (width 1, or 4 on the admitted tile) and hands emitted
# records to the sink; the route sends each event as it
# arrives, BEFORE the decode loop. That wiring does NOT exist
# yet and this slice does not fake it: today begin_turn blocks
# for the whole read, the stream head on every route is sent
# only after it returns, and the only prefill figure served
# is the native route's after-the-fact timings_ms total -- a
# streaming client sits in silence for the whole read, which
# is exactly the gap J-059 names and J-107 builds against
# this contract. See docs/janas/J059_LONG_PROMPT_WATCHING.md.


def serve_loaded[T: ControlledTextSession](mut session: T, port: Int, key: String,
        profile: String, context: Int, token_limit: Int, timeout_ms: Int,
        io_timeout_ms: Int, interrupt_fd: Int, ollama: Bool,
        model: OllamaModelInfo, model_store: String, loaded_from_catalog: Bool,
        device_bytes: Int, sampling_defaults: NativeSamplingConfig = NativeSamplingConfig(),
        system_defaults: String = "", has_system_defaults: Bool = False,
        queue_limit: Int = 4, queue_timeout_ms: Int = 30000,
        prefix_cache: Bool = False, prefill_batch: Int = 1) raises:
    sampling_defaults.validate()
    var listener = listen_local(port)
    var owner = register_service(model_store, port, model.name, model.digest,
                                 "ollama" if ollama else "native")
    var stop = GenerationControl(0, interrupt_fd)
    var sequence = 0
    var pending = List[PendingClient]()
    print(("Ollama-compatible" if ollama else "Native") + " inference ready at http://127.0.0.1:" + String(port) +
          "; authentication=" + ("none-loopback-only" if ollama else "required") + "; backend=cuda; profile=" + profile +
          "; concurrency=1; queue_limit=" + String(queue_limit) +
          "; queue_timeout_ms=" + String(queue_timeout_ms) +
          "; context=" + String(context) + "; max_tokens=" + String(token_limit))
    _ = external_call["fflush", Int32](Int(0))
    while stop.stop_reason() == "":
        try:
            var next = next_client(listener.fd, pending, interrupt_fd)
            var queued_ms = monotonic_milliseconds() - next.admitted_ms
            var client = next.detach()
            if queued_ms >= queue_timeout_ms:
                try:
                    discard_available_input(client.fd)
                    send_local(client.fd, local_response(503, "", ollama),
                               min(io_timeout_ms, 500), interrupt_fd)
                except:
                    pass
                continue
            sequence += 1
            var start = monotonic_milliseconds()
            var status = 400
            var body = String("")
            var content_type = String("application/json")
            var receiving = True
            var generation_started = False
            var response_started = False
            var preserve_status_body = False
            var stream_kind = String("")
            try:
                var deadline = start + io_timeout_ms
                var head = LocalHTTPHead(receive_head(client.fd, deadline, interrupt_fd), port, key, not ollama)
                status = head.status
                if status == 200:
                    if ollama and head.method == "GET" and head.path == "/api/version":
                        body = ollama_version()
                    elif ollama and head.method == "GET" and head.path == "/api/tags":
                        status = 503
                        body = ollama_catalog_tags(ollama_catalog_models(model_store, model))
                        status = 200
                    elif ollama and head.method == "GET" and head.path == "/api/ps":
                        body = ollama_ps(model, device_bytes, context)
                    elif ollama and head.method == "POST" and head.path == "/api/show":
                        status = 400
                        var raw = receive_body(client.fd, head.length, deadline, interrupt_fd)
                        receiving = False
                        var request = OllamaShowRequest(raw)
                        status = 503
                        var shown = False
                        for listed in ollama_catalog_models(model_store, model):
                            if ollama_model_matches(request.model, listed.name):
                                var resident = (listed.name == model.name and
                                                listed.digest == model.digest and
                                                listed.size_bytes == model.size_bytes)
                                body = ollama_show(listed, context if resident else 0, resident)
                                status = 200
                                shown = True
                                break
                        if not shown:
                            status = 404
                    elif ollama and head.method == "POST" and (head.path == "/api/generate" or head.path == "/api/chat"):
                        status = 400
                        var raw = receive_body(client.fd, head.length, deadline, interrupt_fd)
                        receiving = False
                        var request = OllamaRequest(raw, sampling_defaults, system_defaults)
                        if not ollama_model_matches(request.model, model.name):
                            status = 404
                        elif head.path == "/api/generate" and request.has_messages:
                            status = 400
                        elif head.path == "/api/chat" and request.has_prompt:
                            status = 400
                        elif head.path == "/api/generate" and (not request.has_prompt or request.prompt.byte_length() == 0):
                            status = 400
                        elif head.path == "/api/chat" and not request.has_messages:
                            status = 400
                        else:
                            require_loaded_context(request.num_ctx, context)
                            var request_tokens = resolve_request_token_limit(request.num_predict, token_limit)
                            session.reset()
                            session.configure_sampling(request.sampling)
                            session.configure_control(timeout_ms, interrupt_fd)
                            status = 422
                            generation_started = True
                            var prompt = request.prompt if head.path == "/api/generate" else request.chat_prompt
                            session.begin_turn(prompt, request.system, request_tokens)
                            print("[request=" + String(sequence) + " phase=generation]")
                            _ = external_call["fflush", Int32](Int(0))
                            var answer = String("")
                            status = 500
                            if request.stream:
                                response_started = True
                                stream_kind = "ollama"
                                send_stream_head(client.fd, "application/x-ndjson", io_timeout_ms, interrupt_fd)
                            while session.status().generating:
                                var chunk = session.next_chunk()
                                _ = admit_pending(listener.fd, pending, queue_limit, queue_timeout_ms, io_timeout_ms, interrupt_fd, ollama)
                                answer += chunk
                                if answer.byte_length() > 1048576:
                                    _ = session.cancel()
                                    status = 413
                                    raise Error("Native response exceeded 1 MiB")
                                if request.stream and chunk.byte_length() > 0:
                                    send_local(client.fd,
                                        ollama_generate_chunk(model.name, chunk)
                                        if head.path == "/api/generate"
                                        else ollama_chat_chunk(model.name, chunk),
                                        io_timeout_ms, interrupt_fd)
                            var state = session.status()
                            if state.finish_reason == "timeout":
                                raise Error("Ollama generation deadline exceeded")
                            var elapsed = monotonic_milliseconds() - start
                            if head.path == "/api/generate":
                                body = ollama_generate_response(model.name, "" if request.stream else answer, state.finish_reason, state.prompt_tokens, state.generated_tokens, elapsed)
                            else:
                                body = ollama_chat_response(model.name, "" if request.stream else answer, state.finish_reason, state.prompt_tokens, state.generated_tokens, elapsed)
                            if request.stream:
                                send_local(client.fd, body + "\n", io_timeout_ms, interrupt_fd)
                            status = 200
                    elif head.method == "GET" and head.path == "/v1/models":
                        status = 503
                        var current_catalog = ollama_catalog_models(model_store, model)
                        var names = openai_catalog_names(current_catalog)
                        if not loaded_from_catalog and model.name not in names:
                            names.append(model.name)
                        body = OpenAIGate.format_model_catalog(
                            names, openai_created_unix()
                        )
                        status = 200
                    elif head.method == "POST" and (head.path == "/v1/chat/completions" or head.path == "/v1/completions"):
                        status = 400
                        var raw = receive_body(client.fd, head.length, deadline, interrupt_fd)
                        receiving = False
                        var request = OpenAIRequest(raw, sampling_defaults, system_defaults)
                        if not ollama_model_matches(request.model, model.name):
                            status = 404
                        elif head.path == "/v1/chat/completions" and request.has_prompt:
                            status = 400
                        elif head.path == "/v1/completions" and request.has_messages:
                            status = 400
                        elif head.path == "/v1/chat/completions" and not request.has_messages:
                            status = 400
                        elif head.path == "/v1/completions" and request.prompt.byte_length() == 0:
                            status = 400
                        else:
                            var request_tokens = resolve_request_token_limit(request.max_tokens, token_limit)
                            session.reset()
                            session.configure_sampling(request.sampling)
                            session.configure_output(request.output_mode)
                            session.configure_tool(request.tool_name, request.tool_description)
                            session.configure_control(timeout_ms, interrupt_fd)
                            status = 422
                            generation_started = True
                            var prompt = (
                                request.chat_prompt
                                if head.path == "/v1/chat/completions"
                                else request.prompt
                            )
                            session.begin_turn(prompt, request.system, request_tokens)
                            print("[request=" + String(sequence) + " phase=generation]")
                            _ = external_call["fflush", Int32](Int(0))
                            var answer = String("")
                            var tool_block_complete = False
                            status = 500
                            var created = openai_created_unix()
                            var request_id = "cmpl-aesir-" + String(sequence)
                            if request.stream:
                                response_started = True
                                stream_kind = "openai"
                                send_stream_head(client.fd, "text/event-stream", io_timeout_ms, interrupt_fd)
                                if head.path == "/v1/chat/completions":
                                    send_local(client.fd, OpenAIGate.format_chat_role_chunk(
                                        request_id, created, model.name), io_timeout_ms, interrupt_fd)
                            while session.status().generating:
                                var chunk = session.next_chunk()
                                _ = admit_pending(listener.fd, pending, queue_limit, queue_timeout_ms, io_timeout_ms, interrupt_fd, ollama)
                                answer += chunk
                                if answer.byte_length() > 1048576:
                                    _ = session.cancel()
                                    status = 413
                                    raise Error("Native response exceeded 1 MiB")
                                if request.tool_name != "" and "<tool_call|>" in answer:
                                    if not answer.endswith("<tool_call|>"):
                                        _ = session.cancel()
                                        raise Error("Gemma tool-call terminator has trailing output")
                                    answer += session.cancel()
                                    tool_block_complete = True
                                    break
                                if request.stream and chunk.byte_length() > 0:
                                    send_local(client.fd,
                                        OpenAIGate.format_chat_chunk(request_id, created, model.name, chunk)
                                        if head.path == "/v1/chat/completions"
                                        else OpenAIGate.format_completion_chunk(request_id, created, model.name, chunk, ""),
                                        io_timeout_ms, interrupt_fd)
                            var state = session.status()
                            if state.finish_reason == "timeout":
                                raise Error("OpenAI generation deadline exceeded")
                            if request.output_mode == "json_boolean" and (
                                    state.finish_reason != "eos" or
                                    (answer != "true" and answer != "false")):
                                raise Error("Structured output ended without a complete JSON boolean")
                            if request.tool_name != "" and (
                                    "<|tool_call>" in answer or "<tool_call|>" in answer):
                                if not tool_block_complete:
                                    raise Error("Gemma tool-call block is incomplete")
                                var tool_call = parse_gemma_zero_arg_call(answer, request.tool_name)
                                body = OpenAIGate.format_chat_tool_completion(
                                    request_id, created, model.name,
                                    "call-aesir-" + String(created) + "-" + String(sequence) + "-0",
                                    tool_call.name, tool_call.arguments_json,
                                    state.prompt_tokens, state.generated_tokens)
                            else:
                                var finish = ollama_done_reason(state.finish_reason)
                                if request.stream:
                                    send_local(client.fd,
                                        OpenAIGate.format_chat_chunk(request_id, created, model.name, "", finish)
                                        if head.path == "/v1/chat/completions"
                                        else OpenAIGate.format_completion_chunk(request_id, created, model.name, "", finish),
                                        io_timeout_ms, interrupt_fd)
                                    send_local(client.fd, "data: [DONE]\n\n", io_timeout_ms, interrupt_fd)
                                elif head.path == "/v1/chat/completions":
                                    body = OpenAIGate.format_chat_completion(
                                        request_id, created, model.name, answer, finish,
                                        state.prompt_tokens, state.generated_tokens,
                                    )
                                else:
                                    body = OpenAIGate.format_completion(
                                        request_id, created, model.name, answer, finish,
                                        state.prompt_tokens, state.generated_tokens,
                                    )
                            status = 200
                    elif not ollama and head.method == "GET" and head.path == "/health":
                        body = "{\"status\":\"" + ("ready" if session.status().healthy else "failed") + "\",\"backend\":\"cuda\",\"cpu_offload\":0,\"profile\":\"" + profile + "\",\"context\":" + String(context)
                        body += ",\"model\":\"" + json_escape_string(model.name) + "\",\"model_digest\":\"" + json_escape_string(model.digest) + "\",\"max_tokens\":" + String(token_limit)
                        body += ",\"generation_timeout_ms\":" + String(timeout_ms) + ",\"capabilities\":{\"text_generation\":true,\"embeddings\":false,\"exact_prefix_reuse\":" + ("true" if prefix_cache else "false") + "},\"prefill_batch\":" + String(prefill_batch) + ",\"queue_limit\":" + String(queue_limit) + "}"
                    elif not ollama and head.method == "GET" and head.path == "/health/live":
                        body = service_liveness()
                    elif not ollama and head.method == "GET" and head.path == "/health/ready":
                        var ready = session.status().healthy
                        body = model_readiness(ready, model.name, model.digest, profile, context)
                        status = 200 if ready else 503
                        preserve_status_body = True
                    elif not ollama and head.method == "POST" and head.path == "/v1/generate":
                        status = 400
                        var raw = receive_body(client.fd, head.length, deadline, interrupt_fd)
                        receiving = False
                        var request = GenerateRequest(raw, token_limit, timeout_ms, sampling_defaults,
                            system_defaults if has_system_defaults else "You are a helpful assistant. Keep answers concise.")
                        session.reset()
                        session.configure_sampling(request.sampling)
                        session.configure_control(request.timeout_ms, interrupt_fd)
                        status = 422
                        generation_started = True
                        var prefill_started_ms = monotonic_milliseconds()
                        session.begin_turn(request.prompt, request.system, request.max_tokens)
                        var prefill_elapsed_ms = monotonic_milliseconds() - prefill_started_ms
                        print("[request=" + String(sequence) + " phase=generation]")
                        _ = external_call["fflush", Int32](Int(0))
                        var answer = String("")
                        status = 500
                        if request.stream:
                            response_started = True
                            stream_kind = "native"
                            send_native_stream_head(client.fd, io_timeout_ms, interrupt_fd)
                        var decode_started_ms = monotonic_milliseconds()
                        while session.status().generating:
                            var chunk = session.next_chunk()
                            _ = admit_pending(listener.fd, pending, queue_limit, queue_timeout_ms, io_timeout_ms, interrupt_fd, ollama)
                            answer += chunk
                            if answer.byte_length() > 1048576:
                                _ = session.cancel()
                                status = 413
                                raise Error("Native response exceeded 1 MiB")
                            if request.stream and chunk.byte_length() > 0:
                                send_local(client.fd, "{\"text\":\"" + json_escape_string(chunk) + "\",\"done\":false}\n", io_timeout_ms, interrupt_fd)
                        var decode_elapsed_ms = monotonic_milliseconds() - decode_started_ms
                        var state = session.status()
                        if request.stream:
                            send_local(client.fd, "{\"text\":\"\",\"done\":true,\"finish_reason\":\"" + state.finish_reason + "\",\"prompt_tokens\":" + String(state.prompt_tokens) + ",\"generated_tokens\":" + String(state.generated_tokens) + ",\"context_used\":" + String(state.position) + ",\"backend\":\"cuda\",\"cpu_offload\":0,\"model\":\"" + json_escape_string(model.name) + "\",\"model_digest\":\"" + json_escape_string(model.digest) + "\",\"timings_ms\":{\"prefill\":" + String(prefill_elapsed_ms) + ",\"decode\":" + String(decode_elapsed_ms) + "}}\n", io_timeout_ms, interrupt_fd)
                        else:
                            body = "{\"text\":\"" + json_escape_string(answer) + "\",\"finish_reason\":\"" + state.finish_reason + "\",\"prompt_tokens\":" + String(state.prompt_tokens) + ",\"generated_tokens\":" + String(state.generated_tokens) + ",\"context_used\":" + String(state.position) + ",\"backend\":\"cuda\",\"cpu_offload\":0,\"model\":\"" + json_escape_string(model.name) + "\",\"model_digest\":\"" + json_escape_string(model.digest) + "\",\"timings_ms\":{\"prefill\":" + String(prefill_elapsed_ms) + ",\"decode\":" + String(decode_elapsed_ms) + "}}"
                        status = 200
                    else:
                        status = 404
            except error:
                if session.status().generating:
                    try:
                        _ = session.cancel()
                    except:
                        pass
                # Never echo credentials, request contents, paths or driver errors.
                if receiving and "deadline" in String(error):
                    status = 408
                elif not session.status().healthy or session.status().generating:
                    status = 500
                elif generation_started and session.status().finish_reason == "timeout":
                    status = 504
                if response_started:
                    try:
                        var message = "Gateway Timeout" if status == 504 else ("Content Too Large" if status == 413 else "Internal Server Error")
                        if stream_kind == "openai":
                            var kind = "timeout_error" if status == 504 else ("response_limit_error" if status == 413 else "server_error")
                            send_local(client.fd, "data: {\"error\":{\"message\":\"" + message + "\",\"type\":\"" + kind + "\"}}\n\n", io_timeout_ms, interrupt_fd)
                        elif stream_kind == "ollama":
                            send_local(client.fd, "{\"error\":\"" + message + "\"}\n", io_timeout_ms, interrupt_fd)
                        elif stream_kind == "native":
                            send_local(client.fd, "{\"error\":{\"code\":" + String(status) + ",\"message\":\"" + message + "\"}}\n", io_timeout_ms, interrupt_fd)
                    except:
                        pass
            if not response_started:
                try:
                    send_local(client.fd, local_response(status, body, ollama, content_type, preserve_status_body), io_timeout_ms, interrupt_fd)
                except:
                    # Disconnects/slow readers cannot poison a healthy session.
                    print("[request=" + String(sequence) + " response=not_delivered]")
            print("[request=" + String(sequence) + " status=" + String(status) +
                  " elapsed_ms=" + String(monotonic_milliseconds() - start) + "]")
            _ = external_call["fflush", Int32](Int(0))
            _ = client
            if not session.status().healthy or session.status().generating:
                # A failed or timed-out request fails that request only.
                # Best-effort recovery: cancel any generation the error
                # path left running, then keep serving. A session that
                # stays unusable fails later requests individually at
                # reset/begin_turn; the process must not die with it.
                if session.status().generating:
                    try:
                        _ = session.cancel()
                    except:
                        pass
                print("[service] session failure isolated to request " + String(sequence) + "; service continues")
                _ = external_call["fflush", Int32](Int(0))
        except:
            if stop.stop_reason() != "":
                break
            raise
    print("Native inference service stopped")
    _ = listener
    _ = owner



struct HeldOllamaRequest:
    var client: OwnedFD
    var path: String
    var request: OllamaRequest

    def __init__(out self, var owned: OwnedFD, path: String, var request: OllamaRequest):
        self.client = owned^
        self.path = path
        self.request = request^


def batch_sampling_equal(a: NativeSamplingConfig, b: NativeSamplingConfig) -> Bool:
    return (a.temperature == b.temperature and a.top_k == b.top_k
            and a.top_p == b.top_p and a.min_p == b.min_p
            and a.repetition_penalty == b.repetition_penalty
            and a.repeat_last_n == b.repeat_last_n and a.seed == b.seed)


def batch_admissible(request: OllamaRequest) -> Bool:
    """A request may join a batch round only if the shared-sampler
    discipline holds for it: repetition penalty 1 (the sampler
    history is session-shared and numerically inert only at
    penalty 1) and non-streaming (a round answers whole)."""
    return request.sampling.repetition_penalty == 1 and not request.stream


# B-1 TRANSPORT NOTE (found bug, recorded in BATCHED_SERVING_SLICE.md):
# from the batched handler's frame, EVERY called send helper -- the
# shared send_local, a local copy, an @always_inline copy, and a
# one-send probe -- fails with EBADF at the send syscall, although
# the fd verifies open (recv-peek) in the caller and the callee,
# and the identical send expression written inline in the owning
# function succeeds. Sends on this surface are therefore written
# as inline loops at each site (same semantics as send_local:
# poll writable, drain, retry EINTR/EAGAIN). receive_head /
# receive_body calls from the same frames are unaffected.



def batch_handle_client(var client: OwnedFD, port: Int, io_timeout_ms: Int,
        interrupt_fd: Int, model: OllamaModelInfo, model_store: String,
        device_bytes: Int, context: Int,
        sampling_defaults: NativeSamplingConfig, system_defaults: String,
        has_system_defaults: Bool, read_deadline_ms: Int,
        mut session: Gemma4CUDASession, token_limit: Int, timeout_ms: Int,
        mut round_slots: List[HeldOllamaRequest],
        mut held: List[HeldOllamaRequest],
        seed_sampling: NativeSamplingConfig, have_seed: Bool) raises -> Bool:
    """Read one connected client and route it: GET surfaces answer
    inline; an admissible generate/chat request joins the round
    (as seed when the round is empty, else only on identical
    sampling); anything else is held for the single-sequence path.
    Returns True when the client seeded the round."""
    var deadline = monotonic_milliseconds() + read_deadline_ms
    var head = LocalHTTPHead(receive_head(client.fd, deadline, interrupt_fd), port, "", False)
    if head.status != 200:
        var _sdata0 = local_response(head.status, "", True)
        var _sbytes0 = _sdata0.as_bytes()
        var _soff0 = 0
        var _sdead0 = monotonic_milliseconds() + io_timeout_ms
        while _soff0 < len(_sbytes0):
            wait_io(client.fd, 4, _sdead0, interrupt_fd)
            var _sn0 = external_call["send", Int64](client.fd, _sbytes0.unsafe_ptr().unsafe_offset(_soff0).unsafe_bitcast[Int8](), len(_sbytes0) - _soff0, 16384)
            if _sn0 < 0 and (io_errno() == 4 or io_errno() == 11):
                continue
            if _sn0 <= 0:
                raise Error("Client closed during HTTP response")
            _soff0 += Int(_sn0)
        _ = _sbytes0
        return False
    if head.method == "GET" and head.path == "/api/version":
        var _sdata1 = local_response(200, ollama_version(), True)
        var _sbytes1 = _sdata1.as_bytes()
        var _soff1 = 0
        var _sdead1 = monotonic_milliseconds() + io_timeout_ms
        while _soff1 < len(_sbytes1):
            wait_io(client.fd, 4, _sdead1, interrupt_fd)
            var _sn1 = external_call["send", Int64](client.fd, _sbytes1.unsafe_ptr().unsafe_offset(_soff1).unsafe_bitcast[Int8](), len(_sbytes1) - _soff1, 16384)
            if _sn1 < 0 and (io_errno() == 4 or io_errno() == 11):
                continue
            if _sn1 <= 0:
                raise Error("Client closed during HTTP response")
            _soff1 += Int(_sn1)
        _ = _sbytes1
        return False
    if head.method == "GET" and head.path == "/api/tags":
        var _sdata2 = local_response(200, ollama_catalog_tags(ollama_catalog_models(model_store, model)), True)
        var _sbytes2 = _sdata2.as_bytes()
        var _soff2 = 0
        var _sdead2 = monotonic_milliseconds() + io_timeout_ms
        while _soff2 < len(_sbytes2):
            wait_io(client.fd, 4, _sdead2, interrupt_fd)
            var _sn2 = external_call["send", Int64](client.fd, _sbytes2.unsafe_ptr().unsafe_offset(_soff2).unsafe_bitcast[Int8](), len(_sbytes2) - _soff2, 16384)
            if _sn2 < 0 and (io_errno() == 4 or io_errno() == 11):
                continue
            if _sn2 <= 0:
                raise Error("Client closed during HTTP response")
            _soff2 += Int(_sn2)
        _ = _sbytes2
        return False
    if head.method == "GET" and head.path == "/api/ps":
        var _sdata3 = local_response(200, ollama_ps(model, device_bytes, context), True)
        var _sbytes3 = _sdata3.as_bytes()
        var _soff3 = 0
        var _sdead3 = monotonic_milliseconds() + io_timeout_ms
        while _soff3 < len(_sbytes3):
            wait_io(client.fd, 4, _sdead3, interrupt_fd)
            var _sn3 = external_call["send", Int64](client.fd, _sbytes3.unsafe_ptr().unsafe_offset(_soff3).unsafe_bitcast[Int8](), len(_sbytes3) - _soff3, 16384)
            if _sn3 < 0 and (io_errno() == 4 or io_errno() == 11):
                continue
            if _sn3 <= 0:
                raise Error("Client closed during HTTP response")
            _soff3 += Int(_sn3)
        _ = _sbytes3
        return False
    if head.method == "POST" and (head.path == "/api/generate" or head.path == "/api/chat"):
        var raw = receive_body(client.fd, head.length, deadline, interrupt_fd)
        var request = OllamaRequest(raw, sampling_defaults, system_defaults if has_system_defaults else "")
        if not ollama_model_matches(request.model, model.name):
            var _sdata4 = local_response(404, "", True)
            var _sbytes4 = _sdata4.as_bytes()
            var _soff4 = 0
            var _sdead4 = monotonic_milliseconds() + io_timeout_ms
            while _soff4 < len(_sbytes4):
                wait_io(client.fd, 4, _sdead4, interrupt_fd)
                var _sn4 = external_call["send", Int64](client.fd, _sbytes4.unsafe_ptr().unsafe_offset(_soff4).unsafe_bitcast[Int8](), len(_sbytes4) - _soff4, 16384)
                if _sn4 < 0 and (io_errno() == 4 or io_errno() == 11):
                    continue
                if _sn4 <= 0:
                    raise Error("Client closed during HTTP response")
                _soff4 += Int(_sn4)
            _ = _sbytes4
            return False
        if (head.path == "/api/generate" and request.has_messages) or (head.path == "/api/chat" and not request.has_messages) or (head.path == "/api/generate" and not request.has_prompt):
            var _sdata5 = local_response(400, "", True)
            var _sbytes5 = _sdata5.as_bytes()
            var _soff5 = 0
            var _sdead5 = monotonic_milliseconds() + io_timeout_ms
            while _soff5 < len(_sbytes5):
                wait_io(client.fd, 4, _sdead5, interrupt_fd)
                var _sn5 = external_call["send", Int64](client.fd, _sbytes5.unsafe_ptr().unsafe_offset(_soff5).unsafe_bitcast[Int8](), len(_sbytes5) - _soff5, 16384)
                if _sn5 < 0 and (io_errno() == 4 or io_errno() == 11):
                    continue
                if _sn5 <= 0:
                    raise Error("Client closed during HTTP response")
                _soff5 += Int(_sn5)
            _ = _sbytes5
            return False
        require_loaded_context(request.num_ctx, context)
        if batch_admissible(request) and (not have_seed or batch_sampling_equal(request.sampling, seed_sampling)):
            var seeded = not have_seed
            round_slots.append(HeldOllamaRequest(client^, head.path, request^))
            return seeded
        if not have_seed and not batch_admissible(request):
            batch_serve_single(session, HeldOllamaRequest(client^, head.path, request^), model, context, token_limit, timeout_ms, io_timeout_ms, interrupt_fd)
            return False
        held.append(HeldOllamaRequest(client^, head.path, request^))
        return False
    var _sdata6 = local_response(404, "", True)
    var _sbytes6 = _sdata6.as_bytes()
    var _soff6 = 0
    var _sdead6 = monotonic_milliseconds() + io_timeout_ms
    while _soff6 < len(_sbytes6):
        wait_io(client.fd, 4, _sdead6, interrupt_fd)
        var _sn6 = external_call["send", Int64](client.fd, _sbytes6.unsafe_ptr().unsafe_offset(_soff6).unsafe_bitcast[Int8](), len(_sbytes6) - _soff6, 16384)
        if _sn6 < 0 and (io_errno() == 4 or io_errno() == 11):
            continue
        if _sn6 <= 0:
            raise Error("Client closed during HTTP response")
        _soff6 += Int(_sn6)
    _ = _sbytes6
    return False


def serve_batched_gemma4(mut session: Gemma4CUDASession, port: Int,
        context: Int, token_limit: Int, timeout_ms: Int,
        io_timeout_ms: Int, interrupt_fd: Int,
        model: OllamaModelInfo, model_store: String, device_bytes: Int,
        sampling_defaults: NativeSamplingConfig,
        system_defaults: String, has_system_defaults: Bool,
        batch_size: Int) raises:
    """B-1 batched Ollama surface (Gemma 4 only): co-scheduled
    rounds of up to batch_size independent chat/generate requests
    through the session's batch_generate. The first request seeds
    a round; a short grace window collects concurrent arrivals
    with IDENTICAL sampling; the round decodes in lockstep through
    one engine instance. A short round is padded with a duplicate
    of the seed request whose outcomes are discarded (rows are
    independent regions; a duplicate cannot contaminate). Requests
    that cannot join a round (streaming, repetition penalty != 1,
    different sampling) are held and served afterwards through the
    ordinary single-sequence path, in arrival order. Elapsed per
    response is the whole-round elapsed (the G2 floor
    convention)."""
    var listener = listen_local(port)
    var owner = register_service(model_store, port, model.name, model.digest, "ollama")
    var stop = GenerationControl(0, interrupt_fd)
    var pending = List[PendingClient]()
    var held = List[HeldOllamaRequest]()
    print("Ollama-compatible BATCHED inference ready at http://127.0.0.1:" + String(port) +
          "; backend=cuda; profile=gemma4; batch_size=" + String(batch_size) +
          "; grace_ms=1500; context=" + String(context) + "; max_tokens=" + String(token_limit) +
          "; " + session.batch.description())
    _ = external_call["fflush", Int32](Int(0))
    while stop.stop_reason() == "":
        var round_slots = List[HeldOllamaRequest]()
        var seeded = False
        while not seeded and stop.stop_reason() == "":
            if len(held) > 0:
                var h = held.pop(0)
                if batch_admissible(h.request):
                    round_slots.append(h^)
                    seeded = True
                else:
                    try:
                        batch_serve_single(session, h^, model, context, token_limit, timeout_ms, io_timeout_ms, interrupt_fd)
                    except:
                        print("[batch] held single-path request failed")
                continue
            var next = next_client(listener.fd, pending, interrupt_fd)
            var client = next.detach()
            try:
                seeded = batch_handle_client(client^, port, io_timeout_ms, interrupt_fd, model, model_store, device_bytes, context, sampling_defaults, system_defaults, has_system_defaults, io_timeout_ms, session, token_limit, timeout_ms, round_slots, held, NativeSamplingConfig(), False)
            except error:
                print("[batch] seed read failed: " + String(error))
        if not seeded:
            break
        var grace_end = monotonic_milliseconds() + 1500
        while len(round_slots) < batch_size and monotonic_milliseconds() < grace_end and stop.stop_reason() == "":
            var fd = accept_local_ready(listener.fd)
            if fd < 0:
                continue
            var client = OwnedFD(fd)
            var seed_sampling = round_slots[0].request.sampling.copy()
            try:
                _ = batch_handle_client(client^, port, io_timeout_ms, interrupt_fd, model, model_store, device_bytes, context, sampling_defaults, system_defaults, has_system_defaults, min(io_timeout_ms, 2000), session, token_limit, timeout_ms, round_slots, held, seed_sampling, True)
            except error:
                print("[batch] grace read failed; client dropped")
        var hi = 0
        while hi < len(held) and len(round_slots) < batch_size:
            if batch_admissible(held[hi].request) and batch_sampling_equal(held[hi].request.sampling, round_slots[0].request.sampling):
                var h = held.pop(hi)
                round_slots.append(h^)
            else:
                hi += 1
        var round_start = monotonic_milliseconds()
        var n = len(round_slots)
        print("[batch] round size=" + String(n) + " of max " + String(batch_size))
        try:
            session.reset()
            session.configure_sampling(round_slots[0].request.sampling)
            var prompts = List[String]()
            var systems = List[String]()
            var limits = List[Int]()
            for j in range(n):
                prompts.append(round_slots[j].request.prompt if round_slots[j].path == "/api/generate" else round_slots[j].request.chat_prompt)
                systems.append(round_slots[j].request.system)
                limits.append(resolve_request_token_limit(round_slots[j].request.num_predict, token_limit))
            while len(prompts) < batch_size:
                prompts.append(prompts[0])
                systems.append(systems[0])
                limits.append(limits[0])
            var outcomes = session.batch_generate(prompts, systems, limits, timeout_ms)
            var elapsed = monotonic_milliseconds() - round_start
            for j in range(n):
                var status = 200
                var body = String("")
                if outcomes[j].finish_reason == "timeout":
                    status = 504
                elif outcomes[j].finish_reason == "error_context":
                    status = 422
                elif round_slots[j].path == "/api/generate":
                    body = ollama_generate_response(model.name, outcomes[j].answer, outcomes[j].finish_reason, outcomes[j].prompt_tokens, outcomes[j].generated_tokens, elapsed)
                else:
                    body = ollama_chat_response(model.name, outcomes[j].answer, outcomes[j].finish_reason, outcomes[j].prompt_tokens, outcomes[j].generated_tokens, elapsed)
                try:
                    var _sdata7 = local_response(status, body, True)
                    var _sbytes7 = _sdata7.as_bytes()
                    var _soff7 = 0
                    var _sdead7 = monotonic_milliseconds() + io_timeout_ms
                    while _soff7 < len(_sbytes7):
                        wait_io(round_slots[j].client.fd, 4, _sdead7, interrupt_fd)
                        var _sn7 = external_call["send", Int64](round_slots[j].client.fd, _sbytes7.unsafe_ptr().unsafe_offset(_soff7).unsafe_bitcast[Int8](), len(_sbytes7) - _soff7, 16384)
                        if _sn7 < 0 and (io_errno() == 4 or io_errno() == 11):
                            continue
                        if _sn7 <= 0:
                            raise Error("Client closed during HTTP response")
                        _soff7 += Int(_sn7)
                    _ = _sbytes7
                except:
                    print("[batch] response not delivered slot=" + String(j))
            print("[batch] round done elapsed_ms=" + String(elapsed))
        except error:
            print("[batch] round failed: " + String(error))
            for j in range(n):
                try:
                    var _sdata8 = local_response(500, "", True)
                    var _sbytes8 = _sdata8.as_bytes()
                    var _soff8 = 0
                    var _sdead8 = monotonic_milliseconds() + io_timeout_ms
                    while _soff8 < len(_sbytes8):
                        wait_io(round_slots[j].client.fd, 4, _sdead8, interrupt_fd)
                        var _sn8 = external_call["send", Int64](round_slots[j].client.fd, _sbytes8.unsafe_ptr().unsafe_offset(_soff8).unsafe_bitcast[Int8](), len(_sbytes8) - _soff8, 16384)
                        if _sn8 < 0 and (io_errno() == 4 or io_errno() == 11):
                            continue
                        if _sn8 <= 0:
                            raise Error("Client closed during HTTP response")
                        _soff8 += Int(_sn8)
                    _ = _sbytes8
                except:
                    pass
        _ = external_call["fflush", Int32](Int(0))
    print("Native batched inference service stopped")
    _ = listener
    _ = owner


def batch_serve_single(mut session: Gemma4CUDASession, var slot: HeldOllamaRequest,
        model: OllamaModelInfo, context: Int, token_limit: Int,
        timeout_ms: Int, io_timeout_ms: Int, interrupt_fd: Int) raises:
    """The ordinary single-sequence Ollama path for a request that
    cannot join a batch round (streaming or penalized sampling)."""
    var start = monotonic_milliseconds()
    try:
        require_loaded_context(slot.request.num_ctx, context)
        var request_tokens = resolve_request_token_limit(slot.request.num_predict, token_limit)
        session.reset()
        session.configure_sampling(slot.request.sampling)
        session.configure_control(timeout_ms, interrupt_fd)
        var prompt = slot.request.prompt if slot.path == "/api/generate" else slot.request.chat_prompt
        session.begin_turn(prompt, slot.request.system, request_tokens)
        var answer = String("")
        var status = 200
        if slot.request.stream:
            send_stream_head(slot.client.fd, "application/x-ndjson", io_timeout_ms, interrupt_fd)
        while session.status().generating:
            var chunk = session.next_chunk()
            answer += chunk
            if answer.byte_length() > 1048576:
                _ = session.cancel()
                status = 413
                break
            if slot.request.stream and chunk.byte_length() > 0:
                var _sdata9 = ollama_generate_chunk(model.name, chunk) if slot.path == "/api/generate" else ollama_chat_chunk(model.name, chunk)
                var _sbytes9 = _sdata9.as_bytes()
                var _soff9 = 0
                var _sdead9 = monotonic_milliseconds() + io_timeout_ms
                while _soff9 < len(_sbytes9):
                    wait_io(slot.client.fd, 4, _sdead9, interrupt_fd)
                    var _sn9 = external_call["send", Int64](slot.client.fd, _sbytes9.unsafe_ptr().unsafe_offset(_soff9).unsafe_bitcast[Int8](), len(_sbytes9) - _soff9, 16384)
                    if _sn9 < 0 and (io_errno() == 4 or io_errno() == 11):
                        continue
                    if _sn9 <= 0:
                        raise Error("Client closed during HTTP response")
                    _soff9 += Int(_sn9)
                _ = _sbytes9
        var state = session.status()
        if state.finish_reason == "timeout":
            status = 504
        var elapsed = monotonic_milliseconds() - start
        var body = ollama_generate_response(model.name, "" if slot.request.stream else answer, state.finish_reason, state.prompt_tokens, state.generated_tokens, elapsed) if slot.path == "/api/generate" else ollama_chat_response(model.name, "" if slot.request.stream else answer, state.finish_reason, state.prompt_tokens, state.generated_tokens, elapsed)
        if slot.request.stream:
            var _sdata10 = body + "\n"
            var _sbytes10 = _sdata10.as_bytes()
            var _soff10 = 0
            var _sdead10 = monotonic_milliseconds() + io_timeout_ms
            while _soff10 < len(_sbytes10):
                wait_io(slot.client.fd, 4, _sdead10, interrupt_fd)
                var _sn10 = external_call["send", Int64](slot.client.fd, _sbytes10.unsafe_ptr().unsafe_offset(_soff10).unsafe_bitcast[Int8](), len(_sbytes10) - _soff10, 16384)
                if _sn10 < 0 and (io_errno() == 4 or io_errno() == 11):
                    continue
                if _sn10 <= 0:
                    raise Error("Client closed during HTTP response")
                _soff10 += Int(_sn10)
            _ = _sbytes10
        else:
            var _sdata11 = local_response(status, body, True)
            var _sbytes11 = _sdata11.as_bytes()
            var _soff11 = 0
            var _sdead11 = monotonic_milliseconds() + io_timeout_ms
            while _soff11 < len(_sbytes11):
                wait_io(slot.client.fd, 4, _sdead11, interrupt_fd)
                var _sn11 = external_call["send", Int64](slot.client.fd, _sbytes11.unsafe_ptr().unsafe_offset(_soff11).unsafe_bitcast[Int8](), len(_sbytes11) - _soff11, 16384)
                if _sn11 < 0 and (io_errno() == 4 or io_errno() == 11):
                    continue
                if _sn11 <= 0:
                    raise Error("Client closed during HTTP response")
                _soff11 += Int(_sn11)
            _ = _sbytes11
    except:
        try:
            var _sdata12 = local_response(500, "", True)
            var _sbytes12 = _sdata12.as_bytes()
            var _soff12 = 0
            var _sdead12 = monotonic_milliseconds() + io_timeout_ms
            while _soff12 < len(_sbytes12):
                wait_io(slot.client.fd, 4, _sdead12, interrupt_fd)
                var _sn12 = external_call["send", Int64](slot.client.fd, _sbytes12.unsafe_ptr().unsafe_offset(_soff12).unsafe_bitcast[Int8](), len(_sbytes12) - _soff12, 16384)
                if _sn12 < 0 and (io_errno() == 4 or io_errno() == 11):
                    continue
                if _sn12 <= 0:
                    raise Error("Client closed during HTTP response")
                _soff12 += Int(_sn12)
            _ = _sbytes12
        except:
            pass
    _ = slot.client.fd



def dispatch_native_serve(args: List[String]) raises:
    if len(args) < 2:
        raise Error("Usage: aesir serve <model> --accel cuda --api-key-file <private-file> | aesir serve <model-name> --accel cuda --ollama")
    var key_path = String("")
    var acceleration = String("")
    var profile = String("auto")
    var port = 18434
    var context = 0
    var device = -1
    var reserve = 268435456
    var timeout_ms = 30000
    var io_timeout_ms = 5000
    var token_limit = 256
    var queue_limit = 4
    var queue_timeout_ms = 30000
    var ollama = False
    var prefix_cache = True
    var prefill_batch = 0
    var model_store = String(".aesir/models")
    var sampling = NativeSamplingConfig()
    var dp4a = Dp4aConfig()
    var mmvq = MmvqConfig()
    var lut = LutConfig()
    var flash = FlashConfig()
    var spec = SpecConfig()
    var batch = BatchConfig()
    var system = String("")
    var show_settings = False
    var config_path = String("")
    var seen = List[String]()
    var i = 2
    while i < len(args):
        var flag = args[i]
        if flag == "-c":
            flag = "--config"
        if flag in seen:
            raise Error("Missing or duplicate service option")
        seen.append(flag)
        if flag == "--no-prefix-cache":
            prefix_cache = False
            i += 1
            continue
        if flag == "--show-settings":
            show_settings = True
            i += 1
            continue
        if flag == "--ollama":
            ollama = True
            i += 1
            continue
        if i + 1 >= len(args):
            raise Error("Missing or duplicate service option")
        var value = args[i + 1]
        if flag == "--api-key-file":
            key_path = value
        elif flag == "--accel":
            acceleration = value
        elif flag == "--profile":
            profile = value
        elif flag == "--port":
            try:
                port = bounded_decimal(value)
            except:
                raise Error("Invalid --port value '" + value + "': expected an unsigned decimal integer")
            if port < 1 or port > 65535:
                raise Error("Invalid --port value: port must be within the valid range 1..65535")
        elif flag == "--context":
            context = bounded_decimal(value)
        elif flag == "--device":
            device = parse_device_index(value)
        elif flag == "--reserve-mib":
            reserve = parse_reserve_bytes(value)
        elif flag == "--timeout-ms":
            timeout_ms = bounded_decimal(value)
        elif flag == "--io-timeout-ms":
            io_timeout_ms = bounded_decimal(value)
        elif flag == "--max-tokens":
            token_limit = bounded_decimal(value)
        elif flag == "--dp4a":
            dp4a = dp4a_config_from_spec(value)
        elif flag == "--mmvq":
            mmvq = mmvq_config_from_spec(value)
        elif flag == "--lut":
            lut = lut_config_from_spec(value)
        elif flag == "--flash":
            flash = flash_config_from_spec(value)
        elif flag == "--spec":
            spec = spec_config_from_spec(value)
        elif flag == "--batch":
            batch = batch_config_from_spec(value)
        elif flag == "--prefill-batch":
            prefill_batch = bounded_decimal(value)
            if prefill_batch != 1 and prefill_batch != 4:
                raise Error("Native prefill batch must be one or four")
        elif flag == "--queue-limit":
            queue_limit = bounded_decimal(value)
        elif flag == "--queue-timeout-ms":
            queue_timeout_ms = bounded_decimal(value)
        elif flag == "--model-store":
            model_store = value
        elif flag == "--config":
            config_path = value
        elif flag == "--system":
            system = value
        elif sampling_option_name(flag) != "":
            sampling = with_sampling_option(sampling, sampling_option_name(flag), value)
        else:
            raise Error("Unsupported service option")
        i += 2
    if acceleration != "cuda" or (profile != "auto" and profile != "llama3" and profile != "qwen3" and profile != "gemma4"):
        raise Error("Native service requires a supported CUDA profile; no CPU fallback")
    if ollama and "--port" not in seen:
        port = 11434
    if (not show_settings and not ollama and key_path == "") or (ollama and key_path != "") or port < 1024 or port > 65535 or context < 0 or context > 32768:
        raise Error("Native service requires valid authentication mode, port, and context")
    if timeout_ms < 1 or timeout_ms > 3600000 or io_timeout_ms < 1 or io_timeout_ms > 30000 or token_limit < 1 or token_limit > 32768:
        raise Error("Invalid native service deadline or token limit")
    if queue_limit < 1 or queue_limit > 8 or queue_timeout_ms < 100 or queue_timeout_ms > 60000:
        raise Error("Invalid native service queue limit or deadline")
    var config = load_native_config(config_path, seen)
    var config_sampling = native_config_sampling(config)
    if "--config" in seen:
        model_store = config.model_store_path
    var key = String("")
    if not ollama and not show_settings:
        key = load_service_key(key_path)
    var resolved = resolve_model_reference(args[1], model_store)
    if ollama and not resolved.from_catalog:
        raise Error("Ollama service requires a registered model name")
    var effective = resolve_native_settings(resolved.modelfile_content,
        sampling, seen, context, token_limit, system, config_sampling)
    if show_settings:
        print(native_settings_json(effective))
        return
    var blob_lease = lease_resolved_model(resolved, model_store)
    sampling = effective.sampling
    context = effective.context
    token_limit = effective.max_tokens
    var model_path = resolved.path
    var model_name = resolved.catalog_name if resolved.from_catalog else args[1]
    var digest = resolved.digest
    var model_size: Int64 = resolved.size_bytes
    var modified_at = String("1970-01-01T00:00:00Z")
    var modelfile = resolved.modelfile_content
    var interrupts = ChatInterrupts(True)
    var selection = choose_native_cuda_plan(
        model_path, profile, context, device, reserve
    )
    var plan = selection.plan.copy()
    if batch.enabled and not ollama:
        raise Error("Batch serving is admitted on the Ollama surface only")
    if batch.enabled and plan.profile != "gemma4":
        raise Error("Batch serving is admitted only for the gemma4 profile")
    if prefill_batch == 4 and (plan.profile != "llama3" or plan.variant != "llama3-3B"):
        raise Error("Four-token prefill is admitted only for the exercised 3B profile")
    if token_limit >= plan.context_length:
        raise Error("Service token limit must leave context for the prompt")
    device = selection.device_index
    if not ollama:
        model_size = Int64(plan.memory.weights_bytes)
    var family = "llama" if plan.profile == "llama3" else ("qwen3" if plan.profile == "qwen3" else "gemma4")
    var parameter_size = ("3B" if plan.variant == "llama3-3B" else "8B") if plan.profile == "llama3" else ("0.6B" if plan.profile == "qwen3" else ("2B" if plan.variant == "gemma4-E2B" else "4B"))
    var quantization = "Q4_K_M" if ("Q4_K_M" in model_path or "Q4_K_M" in modelfile) else "unknown"
    var model_info = OllamaModelInfo(model_name, digest, model_size, quantization, modified_at, modelfile, family, parameter_size)
    if plan.profile == "llama3" or plan.profile == "qwen3":
        var session = Llama3CUDASession(model_path, plan.context_length, device, reserve, sampling, prefix_cache, prefill_batch)
        serve_loaded(session, port, key, plan.profile, plan.context_length, token_limit, timeout_ms, io_timeout_ms, interrupts.fd, ollama, model_info, model_store, resolved.from_catalog, llama3_memory_plan(Int(model_size), plan.context_length, session.profile, session.prefill_batch).device_bytes, sampling, effective.system, effective.has_system, queue_limit, queue_timeout_ms, prefix_cache, session.prefill_batch)
    else:
        var session = Gemma4CUDASession(model_path, plan.context_length, device, reserve, sampling, prefix_cache, 0, dp4a, mmvq, lut, flash, spec, batch)
        if batch.enabled:
            serve_batched_gemma4(session, port, plan.context_length, token_limit, timeout_ms, io_timeout_ms, interrupts.fd, model_info, model_store, plan.memory.device_bytes, sampling, effective.system, effective.has_system, batch.size)
        else:
            serve_loaded(session, port, key, plan.profile, plan.context_length, token_limit, timeout_ms, io_timeout_ms, interrupts.fd, ollama, model_info, model_store, resolved.from_catalog, plan.memory.device_bytes, sampling, effective.system, effective.has_system, queue_limit, queue_timeout_ms, prefix_cache, 1)
    _ = interrupts
    _ = blob_lease

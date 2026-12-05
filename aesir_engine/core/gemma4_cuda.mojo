"""Persistent native Mojo CUDA sessions for admitted dense text-only Gemma 4 profiles."""
from max.gpu.host import DeviceContext, DeviceBuffer, HostBuffer
from std.math import sqrt
from loader.packed_gguf import PackedGGUF
from loader.gemma4_tokenizer import Gemma4Tokenizer
from loader.tokenizer import RuneStreamDecoder
from core.gemma4_profile import Gemma4Profile, gemma4_profile_for, validate_gemma4
from core.inference_memory import gemma4_profile_memory_plan
from core.cuda_sampling import NativeCUDASampler
from core.cuda_upload import upload_cuda_bytes
from core.sampling_config import NativeSamplingConfig
from core.packed_projection import four_matvec_kernel, block_matvec_kernel, batch_head_kernel
from core.dp4a_config import Dp4aConfig
from core.mmvq_config import MmvqConfig
from core.lut_config import LutConfig
from core.flash_config import FlashConfig
from core.spec_config import SpecConfig
from core.batch_config import BatchConfig
from core.flash_attention import flash_attention_kernel, flash_combine_kernel, flash_split_count, FlashFloats
from core.lut_projection import lut_block_matvec_kernel, lut_q6k_block_matvec_kernel, lut_build_q6k_coef_kernel, LutFloats
from core.mmvq_projection import quantize_q8_1_kernel, mmvq_block_matvec_kernel
from core.dp4a_projection import quantize_q8_kernel, dp4a_block_matvec_kernel, rotate_activation_kernel, dequant_fp_kernel, rotate_quantize_w_kernel, dp4a_rot_matvec_kernel
from core.generation_control import GenerationControl, NativeGenerationStatus, ControlledTextSession, monotonic_milliseconds
from core.grammar import BooleanJSONGrammar
from core.tool_use import validate_gemma_zero_arg_tool
from core.prompt_prefix import reusable_prompt_prefix
from core.gemma4_kernels import (
    Bytes, Floats, embedding_kernel, matvec_kernel, norm_kernel,
    element_kernel, rope_kernel, cache_kernel, scores_kernel,
    softmax_kernel, attention_kernel, argmax_kernel,
    attention_split_kernel, attention_merge_kernel, span_copy_kernel, kv_tile_slots_kernel, kv_view_build_kernel, kv_scatter_commit_kernel,
)

# Disjoint regions within the session's device-only activation arena.
comptime X = 0
comptime N = 2560
comptime Q = 5120
comptime K = 9216
comptime V = 10240
comptime ATT = 11264
comptime TEMP = 15360
comptime UP = 17920
comptime GATE = 30208
comptime PLE = 42496
comptime PLE_TEMP = 53248
comptime LOGITS = 64000
comptime SCORES = LOGITS + 262144
comptime SPAN_CAPACITY_ROWS = 64



struct BatchOutcome(Copyable, Movable):
    """One sequence's result from a batched generation round."""
    var answer: String
    var prompt_tokens: Int
    var generated_tokens: Int
    var finish_reason: String

    def __init__(out self, answer: String, prompt_tokens: Int,
                 generated_tokens: Int, finish_reason: String):
        self.answer = answer
        self.prompt_tokens = prompt_tokens
        self.generated_tokens = generated_tokens
        self.finish_reason = finish_reason


struct Gemma4CUDASession(ControlledTextSession):
    var model: PackedGGUF
    var profile: Gemma4Profile
    var tokenizer: Gemma4Tokenizer
    var context: DeviceContext
    var weights: DeviceBuffer[DType.uint8]
    var activations: DeviceBuffer[DType.float32]
    var cache: DeviceBuffer[DType.float32]
    var output: DeviceBuffer[DType.int32]
    var host_output: HostBuffer[DType.int32]
    var kv_offsets: List[Int]
    var context_length: Int
    var position: Int
    var healthy: Bool
    var generating: Bool
    var generated_tokens: Int
    var prompt_tokens: Int
    var max_new_tokens: Int
    var pending_token: Int
    var finish_reason: String
    var committed_tokens: List[Int]
    var cached_tokens: List[Int]
    var prefix_cache: Bool
    var reused_prompt_tokens: Int
    var decoder: RuneStreamDecoder
    var sampler: NativeCUDASampler
    var prefill_batch: Int
    var stride: Int
    var logits_offset: Int
    var scores_offset: Int
    var partials_offset: Int
    var control: GenerationControl
    var reset_required: Bool
    var boolean_grammar: BooleanJSONGrammar
    var tool_name: String
    var tool_description: String
    var span_buffer: DeviceBuffer[DType.float32]
    var span_start: Int
    var span_count: Int
    var span_active: Bool
    var dp4a: Dp4aConfig
    var mmvq: MmvqConfig
    var lut: LutConfig
    var flash: FlashConfig
    var spec: SpecConfig
    var batch: BatchConfig
    var kv_region: Int
    var cache_elements: Int
    var spec_logits: DeviceBuffer[DType.float32]
    var spec_head_ok: Bool
    var spec_queue: List[Int]
    var spec_qpos: Int
    var spec_rounds: Int
    var spec_local_kv: List[Int]
    var spec_local_widths: List[Int]
    var spec_output: DeviceBuffer[DType.int32]
    var spec_host_output: HostBuffer[DType.int32]
    var spec_muted: Bool
    var spec_turn_rounds: Int
    var spec_turn_accepted: Int
    var spec_view: DeviceBuffer[DType.float32]
    var spec_view_offsets: List[Int]
    var spec_accepted: Int
    var spec_proposed: Int
    var lut_coef_bufs: List[DeviceBuffer[DType.float32]]
    var lut_coef_names: List[String]
    var lut_fallbacks: List[String]
    var mmvq_bytes: DeviceBuffer[DType.uint8]
    var mmvq_fallbacks: List[String]
    var q8_bytes: DeviceBuffer[DType.uint8]
    var q8_scales: DeviceBuffer[DType.float32]
    var q8_src: Int
    var q8_columns: Int
    var dp4a_fallbacks: List[String]
    var rot_q: DeviceBuffer[DType.uint8]
    var rot_s: DeviceBuffer[DType.float32]
    var rot_fp: DeviceBuffer[DType.float32]
    var rot_act: DeviceBuffer[DType.float32]
    var rot_ready: Bool
    var rot_names: List[String]
    var rot_qoff: List[Int]
    var rot_soff: List[Int]

    def __init__(out self, path: String, context_length: Int = 0,
                 device_index: Int = 0, reserve_bytes: Int = 268435456,
                 sampling: NativeSamplingConfig = NativeSamplingConfig(),
                 prefix_cache: Bool = True, prefill_batch: Int = 0,
                 dp4a: Dp4aConfig = Dp4aConfig(),
                 mmvq: MmvqConfig = MmvqConfig(),
                 lut: LutConfig = LutConfig(),
                 flash: FlashConfig = FlashConfig(),
                 spec: SpecConfig = SpecConfig(),
                 batch: BatchConfig = BatchConfig()) raises:
        sampling.validate()
        dp4a.validate()
        self.dp4a = dp4a
        mmvq.validate()
        self.mmvq = mmvq
        lut.validate()
        self.lut = lut
        flash.validate()
        self.flash = flash
        spec.validate()
        self.spec = spec
        batch.validate()
        if batch.enabled and spec.enabled:
            raise Error("Batch serving and speculation are mutually exclusive modes")
        if batch.enabled and (dp4a.enabled or mmvq.enabled or lut.enabled):
            raise Error("Batch serving requires the exact FP projection paths (dp4a/mmvq/lut off)")
        self.batch = batch
        self.kv_region = 0
        self.cache_elements = 0
        self.spec_queue = List[Int]()
        self.spec_qpos = 0
        self.spec_rounds = 0
        self.spec_accepted = 0
        self.spec_proposed = 0
        self.spec_head_ok = False
        self.spec_local_kv = List[Int]()
        self.spec_local_widths = List[Int]()
        self.spec_muted = False
        self.spec_turn_rounds = 0
        self.spec_turn_accepted = 0
        self.lut_coef_bufs = List[DeviceBuffer[DType.float32]]()
        self.lut_coef_names = List[String]()
        self.lut_fallbacks = List[String]()
        self.mmvq_fallbacks = List[String]()
        self.q8_src = -1
        self.q8_columns = -1
        self.dp4a_fallbacks = List[String]()
        if prefill_batch != 0 and prefill_batch != 1 and prefill_batch != 4 and prefill_batch != 8 and prefill_batch != 16:
            raise Error("Gemma 4 prefill batch must be auto, one, four, eight or sixteen")
        # Auto = tile 8: measured best at 462 tokens and within noise of
        # tile 16 at 1,826 (S3 timing sweep, 2026-12-04).
        self.prefill_batch = 8 if prefill_batch == 0 else prefill_batch
        self.stride = LOGITS
        self.logits_offset = self.stride * self.prefill_batch
        self.scores_offset = self.logits_offset + 262144
        # S8: split-K partials live after the scores region (scores hold
        # heads*context floats, bounded by 8 heads x 32768 cap); partials
        # 8 heads x 32 splits x 512 head_dim.
        self.partials_offset = self.scores_offset + 8 * 32768
        if device_index < 0 or reserve_bytes < 0:
            raise Error("Invalid CUDA device index or memory reserve")
        self.model = PackedGGUF(path)
        self.profile = gemma4_profile_for(self.model)
        var admitted_context = context_length
        if admitted_context == 0:
            admitted_context = self.profile.context_cap
        validate_gemma4(self.model, self.profile, admitted_context)
        self.tokenizer = Gemma4Tokenizer(self.model)
        self.context_length = admitted_context
        self.position = 0
        self.healthy = True
        self.generating = False
        self.reset_required = False
        self.boolean_grammar = BooleanJSONGrammar()
        self.tool_name = ""
        self.tool_description = ""
        self.control = GenerationControl()
        self.generated_tokens = 0
        self.prompt_tokens = 0
        self.max_new_tokens = 0
        self.pending_token = -1
        self.finish_reason = ""
        self.committed_tokens = List[Int]()
        self.cached_tokens = List[Int]()
        self.prefix_cache = prefix_cache
        self.reused_prompt_tokens = 0
        self.decoder = RuneStreamDecoder()
        self.kv_offsets = List[Int]()
        var cache_elements = 0
        for layer in range(self.profile.layer_count - self.profile.shared_kv_layers):
            self.kv_offsets.append(cache_elements)
            var width = self.profile.head_dim(layer)
            var capacity = 512 if self.profile.is_local(layer) else admitted_context
            cache_elements += 2 * capacity * self.profile.kv_heads * width
        self.context = DeviceContext(device_index, api="cuda")
        if self.context.api() != "cuda" or not self.context.is_compatible():
            raise Error("A compatible NVIDIA CUDA device is required; no CPU fallback")
        var memory = gemma4_profile_memory_plan(Int(self.model.source.file_size), admitted_context, self.profile)
        memory.admit_observed(Int(self.context.get_memory_info()[0]), reserve_bytes)
        self.weights = self.context.enqueue_create_buffer[DType.uint8](Int(self.model.source.file_size))
        self.activations = self.context.enqueue_create_buffer[DType.float32](self.partials_offset + self.profile.attention_heads * (64 if self.flash.enabled else 32) * 512)
        self.rot_q = self.context.enqueue_create_buffer[DType.uint8](1)
        self.rot_s = self.context.enqueue_create_buffer[DType.float32](1)
        self.rot_fp = self.context.enqueue_create_buffer[DType.float32](1)
        self.rot_act = self.context.enqueue_create_buffer[DType.float32](65536)
        self.rot_ready = False
        self.rot_names = List[String]()
        self.rot_qoff = List[Int]()
        self.rot_soff = List[Int]()
        self.q8_bytes = self.context.enqueue_create_buffer[DType.uint8](65536)
        self.mmvq_bytes = self.context.enqueue_create_buffer[DType.uint8](8192 * 36)
        self.q8_scales = self.context.enqueue_create_buffer[DType.float32](8192)
        self.cache_elements = cache_elements
        self.cache = self.context.enqueue_create_buffer[DType.float32](cache_elements * (batch.size if batch.enabled else 1))
        self.output = self.context.enqueue_create_buffer[DType.int32](1)
        self.host_output = self.context.enqueue_create_host_buffer[DType.int32](1)
        self.sampler = NativeCUDASampler(self.context, self.profile.vocabulary_size, sampling)
        self.span_buffer = self.context.enqueue_create_buffer[DType.float32](SPAN_CAPACITY_ROWS * self.profile.hidden_size)
        self.span_start = -1
        self.span_count = 0
        self.span_active = False
        # S-1 speculation: per-position logits rows for the verify tile
        # (max tile width 16 x vocab). The lm_head tensor must be a
        # K-quant with columns % 256 == 0 for the tile head kernel;
        # anything else leaves spec_head_ok False and speculation
        # never engages (plain path verbatim).
        self.spec_logits = self.context.enqueue_create_buffer[DType.float32](16 * self.profile.vocabulary_size)
        var embd = self.model.tensors["token_embd.weight"]
        self.spec_head_ok = (embd.kind == 12 or embd.kind == 13 or embd.kind == 14) and embd.columns % 256 == 0
        # S-1 rollback scratch: one 32-slot region (stride 512) per
        # distinct sliding-window KV layer, K half then V half.
        for layer in range(self.profile.layer_count):
            if self.profile.is_local(layer) and self.profile.owns_kv(layer):
                var kl = self.profile.kv_layer(layer)
                var seen = False
                for x in self.spec_local_kv:
                    if x == kl:
                        seen = True
                if not seen:
                    self.spec_local_kv.append(kl)
                    self.spec_local_widths.append(self.profile.head_dim(layer) * self.profile.kv_heads)
        self.spec_output = self.context.enqueue_create_buffer[DType.int32](16)
        self.spec_host_output = self.context.enqueue_create_host_buffer[DType.int32](16)
        var view_total = 0
        self.spec_view_offsets = List[Int]()
        for li in range(len(self.spec_local_kv)):
            self.spec_view_offsets.append(view_total)
            view_total += (512 + 16) * self.spec_local_widths[li] * 2
        self.spec_view = self.context.enqueue_create_buffer[DType.float32](view_total)
        # One initial upload. No layer weights or KV are staged through the CPU
        # during prefill or decoding. The staging allocation dies after sync.
        var staging_bytes = upload_cuda_bytes(self.context, self.weights,
            self.model.source.mmap_ptr.unsafe_bitcast[UInt8](), Int(self.model.source.file_size))
        print("[CUDA] native Mojo " + self.profile.label() + "; device=" + String(device_index) + " api=cuda layers=" + String(self.profile.layer_count) + "/" + String(self.profile.layer_count) + " weights_bytes=" + String(self.model.source.file_size) + " kv_bytes=" + String(memory.kv_bytes) + " context=" + String(admitted_context) + " host_staging_bytes=" + String(staging_bytes) + " cpu_offload=0; " + self.dp4a.description() + "; " + self.mmvq.description() + "; " + self.lut.description() + "; " + self.flash.description() + "; " + self.spec.description() + "; " + self.batch.description())
        if self.lut.enabled:
            self.build_lut_coef()

    def w(self) -> Bytes:
        return Bytes(unsafe_from_address=Int(self.weights.unsafe_ptr()))

    def a(self) -> Floats:
        return Floats(unsafe_from_address=Int(self.activations.unsafe_ptr()))

    def kv(self) -> Floats:
        return Floats(unsafe_from_address=Int(self.cache.unsafe_ptr()))

    def matvec(self, name: String, src: Int, dst: Int) raises:
        # S5 (Aesir Speed Commission): K-quant tensors with columns % 256 == 0
        # take the block kernel -- block addressing and the block scales (d,
        # dmin) are hoisted per 256-element block and the group index is
        # compile-time, so no per-element div/mod or runtime kind dispatch
        # runs on the decode hot path. packed_block_group preserves
        # packed_value's exact per-element arithmetic and the lane
        # accumulation order matches the generic kernel (columns ascend in
        # strides of 32 within and across blocks), so results are
        # bit-identical; the same routing Llama3CUDASession.project already
        # uses, and four_matvec_kernel's tile form is proven bit-exact
        # against this serial path by test_gemma4_prefill. Anything else
        # keeps the generic kernel verbatim.
        var t = self.model.tensors[name]
        if (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 != 0:
            raise Error("K-quant matvec requires columns % 256 == 0")
        var grid = (t.rows * 32 + 127) // 128
        if (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 == 0:
            if t.kind == 12:
                self.context.enqueue_function[block_matvec_kernel[12]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
            elif t.kind == 13:
                self.context.enqueue_function[block_matvec_kernel[13]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
            else:
                self.context.enqueue_function[block_matvec_kernel[14]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
        else:
            self.context.enqueue_function[matvec_kernel](self.w(), self.a(), Int64(t.offset), Int64(t.kind), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)


    def matvec_dp4a(mut self, name: String, src: Int, dst: Int, cls: Int, layer: Int) raises:
        # DP4A slice: decode-only routing for the design section 5.2 classes
        # (0=ffn gate/up, 1=ffn down, 2=attn output). Anything not admitted
        # (kind, shape, alignment, class/layer config) takes the FP matvec
        # verbatim; a requested-but-not-admitted shape is logged once per
        # tensor name -- no silent fallback.
        var t = self.model.tensors[name]
        var wanted = self.dp4a.class_enabled(cls) and not self.dp4a.layer_exempt(layer)
        var admitted = wanted and (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 == 0 and t.columns % 32 == 0 and src % 32 == 0 and t.columns <= 65536 and src + t.columns <= 65536 and src // 32 + t.columns // 32 <= 8192
        if not admitted:
            if wanted:
                var seen = False
                for n in self.dp4a_fallbacks:
                    if n == name:
                        seen = True
                if not seen:
                    self.dp4a_fallbacks.append(name)
                    print("[dp4a] FP fallback (not admitted): " + name + " kind=" + String(t.kind) + " columns=" + String(t.columns))
            self.matvec(name, src, dst)
            return
        if admitted and self.dp4a.rotate:
            self.matvec_dp4a_rot(name, src, dst)
            return
        # Quantise on every call: the arena regions are rewritten between
        # matvecs (per layer and per token), so a (src, columns) cache key
        # would silently reuse stale activations -- caught by the DP4A
        # probe (first build diverged at decided positions from token 2).
        self.context.enqueue_function[quantize_q8_kernel](self.a(), Bytes(unsafe_from_address=Int(self.q8_bytes.unsafe_ptr())), Floats(unsafe_from_address=Int(self.q8_scales.unsafe_ptr())), Int64(src), Int64(t.columns), grid_dim=(t.columns // 32 + 127) // 128, block_dim=128)
        self.q8_src = src
        self.q8_columns = t.columns
        var grid = (t.rows * 32 + 127) // 128
        var qb = Bytes(unsafe_from_address=Int(self.q8_bytes.unsafe_ptr()))
        var qs = Floats(unsafe_from_address=Int(self.q8_scales.unsafe_ptr()))
        if t.kind == 12:
            self.context.enqueue_function[dp4a_block_matvec_kernel[12]](self.w(), self.a(), qb, qs, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
        elif t.kind == 13:
            self.context.enqueue_function[dp4a_block_matvec_kernel[13]](self.w(), self.a(), qb, qs, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
        else:
            self.context.enqueue_function[dp4a_block_matvec_kernel[14]](self.w(), self.a(), qb, qs, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)

    def matvec_mmvq(mut self, name: String, src: Int, dst: Int, cls: Int, layer: Int) raises -> Bool:
        # M-1 MMVQ routing: returns True when the MMVQ kernel ran.
        # Anything not admitted (config, kind, shape) returns False and
        # the caller falls through to the dp4a/FP routing; a wanted-but-
        # not-admitted tensor is logged once per name (no silent fallback).
        var t = self.model.tensors[name]
        var wanted = self.mmvq.class_enabled(cls) and not self.mmvq.layer_exempt(layer)
        var admitted = wanted and (t.kind == 12 or t.kind == 14) and t.columns % 256 == 0 and src % 32 == 0 and t.columns <= 65536 and src + t.columns <= 65536
        if not admitted:
            if wanted:
                var seen = False
                for n in self.mmvq_fallbacks:
                    if n == name:
                        seen = True
                if not seen:
                    self.mmvq_fallbacks.append(name)
                    print("[mmvq] FP fallback (not admitted): " + name + " kind=" + String(t.kind) + " columns=" + String(t.columns))
            return False
        self.context.enqueue_function[quantize_q8_1_kernel](self.a(), Bytes(unsafe_from_address=Int(self.mmvq_bytes.unsafe_ptr())), Int64(src), Int64(t.columns), grid_dim=(t.columns // 32 + 127) // 128, block_dim=128)
        var grid = (t.rows * 32 + 127) // 128
        var qb = Bytes(unsafe_from_address=Int(self.mmvq_bytes.unsafe_ptr()))
        if t.kind == 12:
            self.context.enqueue_function[mmvq_block_matvec_kernel[12]](self.w(), self.a(), qb, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
        else:
            self.context.enqueue_function[mmvq_block_matvec_kernel[14]](self.w(), self.a(), qb, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
        return True

    def build_lut_coef(mut self) raises:
        # L-1 load-time repack (Q6_K only): per-tensor heap coefficient
        # buffers A = d * scale (the FP kernel's own first product),
        # built once at session construction when the LUT flag is on.
        # Q4_K needs no repack (its LUT is materialised in-warp).
        var t0 = monotonic_milliseconds()
        var total = 0
        for name in self.model.tensors.keys():
            var t = self.model.tensors[name]
            # Only blk.* tensors can reach matvec_decode; the Q6_K
            # embedding tensors (token_embd, per_layer_token_embd)
            # are lookups / FP lm_head and would waste ~672 MB of
            # coefficient buffers the routing can never select.
            if t.kind == 14 and t.columns % 256 == 0 and name.startswith("blk."):
                var n = t.rows * (t.columns // 256) * 16
                var buf = self.context.enqueue_create_buffer[DType.float32](n)
                self.context.enqueue_function[lut_build_q6k_coef_kernel](self.w(), LutFloats(unsafe_from_address=Int(buf.unsafe_ptr())), Int64(t.offset), Int64(t.columns), Int64(t.rows), grid_dim=(t.rows * (t.columns // 256) + 127) // 128, block_dim=128)
                self.lut_coef_names.append(name)
                self.lut_coef_bufs.append(buf^)
                total += n
        self.context.synchronize()
        print("[lut] built Q6_K coefficients for " + String(len(self.lut_coef_names)) + " tensors; coef_floats=" + String(total) + " coef_bytes=" + String(total * 4) + "; build_ms=" + String(monotonic_milliseconds() - t0))

    def matvec_lut(mut self, name: String, src: Int, dst: Int, cls: Int, layer: Int) raises -> Bool:
        # L-1 LUT routing: returns True when a LUT kernel ran.
        # Q4_K (kind 12) -> warp-shuffle LUT kernel; Q6_K (kind 14) ->
        # coefficient kernel (needs the load-time repack above).
        # Anything not admitted returns False and the caller falls
        # through; a wanted-but-not-admitted tensor is logged once.
        var t = self.model.tensors[name]
        var wanted = self.lut.class_enabled(cls) and not self.lut.layer_exempt(layer)
        var admitted = wanted and (t.kind == 12 or t.kind == 14) and t.columns % 256 == 0
        var coef_idx = -1
        if admitted and t.kind == 14:
            for i in range(len(self.lut_coef_names)):
                if self.lut_coef_names[i] == name:
                    coef_idx = i
            admitted = coef_idx >= 0
        if not admitted:
            if wanted:
                var seen = False
                for n in self.lut_fallbacks:
                    if n == name:
                        seen = True
                if not seen:
                    self.lut_fallbacks.append(name)
                    print("[lut] FP fallback (not admitted): " + name + " kind=" + String(t.kind) + " columns=" + String(t.columns))
            return False
        var grid = (t.rows * 32 + 127) // 128
        if t.kind == 12:
            self.context.enqueue_function[lut_block_matvec_kernel](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
        else:
            self.context.enqueue_function[lut_q6k_block_matvec_kernel](self.w(), self.a(), LutFloats(unsafe_from_address=Int(self.lut_coef_bufs[coef_idx].unsafe_ptr())), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), grid_dim=grid, block_dim=128)
        return True

    def matvec_decode(mut self, name: String, src: Int, dst: Int, cls: Int, layer: Int) raises:
        # Decode routing precedence: LUT (L-1) -> MMVQ (M-1) -> dp4a
        # (classes 0..2 only; dp4a never covered q/k/v) -> FP matvec.
        if self.matvec_lut(name, src, dst, cls, layer):
            return
        if self.matvec_mmvq(name, src, dst, cls, layer):
            return
        if cls <= 2:
            self.matvec_dp4a(name, src, dst, cls, layer)
        else:
            self.matvec(name, src, dst)

    def build_rotated_all(mut self) raises:
        # H-1 harness: build the rotated Q8 weight copies for every admitted
        # class tensor into session scratch (once). The staged GGUF and the
        # FP / unrotated paths are untouched; rotation is exact in FP, so the
        # only new error is the rotated weights' own per-32 int8 quantisation
        # plus the rotated activations' per-32 int8 quantisation.
        var suffixes = List[String]()
        suffixes.append("attn_output.weight")
        suffixes.append("ffn_up.weight")
        suffixes.append("ffn_gate.weight")
        suffixes.append("ffn_down.weight")
        var names = List[String]()
        var total_q = 0
        var total_s = 0
        var max_fp = 0
        for layer in range(self.profile.layer_count):
            var prefix = "blk." + String(layer) + "."
            for si in range(len(suffixes)):
                var nm = prefix + suffixes[si]
                var t = self.model.tensors[nm]
                var cls = 2 if si == 0 else (0 if si == 3 else 0)
                if si == 1 or si == 2:
                    cls = 0
                elif si == 3:
                    cls = 1
                elif si == 0:
                    cls = 2
                var wanted = False
                try:
                    wanted = self.dp4a.class_enabled(cls) and not self.dp4a.layer_exempt(layer)
                except:
                    wanted = False
                if wanted and (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 == 0:
                    names.append(nm)
                    total_q += t.rows * t.columns
                    total_s += t.rows * (t.columns // 32)
                    if t.rows * t.columns > max_fp:
                        max_fp = t.rows * t.columns
        self.rot_q = self.context.enqueue_create_buffer[DType.uint8](total_q)
        self.rot_s = self.context.enqueue_create_buffer[DType.float32](total_s)
        self.rot_fp = self.context.enqueue_create_buffer[DType.float32](max_fp)
        var fp = Floats(unsafe_from_address=Int(self.rot_fp.unsafe_ptr()))
        var rq = Bytes(unsafe_from_address=Int(self.rot_q.unsafe_ptr()))
        var rs = Floats(unsafe_from_address=Int(self.rot_s.unsafe_ptr()))
        var qoff = 0
        var soff = 0
        for i in range(len(names)):
            var nm = names[i]
            var t = self.model.tensors[nm]
            var elems = t.rows * t.columns
            var grid = (elems + 127) // 128
            if t.kind == 12:
                self.context.enqueue_function[dequant_fp_kernel[12]](self.w(), fp, Int64(t.offset), Int64(t.columns), Int64(t.rows), grid_dim=grid, block_dim=128)
            elif t.kind == 13:
                self.context.enqueue_function[dequant_fp_kernel[13]](self.w(), fp, Int64(t.offset), Int64(t.columns), Int64(t.rows), grid_dim=grid, block_dim=128)
            else:
                self.context.enqueue_function[dequant_fp_kernel[14]](self.w(), fp, Int64(t.offset), Int64(t.columns), Int64(t.rows), grid_dim=grid, block_dim=128)
            var cgrid = (t.rows * (t.columns // 32) + 127) // 128
            self.context.enqueue_function[rotate_quantize_w_kernel](fp, rq, rs, Int64(t.columns), Int64(t.rows), Int64(qoff), Int64(soff), Int64(t.offset), grid_dim=cgrid, block_dim=128)
            self.rot_names.append(nm)
            self.rot_qoff.append(qoff)
            self.rot_soff.append(soff)
            qoff += elems
            soff += t.rows * (t.columns // 32)
        self.context.synchronize()
        self.rot_ready = True
        print("[dp4a-rot] built rotated Q8 copies for", len(names), "tensors; q8_elems=", total_q)

    def matvec_dp4a_rot(mut self, name: String, src: Int, dst: Int) raises:
        var t = self.model.tensors[name]
        if not self.rot_ready:
            self.build_rotated_all()
        var qi = -1
        var si = -1
        for i in range(len(self.rot_names)):
            if self.rot_names[i] == name:
                qi = self.rot_qoff[i]
                si = self.rot_soff[i]
        if qi < 0:
            raise Error("dp4a-rot: no rotated copy for " + name)
        var ra = Floats(unsafe_from_address=Int(self.rot_act.unsafe_ptr()))
        self.context.enqueue_function[rotate_activation_kernel](self.a(), ra, Int64(src), Int64(t.columns), Int64(t.offset), grid_dim=(t.columns // 32 + 127) // 128, block_dim=128)
        var qb = Bytes(unsafe_from_address=Int(self.q8_bytes.unsafe_ptr()))
        var qs = Floats(unsafe_from_address=Int(self.q8_scales.unsafe_ptr()))
        self.context.enqueue_function[quantize_q8_kernel](ra, qb, qs, Int64(src), Int64(t.columns), grid_dim=(t.columns // 32 + 127) // 128, block_dim=128)
        var grid = (t.rows * 32 + 127) // 128
        self.context.enqueue_function[dp4a_rot_matvec_kernel](self.a(), qb, qs, Bytes(unsafe_from_address=Int(self.rot_q.unsafe_ptr())), Floats(unsafe_from_address=Int(self.rot_s.unsafe_ptr())), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(qi), Int64(si), grid_dim=grid, block_dim=128)

    def norm(self, name: String, src: Int, dst: Int, width: Int, groups: Int = 1, scale: Float32 = 1) raises:
        var weight = -1
        if name != "":
            weight = self.model.tensors[name].offset
        self.context.enqueue_function[norm_kernel](self.w(), self.a(), Int64(weight), Int64(src), Int64(dst), Int64(width), Int64(groups), Float32(1e-6), scale, grid_dim=(groups * 32 + 127) // 128, block_dim=128)

    def element(self, op: Int, src: Int, second: Int, dst: Int, count: Int, scale: Float32 = 1) raises:
        if op < 0 or op > 4:
            raise Error("element op outside admitted range 0..4")
        self.context.enqueue_function[element_kernel](self.w(), self.a(), Int64(op), Int64(src), Int64(second), Int64(dst), Int64(count), scale, grid_dim=(count + 127) // 128, block_dim=128)

    def embed(self, name: String, token: Int, dst: Int, scale: Float32) raises:
        var t = self.model.tensors[name]
        self.context.enqueue_function[embedding_kernel](self.w(), self.a(), Int64(t.offset), Int64(t.kind), Int64(t.columns), Int64(token), Int64(dst), scale, grid_dim=(t.columns + 127) // 128, block_dim=128)

    def project_tile(self, name: String, src: Int, dst: Int) raises:
        """One dequant pass over the weight, applied to every tile token.

        K-quant tensors with columns % 256 == 0 take the tiled kernel
        (reduction order preserved, so results match the serial matvec
        bit-for-bit); anything else falls back to per-token matvecs at
        each tile base, which is the serial computation verbatim."""
        var t = self.model.tensors[name]
        if (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 != 0:
            raise Error("K-quant tile projection requires columns % 256 == 0")
        var grid = (t.rows + 3) // 4
        if (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 == 0:
            if self.prefill_batch == 16:
                if t.kind == 12:
                    self.context.enqueue_function[four_matvec_kernel[12, 16]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                elif t.kind == 13:
                    self.context.enqueue_function[four_matvec_kernel[13, 16]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                else:
                    self.context.enqueue_function[four_matvec_kernel[14, 16]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
            elif self.prefill_batch == 8:
                if t.kind == 12:
                    self.context.enqueue_function[four_matvec_kernel[12, 8]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                elif t.kind == 13:
                    self.context.enqueue_function[four_matvec_kernel[13, 8]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                else:
                    self.context.enqueue_function[four_matvec_kernel[14, 8]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
            else:
                if t.kind == 12:
                    self.context.enqueue_function[four_matvec_kernel[12, 4]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                elif t.kind == 13:
                    self.context.enqueue_function[four_matvec_kernel[13, 4]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                else:
                    self.context.enqueue_function[four_matvec_kernel[14, 4]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
        else:
            for token in range(self.prefill_batch):
                var base = token * self.stride
                self.matvec(name, base + src, base + dst)

    def prefill_tile(mut self, tokens: List[Int], start: Int) raises:
        """Admit one tile of prompt tokens with batched projections.

        Mirrors forward() layer-for-layer: embeddings, PLE merge, norms,
        element ops, rope and KV writes run per tile token at its own
        arena base; the projections dequantize each weight once for the
        whole tile; attention stays per-token sequential over the
        shared scores buffer with the serial causal count, so a tile
        token attends to exactly the KV the serial path would give it.
        No logits are produced; the caller keeps the final prompt
        token on forward()."""
        var batch = self.prefill_batch
        if not self.healthy or (batch != 4 and batch != 8 and batch != 16):
            raise Error("Tiled prefill requires a healthy admitted tile")
        if start < 0 or start > len(tokens) - batch or self.position > self.context_length - batch:
            raise Error("Tiled prefill exceeds input or context bounds")
        for t in range(batch):
            if tokens[start + t] < 0 or tokens[start + t] >= self.profile.vocabulary_size:
                raise Error("Prefill token exceeds vocabulary")
        self.healthy = False
        var hidden = self.profile.hidden_size
        var ple_width = self.profile.layer_count * self.profile.per_layer_input_size
        for t in range(batch):
            var base = t * self.stride
            var token = tokens[start + t]
            self.sampler.record(token)
            self.embed("token_embd.weight", token, base + X, sqrt(Float32(hidden)))
            self.embed("per_layer_token_embd.weight", token, base + PLE, 16)
        self.project_tile("per_layer_model_proj.weight", X, PLE_TEMP)
        for t in range(batch):
            var base = t * self.stride
            self.norm("per_layer_proj_norm.weight", base + PLE_TEMP, base + PLE_TEMP, self.profile.per_layer_input_size, self.profile.layer_count, 1.0 / sqrt(Float32(hidden)))
            self.element(1, base + PLE, base + PLE_TEMP, base + PLE, ple_width, 1.0 / sqrt(Float32(2)))
        for layer in range(self.profile.layer_count):
            var prefix = "blk." + String(layer) + "."
            var local = self.profile.is_local(layer)
            var width = self.profile.head_dim(layer)
            var capacity = 512 if local else self.context_length
            var factors = -1 if local else self.model.tensors["rope_freqs.weight"].offset
            var freq_base = Float32(10000 if local else 1000000)
            var kv_layer = self.profile.kv_layer(layer)
            var kv_offset = self.kv_region + self.kv_offsets[kv_layer]
            for t in range(batch):
                var base = t * self.stride
                self.norm(prefix + "attn_norm.weight", base + X, base + N, hidden)
            self.project_tile(prefix + "attn_q.weight", N, Q)
            for t in range(batch):
                var base = t * self.stride
                var position = self.position + t
                self.norm(prefix + "attn_q_norm.weight", base + Q, base + Q, width, self.profile.attention_heads)
                self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(base + Q), Int64(width), Int64(self.profile.attention_heads), Int64(position), freq_base, Int64(factors), grid_dim=(width * self.profile.attention_heads // 2 + 127) // 128, block_dim=128)
            if self.profile.owns_kv(layer):
                self.project_tile(prefix + "attn_k.weight", N, K)
                self.project_tile(prefix + "attn_v.weight", N, V)
                var kv_width = width * self.profile.kv_heads
                for t in range(batch):
                    var base = t * self.stride
                    var position = self.position + t
                    self.norm(prefix + "attn_k_norm.weight", base + K, base + K, width, self.profile.kv_heads)
                    self.norm("", base + V, base + V, width, self.profile.kv_heads)
                    self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(base + K), Int64(width), Int64(self.profile.kv_heads), Int64(position), freq_base, Int64(factors), grid_dim=(kv_width // 2 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[cache_kernel](self.a(), self.kv(), Int64(base + K), Int64(base + V), Int64(kv_offset), Int64(capacity), Int64(kv_width), Int64(position), grid_dim=(kv_width + 127) // 128, block_dim=128)
            for t in range(batch):
                var base = t * self.stride
                var position = self.position + t
                var count = min(position + 1, capacity)
                var start_pos = position + 1 - count
                self.context.enqueue_function[scores_kernel](self.a(), self.kv(), Int64(base + Q), Int64(self.scores_offset), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                self.context.enqueue_function[attention_kernel](self.a(), self.kv(), Int64(self.scores_offset), Int64(base + ATT), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
            self.project_tile(prefix + "attn_output.weight", ATT, TEMP)
            for t in range(batch):
                var base = t * self.stride
                self.norm(prefix + "post_attention_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
                self.norm(prefix + "ffn_norm.weight", base + X, base + N, hidden)
            self.project_tile(prefix + "ffn_up.weight", N, UP)
            self.project_tile(prefix + "ffn_gate.weight", N, GATE)
            for t in range(batch):
                var base = t * self.stride
                self.element(2, base + GATE, base + UP, base + UP, self.profile.ffn_size(layer))
            self.project_tile(prefix + "ffn_down.weight", UP, TEMP)
            for t in range(batch):
                var base = t * self.stride
                self.norm(prefix + "post_ffw_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
            self.project_tile(prefix + "inp_gate.weight", X, N)
            for t in range(batch):
                var base = t * self.stride
                self.element(2, base + N, base + PLE + layer * self.profile.per_layer_input_size, base + N, self.profile.per_layer_input_size)
            self.project_tile(prefix + "proj.weight", N, TEMP)
            for t in range(batch):
                var base = t * self.stride
                self.norm(prefix + "post_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
                self.element(3, base + X, self.model.tensors[prefix + "layer_output_scale.weight"].offset, base + X, hidden)
        self.context.synchronize()
        for t in range(batch):
            self.committed_tokens.append(tokens[start + t])
        self.position += batch
        self.healthy = True

    def project_tile_n(self, name: String, src: Int, dst: Int, n: Int) raises:
        """project_tile at a runtime tile width in {4, 8, 16}."""
        var t = self.model.tensors[name]
        if (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 != 0:
            raise Error("K-quant tile projection requires columns % 256 == 0")
        var grid = (t.rows + 3) // 4
        if (t.kind == 12 or t.kind == 13 or t.kind == 14) and t.columns % 256 == 0:
            if n == 16:
                if t.kind == 12:
                    self.context.enqueue_function[four_matvec_kernel[12, 16]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                elif t.kind == 13:
                    self.context.enqueue_function[four_matvec_kernel[13, 16]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                else:
                    self.context.enqueue_function[four_matvec_kernel[14, 16]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
            elif n == 8:
                if t.kind == 12:
                    self.context.enqueue_function[four_matvec_kernel[12, 8]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                elif t.kind == 13:
                    self.context.enqueue_function[four_matvec_kernel[13, 8]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                else:
                    self.context.enqueue_function[four_matvec_kernel[14, 8]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
            elif n == 4:
                if t.kind == 12:
                    self.context.enqueue_function[four_matvec_kernel[12, 4]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                elif t.kind == 13:
                    self.context.enqueue_function[four_matvec_kernel[13, 4]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
                else:
                    self.context.enqueue_function[four_matvec_kernel[14, 4]](self.w(), self.a(), Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(src), Int64(dst), Int64(self.stride), grid_dim=grid, block_dim=128)
            else:
                raise Error("Tile width must be 4, 8 or 16")
        else:
            for token in range(n):
                var base = token * self.stride
                self.matvec(name, base + src, base + dst)

    def head_tile(self, n: Int) raises:
        """Batched lm_head for a verify tile: hidden rows at N + t*stride
        in the arena, logits rows at t*vocab in the spec buffer."""
        var t = self.model.tensors["token_embd.weight"]
        var grid = (t.rows * 32 + 127) // 128
        var sl = Floats(unsafe_from_address=Int(self.spec_logits.unsafe_ptr()))
        if n == 16:
            if t.kind == 12:
                self.context.enqueue_function[batch_head_kernel[12, 16]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
            elif t.kind == 13:
                self.context.enqueue_function[batch_head_kernel[13, 16]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
            else:
                self.context.enqueue_function[batch_head_kernel[14, 16]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
        elif n == 8:
            if t.kind == 12:
                self.context.enqueue_function[batch_head_kernel[12, 8]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
            elif t.kind == 13:
                self.context.enqueue_function[batch_head_kernel[13, 8]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
            else:
                self.context.enqueue_function[batch_head_kernel[14, 8]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
        elif n == 4:
            if t.kind == 12:
                self.context.enqueue_function[batch_head_kernel[12, 4]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
            elif t.kind == 13:
                self.context.enqueue_function[batch_head_kernel[13, 4]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
            else:
                self.context.enqueue_function[batch_head_kernel[14, 4]](self.w(), self.a(), sl, Int64(t.offset), Int64(t.columns), Int64(t.rows), Int64(N), Int64(0), Int64(self.stride), Int64(self.profile.vocabulary_size), grid_dim=grid, block_dim=128)
        else:
            raise Error("Tile width must be 4, 8 or 16")

    def verify_tile(mut self, tokens: List[Int], n: Int) raises -> List[Int]:
        """One batched verify forward over n tokens (n in {4, 8, 16}).

        Mirrors prefill_tile layer-for-layer for the hidden states
        (tiled projections, per-token element/norm/rope/KV ops) and
        forward() exactly for attention: the same four-way dispatch
        (flash global / flash-local S8 sequence / S8 global / serial)
        runs per tile position with that position's count, so each
        position's logits are the single-token forward's logits for
        the same prefix. Logits land in the spec buffer via the tile
        head kernel (bit-exact per row vs the serial lm_head matvec);
        returns the per-position argmax predictions. On return all n
        tokens are committed (position advanced by n); the caller
        rolls back the rejected tail."""
        if not self.healthy or (n != 4 and n != 8 and n != 16):
            raise Error("Verify tile requires a healthy session and width 4, 8 or 16")
        if self.position < 0 or self.position + n > self.context_length:
            raise Error("Verify tile exceeds context bounds")
        for t in range(n):
            if tokens[t] < 0 or tokens[t] >= self.profile.vocabulary_size:
                raise Error("Verify token exceeds vocabulary")
        self.healthy = False
        # S-1 KV view (the deep-context fix): local (sliding-window)
        # layers attend through a tile-private view -- [the live ring
        # rotated into serial position order][this tile's appends] --
        # instead of the ring itself. With layer-major processing, a
        # shared-KV local layer reads the ring AFTER the owner layer
        # wrote every tile position into it, so an early tile
        # position's window would already hold later positions' K/V
        # in its oldest slots (first divergence: layer 15, the first
        # shared local layer, at depth > 512). In the view, every
        # position's window is one contiguous range in serial order
        # and the live ring is touched only by spec_kv_commit for
        # accepted positions; a rejected tile leaves no trace.
        var view_origin = self.position - 512 if self.position >= 512 else 0
        var kvp = self.kv()
        var vwp = Floats(unsafe_from_address=Int(self.spec_view.unsafe_ptr()))
        for li in range(len(self.spec_local_kv)):
            var koff = self.kv_offsets[self.spec_local_kv[li]]
            var wloc = self.spec_local_widths[li]
            var vbase = self.spec_view_offsets[li]
            var vcap = 512 + n
            self.context.enqueue_function[kv_view_build_kernel](kvp, vwp, Int64(koff), Int64(vbase), Int64(wloc), Int64(view_origin), Int64(512), Int64(512), grid_dim=(wloc + 127) // 128, block_dim=128)
            self.context.enqueue_function[kv_view_build_kernel](kvp, vwp, Int64(koff + 512 * wloc), Int64(vbase + vcap * wloc), Int64(wloc), Int64(view_origin), Int64(512), Int64(512), grid_dim=(wloc + 127) // 128, block_dim=128)
        var hidden = self.profile.hidden_size
        var ple_width = self.profile.layer_count * self.profile.per_layer_input_size
        for t in range(n):
            var base = t * self.stride
            var token = tokens[t]
            self.sampler.record(token)
            self.embed("token_embd.weight", token, base + X, sqrt(Float32(hidden)))
            self.embed("per_layer_token_embd.weight", token, base + PLE, 16)
        self.project_tile_n("per_layer_model_proj.weight", X, PLE_TEMP, n)
        for t in range(n):
            var base = t * self.stride
            self.norm("per_layer_proj_norm.weight", base + PLE_TEMP, base + PLE_TEMP, self.profile.per_layer_input_size, self.profile.layer_count, 1.0 / sqrt(Float32(hidden)))
            self.element(1, base + PLE, base + PLE_TEMP, base + PLE, ple_width, 1.0 / sqrt(Float32(2)))
        for layer in range(self.profile.layer_count):
            var prefix = "blk." + String(layer) + "."
            var local = self.profile.is_local(layer)
            var width = self.profile.head_dim(layer)
            var capacity = 512 if local else self.context_length
            var factors = -1 if local else self.model.tensors["rope_freqs.weight"].offset
            var freq_base = Float32(10000 if local else 1000000)
            var kv_layer = self.profile.kv_layer(layer)
            var kv_offset = self.kv_offsets[kv_layer]
            var attn_base = kv_offset
            var attn_cap = capacity
            var attn_kv = self.kv()
            if local:
                attn_kv = vwp
                for li2 in range(len(self.spec_local_kv)):
                    if self.spec_local_kv[li2] == kv_layer:
                        attn_base = self.spec_view_offsets[li2]
                attn_cap = 512 + n
            for t in range(n):
                var base = t * self.stride
                self.norm(prefix + "attn_norm.weight", base + X, base + N, hidden)
            self.project_tile_n(prefix + "attn_q.weight", N, Q, n)
            for t in range(n):
                var base = t * self.stride
                var position = self.position + t
                self.norm(prefix + "attn_q_norm.weight", base + Q, base + Q, width, self.profile.attention_heads)
                self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(base + Q), Int64(width), Int64(self.profile.attention_heads), Int64(position), freq_base, Int64(factors), grid_dim=(width * self.profile.attention_heads // 2 + 127) // 128, block_dim=128)
            if self.profile.owns_kv(layer):
                self.project_tile_n(prefix + "attn_k.weight", N, K, n)
                self.project_tile_n(prefix + "attn_v.weight", N, V, n)
                var kv_width = width * self.profile.kv_heads
                for t in range(n):
                    var base = t * self.stride
                    var position = self.position + t
                    self.norm(prefix + "attn_k_norm.weight", base + K, base + K, width, self.profile.kv_heads)
                    self.norm("", base + V, base + V, width, self.profile.kv_heads)
                    self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(base + K), Int64(width), Int64(self.profile.kv_heads), Int64(position), freq_base, Int64(factors), grid_dim=(kv_width // 2 + 127) // 128, block_dim=128)
            for t in range(n):
                var base = t * self.stride
                var position = self.position + t
                if self.profile.owns_kv(layer):
                    # The cache write for THIS position lands immediately
                    # before its attention -- never batched ahead. Local
                    # layers write into the tile's private view (append
                    # slot 512 + (position - start)); global layers write
                    # the live cache directly (unique linear slots and
                    # causal reads, so in-loop serial order suffices).
                    var kvw = width * self.profile.kv_heads
                    if local:
                        self.context.enqueue_function[cache_kernel](self.a(), vwp, Int64(base + K), Int64(base + V), Int64(attn_base), Int64(attn_cap), Int64(kvw), Int64(position - view_origin), grid_dim=(kvw + 127) // 128, block_dim=128)
                    else:
                        self.context.enqueue_function[cache_kernel](self.a(), self.kv(), Int64(base + K), Int64(base + V), Int64(kv_offset), Int64(capacity), Int64(kvw), Int64(position), grid_dim=(kvw + 127) // 128, block_dim=128)
                var attn_pos = position - view_origin if local else position
                var count = min(attn_pos + 1, capacity)
                var start_pos = attn_pos + 1 - count
                if self.flash.enabled and not local and count >= 64:
                    var fsplits = flash_split_count(width, count)
                    if width == 256:
                        self.context.enqueue_function[flash_attention_kernel[256]](self.a(), attn_kv, Int64(base + Q), Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(attn_cap), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(fsplits), grid_dim=(self.profile.attention_heads * fsplits * 32 + 127) // 128, block_dim=128)
                    else:
                        self.context.enqueue_function[flash_attention_kernel[512]](self.a(), attn_kv, Int64(base + Q), Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(attn_cap), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(fsplits), grid_dim=(self.profile.attention_heads * fsplits * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[flash_combine_kernel](self.a(), Int64(self.scores_offset), Int64(self.partials_offset), Int64(base + ATT), Int64(width), Int64(self.profile.attention_heads), Int64(fsplits), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
                elif self.flash.enabled and local and count >= 64:
                    self.context.enqueue_function[scores_kernel](self.a(), attn_kv, Int64(base + Q), Int64(self.scores_offset), Int64(attn_base), Int64(attn_cap), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                    comptime LSPLITS = 32
                    self.context.enqueue_function[attention_split_kernel](self.a(), attn_kv, Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(attn_cap), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(LSPLITS), grid_dim=(self.profile.attention_heads * LSPLITS * width + 127) // 128, block_dim=128)
                    self.context.enqueue_function[attention_merge_kernel](self.a(), Int64(self.partials_offset), Int64(base + ATT), Int64(width), Int64(self.profile.attention_heads), Int64(LSPLITS), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
                elif not local and count >= 1024:
                    self.context.enqueue_function[scores_kernel](self.a(), attn_kv, Int64(base + Q), Int64(self.scores_offset), Int64(attn_base), Int64(attn_cap), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                    comptime SPLITS = 32
                    self.context.enqueue_function[attention_split_kernel](self.a(), attn_kv, Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(attn_cap), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(SPLITS), grid_dim=(self.profile.attention_heads * SPLITS * width + 127) // 128, block_dim=128)
                    self.context.enqueue_function[attention_merge_kernel](self.a(), Int64(self.partials_offset), Int64(base + ATT), Int64(width), Int64(self.profile.attention_heads), Int64(SPLITS), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
                else:
                    self.context.enqueue_function[scores_kernel](self.a(), attn_kv, Int64(base + Q), Int64(self.scores_offset), Int64(attn_base), Int64(attn_cap), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[attention_kernel](self.a(), attn_kv, Int64(self.scores_offset), Int64(base + ATT), Int64(attn_base), Int64(attn_cap), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
            self.project_tile_n(prefix + "attn_output.weight", ATT, TEMP, n)
            for t in range(n):
                var base = t * self.stride
                self.norm(prefix + "post_attention_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
                self.norm(prefix + "ffn_norm.weight", base + X, base + N, hidden)
            self.project_tile_n(prefix + "ffn_up.weight", N, UP, n)
            self.project_tile_n(prefix + "ffn_gate.weight", N, GATE, n)
            for t in range(n):
                var base = t * self.stride
                self.element(2, base + GATE, base + UP, base + UP, self.profile.ffn_size(layer))
            self.project_tile_n(prefix + "ffn_down.weight", UP, TEMP, n)
            for t in range(n):
                var base = t * self.stride
                self.norm(prefix + "post_ffw_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
            self.project_tile_n(prefix + "inp_gate.weight", X, N, n)
            for t in range(n):
                var base = t * self.stride
                self.element(2, base + N, base + PLE + layer * self.profile.per_layer_input_size, base + N, self.profile.per_layer_input_size)
            self.project_tile_n(prefix + "proj.weight", N, TEMP, n)
            for t in range(n):
                var base = t * self.stride
                self.norm(prefix + "post_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
                self.element(3, base + X, self.model.tensors[prefix + "layer_output_scale.weight"].offset, base + X, hidden)
        for t in range(n):
            var base = t * self.stride
            self.norm("output_norm.weight", base + X, base + N, hidden)
        self.head_tile(n)
        var vocab = self.profile.vocabulary_size
        var sl = Floats(unsafe_from_address=Int(self.spec_logits.unsafe_ptr()))
        for t in range(n):
            var off = t * vocab
            self.context.enqueue_function[element_kernel](self.w(), sl, Int64(4), Int64(off), Int64(0), Int64(off), Int64(vocab), Float32(30), grid_dim=(vocab + 127) // 128, block_dim=128)
        var preds = List[Int]()
        for t in range(n):
            self.sampler.select(sl, t * vocab, self.spec_output.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]().unsafe_offset(t), vocab, -1, -1)
        self.context.enqueue_copy(self.spec_host_output, self.spec_output)
        self.context.synchronize()
        for t in range(n):
            var r = Int(self.spec_host_output[t])
            if r < 0 or r >= vocab:
                raise Error("Verify tile produced non-finite logits")
            preds.append(r)
        for t in range(n):
            self.committed_tokens.append(tokens[t])
        self.position += n
        self.healthy = True
        return preds^

    def spec_kv_commit(mut self, start_position: Int, keep: Int, n: Int) raises:
        """Scatter the accepted tile appends (the first `keep` of the
        tile's n positions) from the private KV view into the live
        sliding-window rings. Rejected positions never touch the
        ring, so rollback needs no restore at all: the view is
        rebuilt from the ring on the next tile."""
        if keep <= 0:
            return
        var kvp = self.kv()
        var vwp = Floats(unsafe_from_address=Int(self.spec_view.unsafe_ptr()))
        var vcap = 512 + n
        # Append slot of tile index 0 in the view: the view origin is
        # start-512 at depth, else 0 (appends then begin at `start`).
        var aoff = 512 if start_position >= 512 else start_position
        for li in range(len(self.spec_local_kv)):
            var koff = self.kv_offsets[self.spec_local_kv[li]]
            var wloc = self.spec_local_widths[li]
            var vbase = self.spec_view_offsets[li]
            self.context.enqueue_function[kv_scatter_commit_kernel](vwp, kvp, Int64(vbase + aoff * wloc), Int64(koff), Int64(wloc), Int64(start_position), Int64(keep), Int64(512), grid_dim=(wloc + 127) // 128, block_dim=128)
            self.context.enqueue_function[kv_scatter_commit_kernel](vwp, kvp, Int64(vbase + vcap * wloc + aoff * wloc), Int64(koff + 512 * wloc), Int64(wloc), Int64(start_position), Int64(keep), Int64(512), grid_dim=(wloc + 127) // 128, block_dim=128)

    def spec_drafts(self, anchor: Int) -> List[Int]:
        """Prompt-lookup drafts: continuation of the most recent
        occurrence of the history's last bigram, sized to the largest
        admitted draft length (3, 7 or 15, capped by spec.max_draft)
        whose continuation actually exists in the history."""
        var hist = self.committed_tokens.copy()
        hist.append(anchor)
        var total = len(hist)
        var out = List[Int]()
        if total < 3:
            return out^
        var k0 = hist[total - 2]
        var k1 = hist[total - 1]
        var i = total - 3
        while i >= 0:
            if hist[i] == k0 and hist[i + 1] == k1:
                var avail = total - (i + 2)
                var k = 0
                if avail >= 15 and self.spec.max_draft >= 15:
                    k = 15
                elif avail >= 7 and self.spec.max_draft >= 7:
                    k = 7
                elif avail >= 3:
                    k = 3
                if k > 0:
                    for j in range(k):
                        out.append(hist[i + 2 + j])
                    return out^
            i -= 1
        return out^

    def spec_step(mut self, token: Int) raises -> Int:
        """Commit `token` and return the next pending prediction,
        via one speculation round when engaged, else the plain
        forward verbatim. Accepted verified tokens queue behind the
        returned pending in spec_queue (all already committed)."""
        if not self.spec.enabled or self.spec_muted or not self.spec_head_ok or not self.sampler.config.plain_greedy() or self.boolean_grammar.active or self.span_active or self.dp4a.enabled or self.mmvq.enabled or self.lut.enabled:
            return self.forward(token, self.generated_tokens < self.max_new_tokens)
        var remaining = self.max_new_tokens - self.generated_tokens
        if remaining <= 0:
            return self.forward(token, False)
        var drafts = self.spec_drafts(token)
        if len(drafts) == 0 or self.position + len(drafts) + 1 > self.context_length:
            return self.forward(token, self.generated_tokens < self.max_new_tokens)
        var k = len(drafts)
        var tile = List[Int]()
        tile.append(token)
        for d in drafts:
            tile.append(d)
        var start_position = self.position
        var preds = self.verify_tile(tile, k + 1)
        var a = 0
        while a < k and preds[a] == tile[a + 1]:
            a += 1
        # A stop token inside the accepted span ends the turn exactly
        # as the plain path would: it becomes the pending prediction
        # (preds[j-1] == tile[j] by acceptance) and nothing after it
        # stays committed.
        var eos_id = self.tokenizer.vocabulary.eos_token_id
        var turn_id = self.tokenizer.control("<turn|>")
        var eos_tok = self.tokenizer.control("<eos>")
        for j in range(1, a + 1):
            if tile[j] == eos_id or tile[j] == turn_id or tile[j] == eos_tok:
                a = j - 1
                break
        # Token budget: future emissions from this round are the a
        # accepted drafts plus the bonus/corrected prediction.
        if a + 1 > remaining:
            a = remaining - 1
        var keep = a + 1
        self.spec_kv_commit(start_position, keep, k + 1)
        self.position = start_position + keep
        for _ in range(k + 1 - keep):
            _ = self.committed_tokens.pop()
        self.spec_rounds += 1
        self.spec_accepted += a
        self.spec_proposed += k
        self.spec_turn_rounds += 1
        self.spec_turn_accepted += a
        if self.spec_turn_rounds >= 8 and self.spec_turn_accepted * 5 < self.spec_turn_rounds * 6:
            # Adaptive admission (Cadence-shaped): mean accepted
            # drafts per round under 1.2 means the verify tile costs
            # more than the tokens it buys on this traffic; mute
            # speculation for the rest of the turn (plain path).
            self.spec_muted = True
        self.spec_queue.clear()
        self.spec_qpos = 0
        for j in range(1, a + 1):
            self.spec_queue.append(tile[j])
        self.spec_queue.append(preds[a])
        var first = self.spec_queue[0]
        self.spec_qpos = 1
        if self.spec_qpos >= len(self.spec_queue):
            self.spec_queue.clear()
            self.spec_qpos = 0
        return first

    def spec_next_pending(mut self, token: Int) raises -> Int:
        """Next pending after emitting `token`: drain the verified
        queue first (those tokens are already committed; forwarding
        again would double-commit), else speculate or forward."""
        if self.spec_qpos < len(self.spec_queue):
            var p = self.spec_queue[self.spec_qpos]
            self.spec_qpos += 1
            if self.spec_qpos >= len(self.spec_queue):
                self.spec_queue.clear()
                self.spec_qpos = 0
            return p
        return self.spec_step(token)


    def batch_tokenize(mut self, system: String, prompt: String) raises -> List[Int]:
        """The begin_turn position-0 token build (BOS + optional
        system message + user message + generation prompt), shared
        by every sequence of a batch round."""
        var tokens = List[Int]()
        tokens.append(self.tokenizer.vocabulary.bos_token_id)
        if system != "":
            self.tokenizer.append_message(tokens, "system", system)
        self.tokenizer.append_message(tokens, "user", prompt)
        self.tokenizer.append_generation_prompt(tokens)
        return tokens^

    def batch_forward(mut self, tokens: List[Int], positions: List[Int]) raises -> List[Int]:
        """One batched decode step: batch.size independent sequences,
        one new token each, through ONE weight pass.

        Mirrors forward() per sequence and verify_tile() per row:
        embeddings/PLE/norms/element ops run per row at that row's
        arena base; the projections run ONCE per layer through
        project_tile_n at tile width 4 (batch 2 pads rows 2..3 with
        a mirror of row 0 whose outputs are discarded -- projections
        are pure per-row functions, so pad rows cannot contaminate
        real rows); attention runs per sequence against that
        sequence's own KV region (region s at s * cache_elements in
        the one cache buffer) with forward()'s exact four-way
        dispatch. Per-sequence KV is per-sequence ring/linear
        buffers in the region -- PagedKVCache (core/mimir_well) is
        a host page allocator not connected to the GPU attention
        path, and regions give every kernel its existing
        (pointer, offset) contract unchanged.

        Aliasing discipline (the S-1 law): a step commits exactly
        ONE new position per sequence, and that sequence's cache
        write lands immediately before its attention within the
        layer loop, so a shared-KV local layer can only ever read
        committed positions plus the current one -- the serial
        forward's own invariant. No tile-private view is needed
        because no second uncommitted position of the sequence
        exists in its ring.
        """
        comptime TW = 4
        if not self.healthy or not self.batch.enabled:
            raise Error("Batch forward requires a healthy batch-enabled session")
        var real = self.batch.size
        if len(tokens) != real or len(positions) != real:
            raise Error("Batch forward requires exactly batch.size tokens and positions")
        for s in range(real):
            if tokens[s] < 0 or tokens[s] >= self.profile.vocabulary_size:
                raise Error("Batch token exceeds vocabulary")
            if positions[s] < 0 or positions[s] >= self.context_length:
                raise Error("Batch position exceeds context bounds")
        self.healthy = False
        var hidden = self.profile.hidden_size
        var ple_width = self.profile.layer_count * self.profile.per_layer_input_size
        for t in range(TW):
            var base = t * self.stride
            var token = tokens[t] if t < real else tokens[0]
            if t < real:
                self.sampler.record(token)
            self.embed("token_embd.weight", token, base + X, sqrt(Float32(hidden)))
            self.embed("per_layer_token_embd.weight", token, base + PLE, 16)
        self.project_tile_n("per_layer_model_proj.weight", X, PLE_TEMP, TW)
        for t in range(TW):
            var base = t * self.stride
            self.norm("per_layer_proj_norm.weight", base + PLE_TEMP, base + PLE_TEMP, self.profile.per_layer_input_size, self.profile.layer_count, 1.0 / sqrt(Float32(hidden)))
            self.element(1, base + PLE, base + PLE_TEMP, base + PLE, ple_width, 1.0 / sqrt(Float32(2)))
        for layer in range(self.profile.layer_count):
            var prefix = "blk." + String(layer) + "."
            var local = self.profile.is_local(layer)
            var width = self.profile.head_dim(layer)
            var capacity = 512 if local else self.context_length
            var factors = -1 if local else self.model.tensors["rope_freqs.weight"].offset
            var freq_base = Float32(10000 if local else 1000000)
            var kv_layer = self.profile.kv_layer(layer)
            for t in range(TW):
                var base = t * self.stride
                self.norm(prefix + "attn_norm.weight", base + X, base + N, hidden)
            self.project_tile_n(prefix + "attn_q.weight", N, Q, TW)
            for t in range(TW):
                var base = t * self.stride
                var position = positions[t] if t < real else positions[0]
                self.norm(prefix + "attn_q_norm.weight", base + Q, base + Q, width, self.profile.attention_heads)
                self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(base + Q), Int64(width), Int64(self.profile.attention_heads), Int64(position), freq_base, Int64(factors), grid_dim=(width * self.profile.attention_heads // 2 + 127) // 128, block_dim=128)
            if self.profile.owns_kv(layer):
                self.project_tile_n(prefix + "attn_k.weight", N, K, TW)
                self.project_tile_n(prefix + "attn_v.weight", N, V, TW)
                var kv_width = width * self.profile.kv_heads
                for s in range(real):
                    var base = s * self.stride
                    var position = positions[s]
                    self.norm(prefix + "attn_k_norm.weight", base + K, base + K, width, self.profile.kv_heads)
                    self.norm("", base + V, base + V, width, self.profile.kv_heads)
                    self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(base + K), Int64(width), Int64(self.profile.kv_heads), Int64(position), freq_base, Int64(factors), grid_dim=(kv_width // 2 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[cache_kernel](self.a(), self.kv(), Int64(base + K), Int64(base + V), Int64(s * self.cache_elements + self.kv_offsets[kv_layer]), Int64(capacity), Int64(kv_width), Int64(position), grid_dim=(kv_width + 127) // 128, block_dim=128)
            for s in range(real):
                var base = s * self.stride
                var position = positions[s]
                var attn_base = s * self.cache_elements + self.kv_offsets[kv_layer]
                var count = min(position + 1, capacity)
                var start_pos = position + 1 - count
                if self.flash.enabled and not local and count >= 64:
                    var fsplits = flash_split_count(width, count)
                    if width == 256:
                        self.context.enqueue_function[flash_attention_kernel[256]](self.a(), self.kv(), Int64(base + Q), Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(capacity), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(fsplits), grid_dim=(self.profile.attention_heads * fsplits * 32 + 127) // 128, block_dim=128)
                    else:
                        self.context.enqueue_function[flash_attention_kernel[512]](self.a(), self.kv(), Int64(base + Q), Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(capacity), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(fsplits), grid_dim=(self.profile.attention_heads * fsplits * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[flash_combine_kernel](self.a(), Int64(self.scores_offset), Int64(self.partials_offset), Int64(base + ATT), Int64(width), Int64(self.profile.attention_heads), Int64(fsplits), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
                elif self.flash.enabled and local and count >= 64:
                    self.context.enqueue_function[scores_kernel](self.a(), self.kv(), Int64(base + Q), Int64(self.scores_offset), Int64(attn_base), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                    comptime LSPLITS = 32
                    self.context.enqueue_function[attention_split_kernel](self.a(), self.kv(), Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(LSPLITS), grid_dim=(self.profile.attention_heads * LSPLITS * width + 127) // 128, block_dim=128)
                    self.context.enqueue_function[attention_merge_kernel](self.a(), Int64(self.partials_offset), Int64(base + ATT), Int64(width), Int64(self.profile.attention_heads), Int64(LSPLITS), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
                elif not local and count >= 1024:
                    self.context.enqueue_function[scores_kernel](self.a(), self.kv(), Int64(base + Q), Int64(self.scores_offset), Int64(attn_base), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                    comptime SPLITS = 32
                    self.context.enqueue_function[attention_split_kernel](self.a(), self.kv(), Int64(self.scores_offset), Int64(self.partials_offset), Int64(attn_base), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), Int64(SPLITS), grid_dim=(self.profile.attention_heads * SPLITS * width + 127) // 128, block_dim=128)
                    self.context.enqueue_function[attention_merge_kernel](self.a(), Int64(self.partials_offset), Int64(base + ATT), Int64(width), Int64(self.profile.attention_heads), Int64(SPLITS), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
                else:
                    self.context.enqueue_function[scores_kernel](self.a(), self.kv(), Int64(base + Q), Int64(self.scores_offset), Int64(attn_base), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                    self.context.enqueue_function[attention_kernel](self.a(), self.kv(), Int64(self.scores_offset), Int64(base + ATT), Int64(attn_base), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start_pos), Int64(count), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
            self.project_tile_n(prefix + "attn_output.weight", ATT, TEMP, TW)
            for t in range(TW):
                var base = t * self.stride
                self.norm(prefix + "post_attention_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
                self.norm(prefix + "ffn_norm.weight", base + X, base + N, hidden)
            self.project_tile_n(prefix + "ffn_up.weight", N, UP, TW)
            self.project_tile_n(prefix + "ffn_gate.weight", N, GATE, TW)
            for t in range(TW):
                var base = t * self.stride
                self.element(2, base + GATE, base + UP, base + UP, self.profile.ffn_size(layer))
            self.project_tile_n(prefix + "ffn_down.weight", UP, TEMP, TW)
            for t in range(TW):
                var base = t * self.stride
                self.norm(prefix + "post_ffw_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
            self.project_tile_n(prefix + "inp_gate.weight", X, N, TW)
            for t in range(TW):
                var base = t * self.stride
                self.element(2, base + N, base + PLE + layer * self.profile.per_layer_input_size, base + N, self.profile.per_layer_input_size)
            self.project_tile_n(prefix + "proj.weight", N, TEMP, TW)
            for t in range(TW):
                var base = t * self.stride
                self.norm(prefix + "post_norm.weight", base + TEMP, base + TEMP, hidden)
                self.element(1, base + X, base + TEMP, base + X, hidden)
                self.element(3, base + X, self.model.tensors[prefix + "layer_output_scale.weight"].offset, base + X, hidden)
        for t in range(TW):
            var base = t * self.stride
            self.norm("output_norm.weight", base + X, base + N, hidden)
        self.head_tile(TW)
        var vocab = self.profile.vocabulary_size
        var sl = Floats(unsafe_from_address=Int(self.spec_logits.unsafe_ptr()))
        for t in range(TW):
            var off = t * vocab
            self.context.enqueue_function[element_kernel](self.w(), sl, Int64(4), Int64(off), Int64(0), Int64(off), Int64(vocab), Float32(30), grid_dim=(vocab + 127) // 128, block_dim=128)
        for s in range(real):
            self.sampler.select(sl, s * vocab, self.spec_output.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]().unsafe_offset(s), vocab, -1, -1)
        self.context.enqueue_copy(self.spec_host_output, self.spec_output)
        self.context.synchronize()
        var preds = List[Int]()
        for s in range(real):
            var r = Int(self.spec_host_output[s])
            if r < 0 or r >= vocab:
                raise Error("Batch forward produced non-finite logits")
            preds.append(r)
        self.healthy = True
        return preds^

    def batch_generate(mut self, prompts: List[String], systems: List[String], max_tokens: List[Int], timeout_ms: Int) raises -> List[BatchOutcome]:
        """Generate for batch.size independent one-shot documents.

        Each sequence is prefilled into its own KV region with the
        production prefill path (prefill_tile / forward at that
        region, so per-sequence prefill is the single-sequence
        prefill by construction), then all sequences decode in
        lockstep through batch_forward: per-sequence EOS/stop,
        token budget and finish reason are tracked host-side per
        sequence, exactly the next_chunk discipline, except a
        finished sequence's closing EOS forward is skipped (its
        region is discarded with the round; no next turn exists).
        Finished sequences keep a frozen position and are fed EOS;
        their rows compute but are never read, and their position
        can never advance into a neighbour's region.
        """
        if not self.batch.enabled:
            raise Error("Batch generation requires a batch-enabled session")
        if not self.healthy or self.generating:
            raise Error("Batch generation requires an idle healthy session")
        if self.sampler.config.repetition_penalty != 1:
            raise Error("Batch serving requires repetition penalty 1 (the sampler history is session-shared)")
        if self.boolean_grammar.active or self.span_active:
            raise Error("Batch serving does not admit grammar or image spans")
        var real = self.batch.size
        if len(prompts) != real or len(systems) != real or len(max_tokens) != real:
            raise Error("Batch generation requires exactly batch.size prompts, systems and limits")
        var deadline = monotonic_milliseconds() + timeout_ms if timeout_ms > 0 else 0
        var gen_tokens = List[List[Int]]()
        var pending = List[Int]()
        var pos = List[Int]()
        var active = List[Bool]()
        var finish = List[String]()
        var gen_count = List[Int]()
        var prompt_count = List[Int]()
        var inputs = List[Int]()
        for s in range(real):
            gen_tokens.append(List[Int]())
            pending.append(-1)
            pos.append(0)
            active.append(True)
            finish.append(String(""))
            gen_count.append(0)
            prompt_count.append(0)
            inputs.append(0)
        for s in range(real):
            var tokens = self.batch_tokenize(systems[s], prompts[s])
            prompt_count[s] = len(tokens)
            if prompts[s].byte_length() == 0 or max_tokens[s] < 1 or len(tokens) + max_tokens[s] + 1 > self.context_length:
                active[s] = False
                finish[s] = "error_context"
                continue
            self.kv_region = s * self.cache_elements
            self.position = 0
            self.committed_tokens.clear()
            var i = 0
            while i < len(tokens):
                if self.prefill_batch > 1 and len(tokens) - 1 - i >= self.prefill_batch:
                    self.prefill_tile(tokens, i)
                    i += self.prefill_batch
                    continue
                pending[s] = self.forward(tokens[i], i == len(tokens) - 1)
                i += 1
            pos[s] = self.position
        self.kv_region = 0
        self.position = 0
        self.committed_tokens.clear()
        var eos_id = self.tokenizer.vocabulary.eos_token_id
        var turn_id = self.tokenizer.control("<turn|>")
        var eos_tok = self.tokenizer.control("<eos>")
        while True:
            var any_active = False
            for s in range(real):
                if active[s]:
                    any_active = True
            if not any_active:
                break
            if deadline > 0 and monotonic_milliseconds() > deadline:
                for s in range(real):
                    if active[s]:
                        active[s] = False
                        finish[s] = "timeout"
                break
            for s in range(real):
                if not active[s]:
                    inputs[s] = eos_id
                    continue
                var tok = pending[s]
                if tok == eos_id or tok == turn_id or tok == eos_tok:
                    active[s] = False
                    finish[s] = "eos"
                    inputs[s] = eos_id
                    continue
                var lst = gen_tokens[s].copy()
                lst.append(tok)
                gen_tokens[s] = lst.copy()
                gen_count[s] += 1
                inputs[s] = tok
                if gen_count[s] >= max_tokens[s]:
                    active[s] = False
                    finish[s] = "length"
            var any_left = False
            for s in range(real):
                if active[s]:
                    any_left = True
            if not any_left:
                break
            var preds = self.batch_forward(inputs, pos)
            for s in range(real):
                if active[s]:
                    pending[s] = preds[s]
                    pos[s] += 1
        var out = List[BatchOutcome]()
        for s in range(real):
            var decoder = RuneStreamDecoder()
            var text = String("")
            for tok in gen_tokens[s]:
                var spelling = self.tokenizer.vocabulary.vocab[tok].replace("▁", " ")
                text += decoder.decode_token(spelling)
            text += decoder.flush()
            out.append(BatchOutcome(text, prompt_count[s], gen_count[s], finish[s]))
        return out^


    def _check_span(mut self, start: Int, count: Int) raises:
        if self.generating:
            raise Error("Cannot arm an image span during generation")
        if self.span_active:
            raise Error("An image span is already armed; clear it first")
        if count < 1 or count > SPAN_CAPACITY_ROWS:
            raise Error("Image span row count out of range")
        if start < self.position or start + count > self.context_length:
            raise Error("Image span lies outside the session's remaining context")

    def set_image_span(mut self, start: Int, rows: List[Float32]) raises:
        # Arm encoder soft-token rows: forward() writes row
        # (position - start) over the token embedding at each sequence
        # position in [start, start + count). Fail-closed; the caller
        # verifies the row count against the encoder before arming.
        var width = self.profile.hidden_size
        if len(rows) == 0 or len(rows) % width != 0:
            raise Error("Image span rows do not match the model hidden size")
        self._check_span(start, len(rows) // width)
        var capacity = SPAN_CAPACITY_ROWS * width
        var staging = self.context.enqueue_create_host_buffer[DType.float32](capacity)
        for i in range(capacity):
            staging[i] = Float32(0)
        for i in range(len(rows)):
            staging[i] = rows[i]
        self.context.enqueue_copy(self.span_buffer, staging)
        self.context.synchronize()
        self.span_start = start
        self.span_count = len(rows) // width
        self.span_active = True

    def set_control_span(mut self, start: Int, count: Int, token: Int) raises:
        # Gate-A control: fill the span with the token's OWN embedding
        # rows, produced device-side by embedding_kernel itself, so a
        # span run must reproduce the plain run bit-exactly.
        var width = self.profile.hidden_size
        var t = self.model.tensors["token_embd.weight"]
        if Int(t.columns) != width:
            raise Error("Control span: token embedding width mismatch")
        self._check_span(start, count)
        var span = Floats(unsafe_from_address=Int(self.span_buffer.unsafe_ptr()))
        for k in range(count):
            self.context.enqueue_function[embedding_kernel](self.w(), span, Int64(t.offset), Int64(t.kind), Int64(t.columns), Int64(token), Int64(k * width), sqrt(Float32(width)), grid_dim=(width + 127) // 128, block_dim=128)
        self.context.synchronize()
        self.span_start = start
        self.span_count = count
        self.span_active = True

    def clear_image_span(mut self):
        self.span_active = False
        self.span_start = -1
        self.span_count = 0

    def forward(mut self, token: Int, need_logits: Bool = True) raises -> Int:
        if not self.healthy:
            raise Error("CUDA session cannot be reused after an execution failure")
        if token < 0 or token >= self.profile.vocabulary_size or self.position >= self.context_length:
            raise Error("Gemma 4 token/context bound exceeded")
        # Poison until the complete token operation has succeeded.
        self.healthy = False
        self.sampler.record(token)
        self.embed("token_embd.weight", token, X, sqrt(Float32(self.profile.hidden_size)))
        if self.span_active and self.position >= self.span_start and self.position < self.span_start + self.span_count:
            self.context.enqueue_function[span_copy_kernel](self.a(), Floats(unsafe_from_address=Int(self.span_buffer.unsafe_ptr())), Int64(self.position - self.span_start), Int64(self.profile.hidden_size), Int64(X), grid_dim=(self.profile.hidden_size + 127) // 128, block_dim=128)
        self.embed("per_layer_token_embd.weight", token, PLE, 16)
        self.matvec("per_layer_model_proj.weight", X, PLE_TEMP)
        self.norm("per_layer_proj_norm.weight", PLE_TEMP, PLE_TEMP, self.profile.per_layer_input_size, self.profile.layer_count, 1.0 / sqrt(Float32(self.profile.hidden_size)))
        self.element(1, PLE, PLE_TEMP, PLE, self.profile.layer_count * self.profile.per_layer_input_size, 1.0 / sqrt(Float32(2)))
        for layer in range(self.profile.layer_count):
            var prefix = "blk." + String(layer) + "."
            var local = self.profile.is_local(layer)
            var width = self.profile.head_dim(layer)
            var capacity = 512 if local else self.context_length
            var factors = -1 if local else self.model.tensors["rope_freqs.weight"].offset
            var freq_base = Float32(10000 if local else 1000000)
            var kv_layer = self.profile.kv_layer(layer)
            var kv_offset = self.kv_region + self.kv_offsets[kv_layer]
            self.norm(prefix + "attn_norm.weight", X, N, self.profile.hidden_size)
            self.matvec_decode(prefix + "attn_q.weight", N, Q, 3, layer)
            self.norm(prefix + "attn_q_norm.weight", Q, Q, width, self.profile.attention_heads)
            self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(Q), Int64(width), Int64(self.profile.attention_heads), Int64(self.position), freq_base, Int64(factors), grid_dim=(width * self.profile.attention_heads // 2 + 127) // 128, block_dim=128)
            if self.profile.owns_kv(layer):
                self.matvec_decode(prefix + "attn_k.weight", N, K, 4, layer)
                self.matvec_decode(prefix + "attn_v.weight", N, V, 5, layer)
                self.norm(prefix + "attn_k_norm.weight", K, K, width, self.profile.kv_heads)
                self.norm("", V, V, width, self.profile.kv_heads)
                var kv_width = width * self.profile.kv_heads
                self.context.enqueue_function[rope_kernel](self.w(), self.a(), Int64(K), Int64(width), Int64(self.profile.kv_heads), Int64(self.position), freq_base, Int64(factors), grid_dim=(kv_width // 2 + 127) // 128, block_dim=128)
                self.context.enqueue_function[cache_kernel](self.a(), self.kv(), Int64(K), Int64(V), Int64(kv_offset), Int64(capacity), Int64(kv_width), Int64(self.position), grid_dim=(kv_width + 127) // 128, block_dim=128)
            var count = min(self.position + 1, capacity)
            var start = self.position + 1 - count
            if self.flash.enabled and not local and count >= 64:
                # F-1 flash-decoding (global layers): one fused pass,
                # online softmax per (head, split) warp + combine.
                # Meta (m, l) pairs ride the scores region, unused here.
                var fsplits = flash_split_count(width, count)
                if width == 256:
                    self.context.enqueue_function[flash_attention_kernel[256]](self.a(), self.kv(), Int64(Q), Int64(self.scores_offset), Int64(self.partials_offset), Int64(kv_offset), Int64(capacity), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), Int64(fsplits), grid_dim=(self.profile.attention_heads * fsplits * 32 + 127) // 128, block_dim=128)
                else:
                    self.context.enqueue_function[flash_attention_kernel[512]](self.a(), self.kv(), Int64(Q), Int64(self.scores_offset), Int64(self.partials_offset), Int64(kv_offset), Int64(capacity), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), Int64(fsplits), grid_dim=(self.profile.attention_heads * fsplits * 32 + 127) // 128, block_dim=128)
                self.context.enqueue_function[flash_combine_kernel](self.a(), Int64(self.scores_offset), Int64(self.partials_offset), Int64(ATT), Int64(width), Int64(self.profile.attention_heads), Int64(fsplits), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
            elif self.flash.enabled and local and count >= 64:
                # F-1 dispatch (measured): local layers take the S8
                # sequence under the flash flag — flash loses to it at
                # 256x512 (47.3 vs 41.1 us) and the production local
                # path is the 220.7 us serial sequence.
                self.context.enqueue_function[scores_kernel](self.a(), self.kv(), Int64(Q), Int64(self.scores_offset), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                comptime LSPLITS = 32
                self.context.enqueue_function[attention_split_kernel](self.a(), self.kv(), Int64(self.scores_offset), Int64(self.partials_offset), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), Int64(LSPLITS), grid_dim=(self.profile.attention_heads * LSPLITS * width + 127) // 128, block_dim=128)
                self.context.enqueue_function[attention_merge_kernel](self.a(), Int64(self.partials_offset), Int64(ATT), Int64(width), Int64(self.profile.attention_heads), Int64(LSPLITS), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
            elif not local and count >= 1024:
                self.context.enqueue_function[scores_kernel](self.a(), self.kv(), Int64(Q), Int64(self.scores_offset), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                # S8 split-K (flash-decoding): the serial attention scan is
                # one thread per (head, dim) looping over the whole depth --
                # the measured 6.7 us/depth-token slope lives in the global
                # (window-uncapped) layers. Partition depth over 32 splits
                # into partials, then merge in split order. Summation order
                # differs from serial, so this path is float-tolerance, not
                # bit-exact; local (SWA-512) layers and short depths keep
                # the serial kernel verbatim.
                comptime SPLITS = 32
                self.context.enqueue_function[attention_split_kernel](self.a(), self.kv(), Int64(self.scores_offset), Int64(self.partials_offset), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), Int64(SPLITS), grid_dim=(self.profile.attention_heads * SPLITS * width + 127) // 128, block_dim=128)
                self.context.enqueue_function[attention_merge_kernel](self.a(), Int64(self.partials_offset), Int64(ATT), Int64(width), Int64(self.profile.attention_heads), Int64(SPLITS), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
            else:
                self.context.enqueue_function[scores_kernel](self.a(), self.kv(), Int64(Q), Int64(self.scores_offset), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), grid_dim=(self.profile.attention_heads * count * 32 + 127) // 128, block_dim=128)
                self.context.enqueue_function[softmax_kernel](self.a(), Int64(self.scores_offset), Int64(count), Int64(self.profile.attention_heads), grid_dim=(self.profile.attention_heads * 32 + 127) // 128, block_dim=128)
                self.context.enqueue_function[attention_kernel](self.a(), self.kv(), Int64(self.scores_offset), Int64(ATT), Int64(kv_offset), Int64(capacity), Int64(width), Int64(self.profile.attention_heads), Int64(self.profile.kv_heads), Int64(start), Int64(count), grid_dim=(self.profile.attention_heads * width + 127) // 128, block_dim=128)
            self.matvec_decode(prefix + "attn_output.weight", ATT, TEMP, 2, layer)
            self.norm(prefix + "post_attention_norm.weight", TEMP, TEMP, self.profile.hidden_size)
            self.element(1, X, TEMP, X, self.profile.hidden_size)
            self.norm(prefix + "ffn_norm.weight", X, N, self.profile.hidden_size)
            self.matvec_decode(prefix + "ffn_up.weight", N, UP, 0, layer)
            self.matvec_decode(prefix + "ffn_gate.weight", N, GATE, 0, layer)
            self.element(2, GATE, UP, UP, self.profile.ffn_size(layer))
            self.matvec_decode(prefix + "ffn_down.weight", UP, TEMP, 1, layer)
            self.norm(prefix + "post_ffw_norm.weight", TEMP, TEMP, self.profile.hidden_size)
            self.element(1, X, TEMP, X, self.profile.hidden_size)
            self.matvec(prefix + "inp_gate.weight", X, N)
            self.element(2, N, PLE + layer * self.profile.per_layer_input_size, N, self.profile.per_layer_input_size)
            self.matvec(prefix + "proj.weight", N, TEMP)
            self.norm(prefix + "post_norm.weight", TEMP, TEMP, self.profile.hidden_size)
            self.element(1, X, TEMP, X, self.profile.hidden_size)
            self.element(3, X, self.model.tensors[prefix + "layer_output_scale.weight"].offset, X, self.profile.hidden_size)
        var result = -1
        if need_logits:
            self.norm("output_norm.weight", X, N, self.profile.hidden_size)
            self.matvec("token_embd.weight", N, self.logits_offset)
            self.element(4, self.logits_offset, 0, self.logits_offset, self.profile.vocabulary_size, 30)
            if self.boolean_grammar.active:
                self.sampler.select_boolean_json(self.a(), self.logits_offset,
                    self.output.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
                    self.boolean_grammar.next_ids())
            else:
                self.sampler.select(self.a(), self.logits_offset, self.output.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](), self.profile.vocabulary_size, -1, -1)
            self.context.enqueue_copy(self.host_output, self.output)
            self.context.synchronize()
            result = Int(self.host_output[0])
            if result < 0 or result >= self.profile.vocabulary_size:
                raise Error("Gemma 4 CUDA produced non-finite logits")
        else:
            self.context.synchronize()
        self.position += 1
        self.committed_tokens.append(token)
        self.healthy = True
        return result

    # Long-prompt watching (Janas road J-059) -- host contract:
    # this loop is a prompt read at width 1. The progress
    # account lives in core/prompt_progress.mojo: the host
    # builds the plan from prompt_tokens (set before the loop
    # below) at width 1, and takes progress_record() per
    # completed token boundary; the 10% step throttle caps the
    # read at 10 records. This session consumes NO progress
    # plan yet and emits nothing while it reads -- the sink it
    # would report to is a named missing piece (docs/janas/
    # J059_LONG_PROMPT_WATCHING.md section 3), not faked here.
    def begin_turn(mut self, prompt: String, system: String, max_tokens: Int) raises:
        """Admit and prefill a turn without truncating existing conversation KV."""
        if self.reset_required:
            raise Error("Interrupted prefill requires an explicit conversation reset")
        if not self.healthy or self.generating:
            raise Error("CUDA session is busy or unusable")
        if prompt.byte_length() == 0 or prompt.byte_length() > 65536:
            raise Error("Chat prompt must contain 1..65536 UTF-8 bytes")
        if max_tokens < 1:
            raise Error("Chat completion limit must be positive")
        if self.boolean_grammar.active and max_tokens < self.boolean_grammar.maximum_tokens():
            raise Error("Boolean JSON needs enough completion tokens for either literal")
        var tokens = List[Int]()
        if self.position == 0:
            tokens.append(self.tokenizer.vocabulary.bos_token_id)
            if self.tool_name != "":
                self.tokenizer.append_zero_arg_tool_system(tokens, system,
                    self.tool_name, self.tool_description)
            elif system != "":
                self.tokenizer.append_message(tokens, "system", system)
        else:
            self.tokenizer.append_text(tokens, "\n")
        self.tokenizer.append_message(tokens, "user", prompt)
        self.tokenizer.append_generation_prompt(tokens)
        if max_tokens > self.context_length - self.position - len(tokens) - 1:
            raise Error("Chat context cannot fit history, prompt and requested maximum completion; history was not truncated")
        self.prompt_tokens = len(tokens)
        self.generated_tokens = 0
        self.max_new_tokens = max_tokens
        self.finish_reason = ""
        self.decoder = RuneStreamDecoder()
        self.spec_queue.clear()
        self.spec_qpos = 0
        self.spec_muted = False
        self.spec_turn_rounds = 0
        self.spec_turn_accepted = 0
        self.control.start()
        var reuse = 0
        self.reused_prompt_tokens = 0
        if self.position == 0 and self.prefix_cache:
            reuse = reusable_prompt_prefix(self.cached_tokens, tokens)
            # Prefix reuse is sound only while every cached position's KV
            # is still in place. Local (sliding-window) layers store KV in
            # a ring of 512 slots (cache_kernel: slot = position % 512),
            # so a cached turn longer than 512 positions has overwritten
            # its own early local KV with later positions' K/V. Reusing
            # that prefix would make local attention read K/V belonging
            # to other positions, corrupting logits for the whole turn
            # (observed: degenerate repeats and instant-<turn|> empty
            # 200s on repeated prompts after a long turn). Global layers
            # (capacity = context) are unaffected. Cap: reuse only when
            # the cached turn fits the local window, so no slot has been
            # overwritten; longer cached turns re-prefill in full.
            if len(self.cached_tokens) > 512:
                reuse = 0
        var i = 0
        while i < len(tokens):
            var reason: String
            try:
                reason = self.control.stop_reason()
            except:
                self.reset_required = True
                self.finish_reason = "control_error"
                raise
            if reason != "":
                self.reset_required = True
                self.finish_reason = reason
                self.pending_token = -1
                raise Error("CUDA prefill " + reason + "; explicit reset required")
            if i < reuse:
                # Exact token/position equality preserves KV (see Llama 3):
                # KV at a position is a pure function of the weights and
                # the token ids before it, all identical by the exact-match
                # gate. Rebuild only the sampler record and the committed
                # history; poison until the sync succeeds so a failed reuse
                # can never be consumed.
                self.healthy = False
                self.sampler.record(tokens[i])
                self.context.synchronize()
                self.position += 1
                self.committed_tokens.append(tokens[i])
                self.reused_prompt_tokens += 1
                self.healthy = True
                i += 1
                continue
            if self.prefill_batch > 1 and len(tokens) - 1 - i >= self.prefill_batch:
                self.prefill_tile(tokens, i)
                i += self.prefill_batch
                continue
            self.pending_token = self.forward(tokens[i], i == len(tokens) - 1)
            i += 1
        self.generating = True

    def reset(mut self) raises:
        if not self.healthy or self.generating:
            raise Error("Cannot reset a busy or failed CUDA session")
        self.healthy = False
        if self.prefix_cache:
            self.cached_tokens = self.committed_tokens.copy()
        self.sampler.clear()
        self.context.synchronize()
        self.position = 0
        self.generated_tokens = 0
        self.prompt_tokens = 0
        self.reused_prompt_tokens = 0
        self.pending_token = -1
        self.finish_reason = "reset"
        self.committed_tokens.clear()
        self.spec_queue.clear()
        self.spec_qpos = 0
        self.reset_required = False
        self.boolean_grammar.clear()
        self.clear_image_span()
        self.tool_name = ""
        self.tool_description = ""
        self.control.deadline_ms = 0
        self.decoder = RuneStreamDecoder()
        self.healthy = True

    def conversation_tokens(self) -> List[Int]:
        """Returns the exact token stream already committed to conversation KV."""
        return self.committed_tokens.copy()

    def restore_conversation(
        mut self, tokens: List[Int], sampler_draws: Int
    ) raises:
        """Replays one validated exact token stream into an empty session."""
        if not self.healthy or self.generating or self.position != 0:
            raise Error("Conversation restore requires an empty healthy CUDA session")
        if len(tokens) > self.context_length:
            raise Error("Saved conversation exceeds this session context")
        if sampler_draws < 0:
            raise Error("Saved sampler draw count must not be negative")
        for token in tokens:
            if token < 0 or token >= self.profile.vocabulary_size:
                raise Error("Saved conversation token is outside the model vocabulary")
        var restored = 0
        while restored < len(tokens):
            if self.prefill_batch > 1 and len(tokens) - restored >= self.prefill_batch:
                self.prefill_tile(tokens, restored)
                restored += self.prefill_batch
            else:
                _ = self.forward(tokens[restored], False)
                restored += 1
        self.sampler.draws = UInt64(sampler_draws)
        self.pending_token = -1
        self.prompt_tokens = 0
        self.generated_tokens = 0
        self.max_new_tokens = 0
        self.finish_reason = "restored"
        self.control.deadline_ms = 0

    def configure_sampling(mut self, sampling: NativeSamplingConfig) raises:
        if not self.healthy or self.generating:
            raise Error("Cannot configure a busy or failed CUDA session")
        self.sampler.configure(sampling)

    def configure_output(mut self, output_mode: String) raises:
        if not self.healthy or self.generating:
            raise Error("Cannot configure output on a busy or failed CUDA session")
        self.boolean_grammar.clear()
        if output_mode == "":
            return
        if output_mode != "json_boolean":
            raise Error("Unsupported structured output mode")
        var true_tokens = self.tokenizer.encode("true")
        var false_tokens = self.tokenizer.encode("false")
        var true_decoder = RuneStreamDecoder()
        var false_decoder = RuneStreamDecoder()
        var true_text = String("")
        var false_text = String("")
        for token in true_tokens:
            true_text += true_decoder.decode_token(self.tokenizer.vocabulary.vocab[token].replace("▁", " "))
        for token in false_tokens:
            false_text += false_decoder.decode_token(self.tokenizer.vocabulary.vocab[token].replace("▁", " "))
        true_text += true_decoder.flush()
        false_text += false_decoder.flush()
        if true_text != "true" or false_text != "false":
            raise Error("Tokenizer cannot render exact JSON boolean literals")
        if self.sampler.config.temperature != 0 or self.sampler.config.repetition_penalty != 1:
            raise Error("Boolean JSON requires unpenalized greedy sampling")
        self.boolean_grammar.configure(true_tokens, false_tokens)

    def configure_tool(mut self, name: String, description: String) raises:
        if not self.healthy or self.generating or self.position != 0:
            raise Error("Tool configuration requires an empty healthy Gemma session")
        self.tool_name = ""
        self.tool_description = ""
        if name == "" and description == "":
            return
        validate_gemma_zero_arg_tool(name, description)
        _ = self.tokenizer.control("<|tool>")
        _ = self.tokenizer.control("<tool|>")
        _ = self.tokenizer.control('<|"|>')
        _ = self.tokenizer.control("<|tool_call>")
        _ = self.tokenizer.control("<tool_call|>")
        self.tool_name = name
        self.tool_description = description

    def configure_control(mut self, timeout_ms: Int = 0, cancel_fd: Int = -1) raises:
        if not self.healthy or self.generating:
            raise Error("Cannot configure a busy or failed CUDA session")
        self.control = GenerationControl(timeout_ms, cancel_fd)

    def cancel(mut self, reason: String = "cancelled") raises -> String:
        if not self.healthy:
            raise Error("Cannot recover a failed CUDA session through cancellation")
        if reason != "cancelled" and reason != "timeout":
            raise Error("Unsupported native cancellation reason")
        if not self.generating:
            return ""
        # S-1: tokens verified and committed by a speculation round
        # but not yet emitted are rolled back before the EOS close,
        # so the close lands at the plain path's position. The queue's
        # last element is the uncommitted bonus prediction and is
        # simply dropped.
        if self.spec_qpos < len(self.spec_queue):
            var tail = len(self.spec_queue) - self.spec_qpos
            if tail > 1:
                self.position -= tail - 1
                for _ in range(tail - 1):
                    _ = self.committed_tokens.pop()
            self.spec_queue.clear()
            self.spec_qpos = 0
        # A pending prediction has not yet entered KV/history. Close the actual
        # assistant prefix with its native EOS so the next turn remains valid.
        _ = self.forward(self.tokenizer.vocabulary.eos_token_id, False)
        self.pending_token = -1
        self.finish_reason = reason
        self.generating = False
        self.control.deadline_ms = 0
        return self.decoder.flush()

    def next_chunk(mut self) raises -> String:
        """Advance native GPU decoding and return complete UTF-8 output bytes."""
        if not self.generating:
            raise Error("No active CUDA generation")
        var stop = self.control.stop_reason()
        if stop != "":
            return self.cancel(stop)
        var token = self.pending_token
        # Gemma 4 chat turns end with <turn|> (id 106 in the E2B GGUF),
        # not <eos>: the tokenizer's own append_message closes every
        # message with <turn|>. Without this check the token was decoded
        # as literal text and generation ran on into <turn|> repeats
        # until the token/timeout budget was exhausted. The Llama 3
        # session already stops on its end-of-turn token the same way.
        if token == self.tokenizer.vocabulary.eos_token_id or token == self.tokenizer.control("<eos>") or token == self.tokenizer.control("<turn|>"):
            _ = self.forward(token, False)
            self.finish_reason = "eos"
            self.generating = False
            return self.decoder.flush()
        var spelling = self.tokenizer.vocabulary.vocab[token].replace("▁", " ")
        var chunk = self.decoder.decode_token(spelling)
        self.generated_tokens += 1
        if self.boolean_grammar.active:
            var complete = self.boolean_grammar.advance(token)
            self.pending_token = self.forward(token, not complete)
            if complete:
                _ = self.forward(self.tokenizer.vocabulary.eos_token_id, False)
                self.finish_reason = "eos"
                self.generating = False
                chunk += self.decoder.flush()
            return chunk
        self.pending_token = self.spec_next_pending(token)
        if self.generated_tokens == self.max_new_tokens:
            _ = self.forward(self.tokenizer.vocabulary.eos_token_id, False)
            self.finish_reason = "length"
            self.generating = False
            chunk += self.decoder.flush()
        return chunk

    def status(self) -> NativeGenerationStatus:
        return NativeGenerationStatus(self.healthy, self.generating, self.prompt_tokens,
                                      self.generated_tokens, self.position, self.finish_reason)

# Gufo llama F2 -- weights binding banked back (2026-11-30)

Two-way flow (Aesir <-> Gufo): Gufo forward-work slice F2 landed on
fork branch `yrsa/llama-family-f2` @ 293fd691 (off F1 8787dfae).
Full record: Gufo repo `docs/internal/models/smollm2/F2_RECORD.md`.

## Summary

- `LlamaModelWeights::LoadFromGguf` binds the dense llama layout
  (token_embd, 9 tensors x 24 layers, output_norm, tied head =
  embedding matrix) with qwen-pattern validation: nullopt + named
  cause, never partial. QK-norm files refused by name.
- **Rule L-5 closed at the binding layer:** embedding dispatch on
  `token_embd.weight`'s own type (Q5_K in both SmolLM2 i1 files),
  named path per admitted type, fail-closed refusal naming any
  unbindable type (synthetic Q4_0 embedding refused). Aesir's
  phase-4 <unk> collapse has no analogue path in this binder.
- **Reconciliation 218/218 per file**, synthetic + real:
  IQ2_M = IQ2_S 117 + IQ3_S 51 + Q5_K 1 + F32 49;
  IQ1_S = IQ1_S 117 + IQ2_XXS 24 + Q2_K 27 + Q5_K 1 + F32 49.
- **Route honesty:** binding != decode admission. No llama GPU
  decode route exists yet (IQ routes live in qwen hip_common);
  the binding report names every bound type as F3 inheritance.
  Claim path: `gufo prompt` binds 218/218, stops at F3 boundary.
- Battery: cpu-test 240/242 (F1 profile + new test; only the two
  proven base failures http_server_test, qwen_chat_template_test).

## F3 inheritance (for Aesir's vault)

head_dim-64 attention (must not no-op), NeoX RoPE 130000/64,
smollm BPE + file template, IQ2_M teacher-forcing band / IQ1_S
coherence-only grading (D-01 stands), llama-owned decode routes
per bound type, Q5_K embedding end-to-end decode proof (L-5).
D-03 (Oprius-i1 IQ1_S anomaly) remains OPEN, unchanged by F2.

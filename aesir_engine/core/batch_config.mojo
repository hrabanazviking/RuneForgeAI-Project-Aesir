"""Session-level batched document serving configuration (B-1 slice).

Serve N independent documents concurrently through ONE engine
instance: per-sequence KV regions inside the session's single cache
buffer, one batched decode step per token round whose projections
(the four_matvec tile substrate, S-1's verify GEMM) dequantize each
weight once for all rows. Rows are independent sequences, never
positions of one sequence, so no reduction-order mixing crosses
rows: each row keeps the single-token forward's exact dot order
(the U5/B-1 bit-exactness discipline), and the greedy gate grades
per-row identity against the serial path.

Design notes (BATCHED_SERVING_SLICE.md):
- Per-sequence KV = region s of the one cache buffer at offset
  s * cache_elements (per-sequence ring buffers, NOT the paged
  pool: PagedKVCache in core/mimir_well.mojo is a host-side page
  allocator not connected to the GPU attention path; regions give
  every GPU kernel its existing (pointer, offset) contract with
  zero kernel changes, and the region stride is exactly the
  single-sequence cache layout).
- The S-1 shared-KV ring-aliasing law does not bite here: a batch
  step commits exactly ONE new position per sequence, owner writes
  land before shared-layer reads within the step, and no later
  position of that sequence exists yet -- the serial forward's own
  invariant. (The tile hazard needed >1 uncommitted position.)
- Batch mode requires repetition_penalty == 1: the sampler's
  history counts are session-shared, and at penalty 1 they are
  numerically inert; any other penalty would couple rows.
- Spec: on[,size=2|4] -- size is the number of concurrent
  sequences (default serve behaviour is size 1 = batch off).
  Tile width is always 4 (the smallest admitted four_matvec
  width); batch 2 pads rows 2..3 with a mirror of row 0 whose
  outputs are discarded -- projections are pure per-row functions,
  so padding rows cannot contaminate real rows.
"""


struct BatchConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool
    var size: Int

    def __init__(out self, enabled: Bool = False, size: Int = 1):
        self.enabled = enabled
        self.size = size

    def validate(self) raises:
        if self.size != 1 and self.size != 2 and self.size != 4:
            raise Error("batch size must be 1, 2 or 4")
        if self.enabled and self.size == 1:
            raise Error("batch on requires size 2 or 4")

    def description(self) -> String:
        return "batch=" + (String("on") if self.enabled else String("off")) + "; size=" + String(self.size) + "; kv=per-sequence regions; tile=4; penalty1-only"


def batch_config_from_spec(spec: String) raises -> BatchConfig:
    if spec == "":
        return BatchConfig()
    var cfg = BatchConfig()
    var parts = spec.split(",")
    for part in parts:
        if part == "on":
            cfg.enabled = True
            if cfg.size == 1:
                cfg.size = 4
        elif part == "off":
            cfg.enabled = False
            cfg.size = 1
        elif part == "size=2":
            cfg.size = 2
            cfg.enabled = True
        elif part == "size=4":
            cfg.size = 4
            cfg.enabled = True
        elif part == "size=1":
            cfg.size = 1
            cfg.enabled = False
        else:
            raise Error("unknown batch component: " + String(part))
    cfg.validate()
    return cfg

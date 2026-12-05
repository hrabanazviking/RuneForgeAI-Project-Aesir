"""Session-level VRAM-diet configuration (V-1 slice, Aesir Speed Commission).

When ON, lookup-only tensors -- tensors read exclusively by gather
(embedding lookup), never by matvec or attention -- stay in the host
mmap and never get a device copy. On the Gemma4 path the lookup-only
set is exactly per_layer_token_embd.weight (the PLE table): the
token embedding is NOT in the set, because it doubles as the tied
lm_head matvec weight and is streamed every token. The device
weights buffer is allocated compacted (file bytes minus the PLE
span) and every later tensor's device offset is shifted at session
construction; the per-token PLE gather is served from the host
mapping with the device kernel's own packed_value arithmetic, so
gathered values are bit-identical. Spec: on|off. DEFAULT ON since the V-1 gate certified it
(byte-identical greedy at 512/1024 and on a ~1.8k-token deep
prompt, pack identical to Checkpoint 3, decode within noise,
VRAM 3,502 -> 1,664 MiB); --vram-diet off is the escape hatch
and restores the all-resident placement exactly. See
bench/vram_diet/RESULTS.md.
"""


struct VramDietConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool

    def __init__(out self, enabled: Bool = True):
        self.enabled = enabled

    def validate(self) raises:
        pass

    def description(self) -> String:
        return "vram-diet=" + (String("on") if self.enabled else String("off")) + "; host-gather=per_layer_token_embd"


def vram_diet_config_from_spec(spec: String) raises -> VramDietConfig:
    if spec == "":
        return VramDietConfig()
    if spec == "off":
        return VramDietConfig(False)
    if spec == "on":
        return VramDietConfig(True)
    raise Error("vram-diet spec must be on or off: " + spec)

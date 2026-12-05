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
gathered values are bit-identical. Spec: on|off. Default OFF until the V-1 gate (ship commit flips it).
see bench/vram_diet/RESULTS.md.
"""


struct VramDietConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool

    def __init__(out self, enabled: Bool = False):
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

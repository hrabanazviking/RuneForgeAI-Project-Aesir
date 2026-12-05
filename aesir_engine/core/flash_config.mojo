"""Session-level flash-decoding configuration (F-1 slice).

Additional kernels + routing beside the S8 path; this config only
selects routing at session construction, in the DP4A/MMVQ/LUT flag
style. DEFAULT ON since the F-1 fidelity gate certified it (probe
65/65 x12, pack identical to Checkpoint 3, decode +27%); --flash off
is the escape hatch and restores the pre-F-1 routing exactly. Spec:
on|off — no per-class axes in v1 (the dispatch table inside the
session is measured data, see bench/flash_decoding/RESULTS.md).
"""


struct FlashConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool

    def __init__(out self, enabled: Bool = True):
        self.enabled = enabled

    def validate(self) raises:
        pass

    def description(self) -> String:
        return "flash=" + (String("on") if self.enabled else String("off")) + "; splits=table(16/32/64 by count); local=s8-seq"


def flash_config_from_spec(spec: String) raises -> FlashConfig:
    if spec == "":
        return FlashConfig()
    if spec == "off":
        return FlashConfig(False)
    if spec == "on":
        return FlashConfig(True)
    raise Error("flash spec must be on or off: " + spec)

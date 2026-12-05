"""Session-level draft-free speculation configuration (S-1 slice).

Prompt-lookup drafting on the host + one batched verify forward on
the device, in the DP4A/MMVQ/LUT/Flash flag style. The drafter is a
bigram (n=2) continuation table over the committed token history
(prompt + generated prefix); the verify tile widths are the tiled
prefill widths {4, 8, 16}, so the draft lengths are K in {3, 7, 15}
with NO padding (a padded position would write KV into a slot a
rolled-back window can still read -- see the slice record).
Acceptance is greedy-exact: a draft token is committed only when the
verify forward's argmax at the previous position equals it, so the
emitted stream is the non-speculative greedy stream by construction.
Engagement is conditional (checked per round in the session):
greedy sampling (temperature 0, repetition penalty 1), no boolean
grammar, no image span, and the dp4a/mmvq/lut approximation paths
off -- under any other configuration the session takes the plain
forward path verbatim. Spec: on|off[,k=3|7|15] -- k caps the draft
length (default 7). DEFAULT OFF until the S-1 losslessness gate
certifies it; the ship commit flips the default if the gate is
green, with --spec off retained as the escape hatch.
"""


struct SpecConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool
    var max_draft: Int

    def __init__(out self, enabled: Bool = False, max_draft: Int = 7):
        self.enabled = enabled
        self.max_draft = max_draft

    def validate(self) raises:
        if self.max_draft != 3 and self.max_draft != 7 and self.max_draft != 15:
            raise Error("spec max_draft must be 3, 7 or 15 (tile widths 4/8/16 minus the anchor token)")

    def description(self) -> String:
        return "spec=" + (String("on") if self.enabled else String("off")) + "; draft=prompt-lookup n=2; kmax=" + String(self.max_draft) + "; verify=tile{4,8,16}; greedy-only"


def spec_config_from_spec(spec: String) raises -> SpecConfig:
    if spec == "":
        return SpecConfig()
    var cfg = SpecConfig()
    var parts = spec.split(",")
    for part in parts:
        if part == "on":
            cfg.enabled = True
        elif part == "off":
            cfg.enabled = False
        elif part == "k=3":
            cfg.max_draft = 3
        elif part == "k=7":
            cfg.max_draft = 7
        elif part == "k=15":
            cfg.max_draft = 15
        else:
            raise Error("unknown spec component: " + String(part))
    cfg.validate()
    return cfg

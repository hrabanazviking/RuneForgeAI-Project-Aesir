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
length (default 3, the measured-best operating point: at k=7 the
launch-bound verify tile costs ~4.4 token-times per round and eats
the acceptance gain; at k=3 an acceptance-rich greedy extraction
gains ~1.20x decode while acceptance-poor turns mute themselves
to the plain path within 8 rounds). SHIP STATE: the S-1 gate
certified LOSSLESSNESS (bit-exact verify at all depths, byte-
identical greedy output spec-on vs spec-off, pack identical to
Checkpoint 3), but decode on the production-shaped measures was
flat, so the default remains OFF per the slice's ship terms;
--spec on is the opt-in for greedy extraction workloads.
"""


struct SpecConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool
    var max_draft: Int

    def __init__(out self, enabled: Bool = False, max_draft: Int = 3):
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

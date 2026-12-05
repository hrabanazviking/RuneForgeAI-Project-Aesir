"""Session-level autotuning-census configuration (C-1 slice).

The C-1 evolutionary census over the FP block_matvec schedule space
(bench/autotune_census/SPACE.md) found exactly one confirmed winner
family: block_matvec_kernel_sched with rows-per-warp 1 and block-loop
unroll 2 at block_dim 128, on four E2B decode shapes. Every winning
configuration is BITWISE IDENTICAL to the shipped kernel on its bench
shape (divergence-rejection, no tolerance) and was confirmed by a
paired-interleave re-measure in fresh processes before being written
to the winner cache. This config only selects, per exact shape, the
sched kernel instead of the shipped kernel; every other shape keeps
the shipped routing exactly. Spec: on|off. Default OFF until the
C-1 gate; see bench/autotune_census/RESULTS.md.
"""


struct CensusConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool

    def __init__(out self, enabled: Bool = False):
        self.enabled = enabled

    def validate(self) raises:
        pass

    def description(self) -> String:
        return "census=" + (String("on") if self.enabled else String("off")) + "; table=u2@(k14,1536x256),(k12,2048x1536),(k12,1536x6144),(k12,6144x1536) bd128"


def census_config_from_spec(spec: String) raises -> CensusConfig:
    if spec == "":
        return CensusConfig()
    if spec == "off":
        return CensusConfig(False)
    if spec == "on":
        return CensusConfig(True)
    raise Error("census spec must be on or off: " + spec)

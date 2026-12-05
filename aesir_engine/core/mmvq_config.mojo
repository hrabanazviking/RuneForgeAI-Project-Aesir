"""Session-level MMVQ (llama.cpp mul_mat_vec_q port) configuration.

M-1 slice of the Aesir Speed Commission: the MMVQ-shape matvec is an
ADDITIONAL kernel + routing beside the FP block_matvec (which is not
modified); this config only selects routing at session construction,
in the DP4A flag system's style. Default OFF until the fidelity gate
certifies it. Per-class values: -1 = inherit master, 0 = off, 1 = on.
Classes: 0 = ffn gate/up, 1 = ffn down, 2 = attn output, 3 = attn q,
4 = attn k, 5 = attn v. Layer exemption: layers in [exempt_lo,
exempt_hi] always take the FP path; exempt_lo < 0 means no exemption.
"""


struct MmvqConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool
    var ffn: Int
    var down: Int
    var attn_out: Int
    var attn_q: Int
    var attn_k: Int
    var attn_v: Int
    var exempt_lo: Int
    var exempt_hi: Int

    def __init__(out self, enabled: Bool = False, ffn: Int = -1,
                 down: Int = -1, attn_out: Int = -1, attn_q: Int = -1,
                 attn_k: Int = -1, attn_v: Int = -1,
                 exempt_lo: Int = -1, exempt_hi: Int = -1):
        self.enabled = enabled
        self.ffn = ffn
        self.down = down
        self.attn_out = attn_out
        self.attn_q = attn_q
        self.attn_k = attn_k
        self.attn_v = attn_v
        self.exempt_lo = exempt_lo
        self.exempt_hi = exempt_hi

    def validate(self) raises:
        for v in [self.ffn, self.down, self.attn_out, self.attn_q, self.attn_k, self.attn_v]:
            if v < -1 or v > 1:
                raise Error("mmvq per-class override must be -1, 0 or 1")
        if (self.exempt_lo < 0) != (self.exempt_hi < 0):
            raise Error("mmvq layer exemption needs both bounds or neither")
        if self.exempt_lo >= 0 and self.exempt_hi < self.exempt_lo:
            raise Error("mmvq layer exemption range is inverted")

    def class_enabled(self, cls: Int) raises -> Bool:
        # cls: 0=ffn gate/up, 1=ffn down, 2=attn output, 3=attn q,
        # 4=attn k, 5=attn v. Out-of-range raises, never aliases.
        if cls < 0 or cls > 5:
            raise Error("mmvq class outside admitted range 0..5")
        var override = self.ffn if cls == 0 else (self.down if cls == 1 else (self.attn_out if cls == 2 else (self.attn_q if cls == 3 else (self.attn_k if cls == 4 else self.attn_v))))
        if override == 0:
            return False
        if override == 1:
            return True
        return self.enabled

    def layer_exempt(self, layer: Int) -> Bool:
        return self.exempt_lo >= 0 and layer >= self.exempt_lo and layer <= self.exempt_hi

    def description(self) -> String:
        def tri(v: Int) -> String:
            return String("off") if v == 0 else (String("on") if v == 1 else String("inherit"))
        var layers = String("none") if self.exempt_lo < 0 else String(self.exempt_lo) + "-" + String(self.exempt_hi)
        return "mmvq=" + (String("on") if self.enabled else String("off")) + "; ffn=" + tri(self.ffn) + "; down=" + tri(self.down) + "; attn_out=" + tri(self.attn_out) + "; attn_q=" + tri(self.attn_q) + "; attn_k=" + tri(self.attn_k) + "; attn_v=" + tri(self.attn_v) + "; exempt_layers=" + layers


def mmvq_config_from_spec(spec: String) raises -> MmvqConfig:
    """Parse: on|off[,ffn=on|off][,down=on|off][,attn_out=on|off][,attn_q=on|off][,attn_k=on|off][,attn_v=on|off][,exempt=LO-HI]."""
    var cfg = MmvqConfig()
    if spec == "" or spec == "off":
        return cfg
    var parts = spec.split(",")
    var head = String(parts[0].strip())
    if head == "on":
        cfg.enabled = True
    elif head != "off":
        raise Error("mmvq spec must start with on or off: " + spec)
    for i in range(1, len(parts)):
        var kv = String(parts[i].strip()).split("=")
        if len(kv) != 2:
            raise Error("mmvq spec item must be key=value: " + String(parts[i]))
        var key = String(kv[0].strip())
        var val = String(kv[1].strip())
        if key == "exempt":
            var bounds = val.split("-")
            if len(bounds) != 2:
                raise Error("mmvq exempt must be LO-HI")
            cfg.exempt_lo = Int(atol(String(bounds[0])))
            cfg.exempt_hi = Int(atol(String(bounds[1])))
        else:
            var tri = 1 if val == "on" else (0 if val == "off" else -2)
            if tri == -2:
                raise Error("mmvq class value must be on or off: " + val)
            if key == "ffn":
                cfg.ffn = tri
            elif key == "down":
                cfg.down = tri
            elif key == "attn_out":
                cfg.attn_out = tri
            elif key == "attn_q":
                cfg.attn_q = tri
            elif key == "attn_k":
                cfg.attn_k = tri
            elif key == "attn_v":
                cfg.attn_v = tri
            else:
                raise Error("unknown mmvq spec key: " + key)
    cfg.validate()
    return cfg

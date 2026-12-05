"""Session-level dp4a (Q8-activation int8 dot) configuration.

DP4A fidelity-gate design (2026-12-04), section 6.3: a session-level
configuration, default OFF, with per-class overrides and a layer-range
exemption. Both the FP block kernel and the dp4a kernel are always
compiled in; this config only selects routing at session construction.
Per-class values: -1 = inherit master, 0 = off, 1 = on.
Layer exemption: layers in [exempt_lo, exempt_hi] always take the FP
path; exempt_lo < 0 means no exemption.
"""


struct Dp4aConfig(Copyable, ImplicitlyCopyable):
    var enabled: Bool
    var ffn: Int
    var down: Int
    var attn_out: Int
    var rotate: Bool
    var exempt_lo: Int
    var exempt_hi: Int

    def __init__(out self, enabled: Bool = False, ffn: Int = -1,
                 down: Int = -1, attn_out: Int = -1,
                 exempt_lo: Int = -1, exempt_hi: Int = -1,
                 rotate: Bool = False):
        self.enabled = enabled
        self.ffn = ffn
        self.down = down
        self.attn_out = attn_out
        self.exempt_lo = exempt_lo
        self.exempt_hi = exempt_hi
        self.rotate = rotate

    def validate(self) raises:
        for v in [self.ffn, self.down, self.attn_out]:
            if v < -1 or v > 1:
                raise Error("dp4a per-class override must be -1, 0 or 1")
        if (self.exempt_lo < 0) != (self.exempt_hi < 0):
            raise Error("dp4a layer exemption needs both bounds or neither")
        if self.exempt_lo >= 0 and self.exempt_hi < self.exempt_lo:
            raise Error("dp4a layer exemption range is inverted")

    def class_enabled(self, cls: Int) raises -> Bool:
        # cls: 0 = ffn gate/up, 1 = ffn down, 2 = attn output. Explicit range
        # check (hardening minor): cls outside 0..2 raises, never aliases.
        if cls < 0 or cls > 2:
            raise Error("dp4a class outside admitted range 0..2")
        var override = self.ffn if cls == 0 else (self.down if cls == 1 else self.attn_out)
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
        return "dp4a=" + (String("on") if self.enabled else String("off")) + "; ffn=" + tri(self.ffn) + "; down=" + tri(self.down) + "; attn_out=" + tri(self.attn_out) + "; exempt_layers=" + layers + "; rot=" + (String("on") if self.rotate else String("off"))


def dp4a_config_from_spec(spec: String) raises -> Dp4aConfig:
    """Parse: on|off[,ffn=on|off][,down=on|off][,attn_out=on|off][,exempt=LO-HI]."""
    var cfg = Dp4aConfig()
    if spec == "" or spec == "off":
        return cfg
    var parts = spec.split(",")
    var head = String(parts[0].strip())
    if head == "on":
        cfg.enabled = True
    elif head != "off":
        raise Error("dp4a spec must start with on or off: " + spec)
    for i in range(1, len(parts)):
        var kv = String(parts[i].strip()).split("=")
        if len(kv) != 2:
            raise Error("dp4a spec item must be key=value: " + String(parts[i]))
        var key = String(kv[0].strip())
        var val = String(kv[1].strip())
        if key == "rot":
            if val == "on":
                cfg.rotate = True
            elif val == "off":
                cfg.rotate = False
            else:
                raise Error("dp4a rot value must be on or off: " + val)
        elif key == "exempt":
            var bounds = val.split("-")
            if len(bounds) != 2:
                raise Error("dp4a exempt must be LO-HI")
            cfg.exempt_lo = Int(atol(String(bounds[0])))
            cfg.exempt_hi = Int(atol(String(bounds[1])))
        else:
            var tri = 1 if val == "on" else (0 if val == "off" else -2)
            if tri == -2:
                raise Error("dp4a class value must be on or off: " + val)
            if key == "ffn":
                cfg.ffn = tri
            elif key == "down":
                cfg.down = tri
            elif key == "attn_out":
                cfg.attn_out = tri
            else:
                raise Error("unknown dp4a spec key: " + key)
    cfg.validate()
    return cfg

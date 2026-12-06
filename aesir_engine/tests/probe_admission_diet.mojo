"""Plan-level probe for the admission diet accounting (2026-12-06).

Usage: probe_admission_diet <model.gguf> <context>

Prints the model's file size, the VRAM-diet host-resident byte count
with the diet on and off, and the NativeModelPlan device charge at
the requested context under both settings -- the exact arithmetic
the serve/chat admission gate applies, without touching a GPU. Not
registered in run_all: it needs a caller-owned real GGUF.
"""
from std.sys import argv
from loader.packed_gguf import PackedGGUF
from core.gemma4_profile import gemma4_diet_host_resident_bytes
from core.runtime_plan import NativeModelPlan
from core.vram_diet_config import VramDietConfig


def main() raises:
    var args = argv()
    if len(args) != 3:
        raise Error("usage: probe_admission_diet <model.gguf> <context>")
    var path = String(args[1])
    var context = Int(atol(args[2]))
    var model = PackedGGUF(path)
    print("file_size=" + String(Int(model.source.file_size)))
    print("host_resident_diet_on="
          + String(gemma4_diet_host_resident_bytes(model, VramDietConfig(True))))
    print("host_resident_diet_off="
          + String(gemma4_diet_host_resident_bytes(model, VramDietConfig(False))))
    var plan_on = NativeModelPlan(path, "auto", context, VramDietConfig(True))
    print("plan_diet_on: weights=" + String(plan_on.memory.weights_bytes)
          + " kv=" + String(plan_on.memory.kv_bytes)
          + " device=" + String(plan_on.memory.device_bytes))
    var plan_off = NativeModelPlan(path, "auto", context, VramDietConfig(False))
    print("plan_diet_off: weights=" + String(plan_off.memory.weights_bytes)
          + " kv=" + String(plan_off.memory.kv_bytes)
          + " device=" + String(plan_off.memory.device_bytes))

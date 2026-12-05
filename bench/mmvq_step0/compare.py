
import sys, json, numpy as np
meta=json.load(open("/tmp/m0/meta.json"))
for tag,m in meta.items():
    w=np.load(f"/tmp/m0/{tag}_deq.npy")  # gguf-py dequantize returns (rows, cols)? check orientation by shape
    act=np.fromfile("/tmp/m0/act.bin",dtype=np.float32) if False else None
    # activation regenerated identically (LCG) per cols
    cols=m["cols"]; st=np.uint32(88172645); x=np.empty(cols,dtype=np.float64)
    s=int(88172645)
    for i in range(cols):
        s=(s*1103515245+12345)&0xFFFFFFFF; x[i]=((s>>16)&0x7fff)/16384.0-1.0
    W=w.astype(np.float64)
    if W.shape==(m["rows"],cols): ref=W@x
    elif W.shape==(cols,m["rows"]): ref=W.T@x
    else: print(tag,"SHAPE MISMATCH",W.shape,m); continue
    for impl in ["mmvq","aesir"]:
        try: y=np.fromfile(f"/tmp/m0/out_{impl}_{tag}.bin",dtype=np.float32).astype(np.float64)
        except Exception as e: print(tag,impl,"missing",e); continue
        err=np.abs(y-ref); print(f"{tag} {impl}: max_abs_err={err.max():.6g} mean_abs_err={err.mean():.6g}")

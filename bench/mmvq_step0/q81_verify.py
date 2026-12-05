
import struct, numpy as np
data=open("/tmp/m0/q81_stream.bin","rb").read(); x=np.fromfile("/tmp/m0/q81_input.bin",dtype=np.float32)
print("stream bytes:",len(data),"-> bytes/block:",len(data)//2)
for b in range(2):
    blk=data[b*36:(b+1)*36]; d,s=struct.unpack("<ee",blk[:4]); qs=np.array(struct.unpack("<32b",blk[4:36]),dtype=np.float64)
    xb=x[b*32:(b+1)*32]; dd=np.abs(xb).max()/127.0; ref=np.round(xb/dd)
    print(f"block{b}: d={d:.6f} (ref {dd:.6f}) s={s:.6f} d*sum(qs)={d*qs.sum():.6f} qs==round(x/d): {np.array_equal(qs,ref)}")

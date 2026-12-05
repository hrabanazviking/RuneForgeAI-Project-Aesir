
import sys, json
sys.path.insert(0, "/home/volmarr/koboldcpp-study/gguf-py")
import gguf, numpy as np
from gguf.quants import dequantize
BLOB="/tmp/f2/store/blobs/sha256-b458a896b652de933a587a660c21a4b2516f936934db328ae44bbad7a4518ac5"
r=gguf.GGUFReader(BLOB)
want={"attn_q_local":"blk.0.attn_q.weight","attn_k":"blk.0.attn_k.weight","attn_output_global":"blk.6.attn_output.weight","ffn_gate":"blk.0.ffn_gate.weight","ffn_down":"blk.4.ffn_down.weight","ffn_down_big":"blk.16.ffn_down.weight"}
meta={}; raw=open(BLOB,"rb")
for tag,name in want.items():
    t=[x for x in r.tensors if x.name==name][0]
    cols,rows=int(t.shape[0]),int(t.shape[1]); nbytes=int(t.data.size)
    raw.seek(int(t.data_offset)); open(f"/tmp/m0/{tag}.bin","wb").write(raw.read(nbytes))
    w=dequantize(np.array(t.data), t.tensor_type).astype(np.float32)
    meta[tag]={"tensor":name,"cols":cols,"rows":rows,"bytes":nbytes,"deq_shape":list(w.shape)}
    np.save(f"/tmp/m0/{tag}_deq.npy", w)
print(json.dumps(meta,indent=1)); json.dump(meta, open("/tmp/m0/meta.json","w"))

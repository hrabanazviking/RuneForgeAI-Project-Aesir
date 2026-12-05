
import sys, subprocess, struct
sys.path.insert(0, "/home/volmarr/koboldcpp-study/gguf-py")
import gguf, numpy as np
rng=np.random.default_rng(7)
x=rng.standard_normal((4,64),dtype=np.float32)  # tensor 64 cols x 4 rows -> 8 blocks of 32
w=gguf.GGUFWriter("/tmp/m0/q81_in.gguf","generic")
w.add_tensor("test.q81", x, raw_dtype=gguf.GGMLQuantizationType.F32)
w.write_header_to_file(); w.write_kv_data_to_file(); w.write_tensors_to_file(); w.close()
subprocess.run(["/usr/local/lib/ollama/llama-quantize","/tmp/m0/q81_in.gguf","/tmp/m0/q81_out.gguf","Q8_1"],check=True,capture_output=True,text=True)
r=gguf.GGUFReader("/tmp/m0/q81_out.gguf")
t=r.tensors[0]; data=bytes(t.data.tobytes()) if hasattr(t.data,"tobytes") else bytes(t.data)
print("tensor",t.name,"type",t.tensor_type.name,"shape",list(t.shape),"n_elements",int(t.n_elements),"data_bytes",len(data))
print("bytes per block =", len(data)/(int(t.n_elements)//32))
b=data[:36]
d,s=struct.unpack("<ee", b[:4]); qs=struct.unpack("<32b", b[4:36])
print("block0: d(f16)=",d," s(f16)=",s," qs[:8]=",qs[:8])
print("check s == d*sum(qs):", s, d*sum(qs))
x0=x.flatten()[:32]; amax=np.abs(x0).max(); dd=amax/127.0
qs_ref=np.round(x0/dd).astype(np.int64)
print("ref d=",dd," ref qs[:8]=",qs_ref[:8].tolist()," qs match:", list(qs)==qs_ref.tolist())

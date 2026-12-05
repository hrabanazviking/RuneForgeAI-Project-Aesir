#!/usr/bin/env python3
"""C-1 evolutionary census driver (matvec). Discipline per SPACE.md:
seed = shipped default + one-axis neighbours; rounds mutate the per-shape
best by one axis step; a config is a candidate winner only if its output
is BITWISE identical to the shipped default's output on that shape.
Full evaluated table -> matvec_evals.csv. Winners are NOT written here;
confirmation (fresh process re-measure) writes winners.json."""
import subprocess, os, sys, json, csv, hashlib
BENCH="/tmp/census/bench_census"
OUT="/tmp/census/out"; os.makedirs(OUT, exist_ok=True)
EV="/home/volmarr/aesir-speed-benchmark/results/autotune-census"
SHAPES={
 "attn_q":     ("/tmp/m0/attn_q_local.bin",1536,2048,12),
 "attn_k":     ("/tmp/m0/attn_k.bin",1536,256,12),
 "attn_v":     ("/tmp/m0/attn_v.bin",1536,256,14),
 "attn_output":("/tmp/m0/attn_output_global.bin",2048,1536,12),
 "ffn_gate":   ("/tmp/m0/ffn_gate.bin",1536,6144,12),
 "ffn_down":   ("/tmp/m0/ffn_down.bin",6144,1536,12),
 "ffn_down_big":("/tmp/m0/ffn_down_big.bin",12288,1536,12),
}
BDS=[32,64,128,256,512]; RPWS=[1,2,4]
DEFAULT=(1,1,128)
def neighbours(c):
    r,u,b=c; out=set()
    i=BDS.index(b)
    if i>0: out.add((r,u,BDS[i-1]))
    if i<len(BDS)-1: out.add((r,u,BDS[i+1]))
    j=RPWS.index(r)
    if j>0: out.add((RPWS[j-1],u,b))
    if j<len(RPWS)-1: out.add((RPWS[j+1],u,b))
    out.add((r,3-u,b))
    return out
def evaluate(shape,cfg):
    r,u,b=cfg; path,cols,rows,kind=SHAPES[shape]
    kernel="ship" if (r==1 and u==1) else "sched"
    op=f"{OUT}/{shape}_{r}_{u}_{b}.bin"
    res=subprocess.run([BENCH,path,str(cols),str(rows),str(kind),kernel,str(r),str(u),str(b),"12",op],capture_output=True,text=True,timeout=600)
    med=None
    for line in res.stdout.splitlines():
        if line.startswith("CENSUS"):
            for tok in line.split():
                if tok.startswith("us_median="): med=float(tok.split("=")[1])
    if med is None: raise RuntimeError(f"bench failed {shape} {cfg}: {res.stdout} {res.stderr}")
    return med,op
def main():
    evals={}  # (shape,cfg) -> dict
    rows_csv=[]
    refs={}
    def do(shape,cfg,phase):
        med,op=evaluate(shape,cfg)
        ref=refs[shape]
        same=open(op,'rb').read()==open(ref,'rb').read()
        rec=dict(shape=shape,rpw=cfg[0],unroll=cfg[1],bd=cfg[2],us_median=med,bitwise_identical=same,phase=phase)
        evals[(shape,cfg)]=rec; rows_csv.append(rec)
        print(f"{shape} rpw={cfg[0]} u={cfg[1]} bd={cfg[2]}: {med:.2f} us bitwise={same} [{phase}]",flush=True)
        return rec
    for shape in SHAPES:
        med,op=evaluate(shape,DEFAULT); refs[shape]=op
        rec=dict(shape=shape,rpw=1,unroll=1,bd=128,us_median=med,bitwise_identical=True,phase="reference")
        evals[(shape,DEFAULT)]=rec; rows_csv.append(rec)
        print(f"{shape} DEFAULT: {med:.2f} us [reference]",flush=True)
    best={s:DEFAULT for s in SHAPES}
    best_us={s:evals[(s,DEFAULT)]["us_median"] for s in SHAPES}
    seed=sorted(neighbours(DEFAULT))
    for shape in SHAPES:
        for cfg in seed:
            if len([1 for (s,_) in evals if s==shape])>=40: break
            rec=do(shape,cfg,"seed")
            if rec["bitwise_identical"] and rec["us_median"]<best_us[shape]:
                best[shape]=cfg; best_us[shape]=rec["us_median"]
    for rnd in range(1,4):
        improved=False
        for shape in SHAPES:
            for cfg in sorted(neighbours(best[shape])):
                if (shape,cfg) in evals: continue
                if len([1 for (s,_) in evals if s==shape])>=40: break
                rec=do(shape,cfg,f"round{rnd}")
                if rec["bitwise_identical"] and rec["us_median"]<best_us[shape]:
                    best[shape]=cfg; best_us[shape]=rec["us_median"]; improved=True
        print(f"round {rnd} done; improved_any={improved}",flush=True)
        if not improved: break
    with open(f"{EV}/matvec_evals.csv","w",newline="") as f:
        w=csv.DictWriter(f,fieldnames=["shape","rpw","unroll","bd","us_median","bitwise_identical","phase"]); w.writeheader(); w.writerows(rows_csv)
    summary={s:dict(best=list(best[s]),best_us=best_us[s],default_us=evals[(s,DEFAULT)]["us_median"]) for s in SHAPES}
    json.dump(summary,open(f"{EV}/matvec_summary.json","w"),indent=1)
    print(json.dumps(summary,indent=1),flush=True)
    print("CENSUS_DONE",flush=True)
if __name__=="__main__": main()

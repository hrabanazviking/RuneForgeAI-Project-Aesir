#!/usr/bin/env python3
"""C-1 flash split census: splits {8,16,24,32,48,64,96,128} at width 512 x
count {128,256,512,1024,4096} and width 256 x count {512,4096}.
Per candidate: median us (bench prints 4 rounds; first is the dump round,
median of rounds 2-4 used... bench prints each round; we take median of all),
bitwise vs the SHIPPED split's output, and max-abs-err vs the SERIAL
reference output (F-1 tolerance-class evidence, recorded not shipped)."""
import subprocess, os, json, csv, struct
BENCH="/tmp/census/bench_flash"; OUT="/tmp/census/fout"; os.makedirs(OUT,exist_ok=True)
EV="/home/volmarr/aesir-speed-benchmark/results/autotune-census"
SHIPPED={(512,128):16,(512,256):32,(512,512):64,(512,1024):64,(512,4096):64,(256,512):32,(256,4096):32}
SPLITS=[8,16,24,32,48,64,96,128]
def run(mode,width,count,splits,opath):
    cap=max(count,512)
    res=subprocess.run([BENCH,mode,str(width),str(count),str(cap),str(splits),"12",opath],capture_output=True,text=True,timeout=900)
    times=[]
    for line in res.stdout.splitlines():
        if "us_per_call=" in line: times.append(float(line.split("us_per_call=")[1]))
    if not times: raise RuntimeError(f"flash bench failed {mode} {width} {count} {splits}: {res.stdout[-500:]} {res.stderr[-500:]}")
    times.sort(); return times[len(times)//2]
def load(p):
    b=open(p,'rb').read(); return struct.unpack(f"<{len(b)//4}f",b)
rows=[]
for (width,count),ship in SHIPPED.items():
    sp=f"{OUT}/serial_{width}_{count}.bin"; run("serial",width,count,32,sp); serial=load(sp)
    shp=f"{OUT}/flash_{width}_{count}_{ship}.bin"; t_ship=run("flash",width,count,ship,shp); ref=load(shp)
    for s in SPLITS:
        op=f"{OUT}/flash_{width}_{count}_{s}.bin"
        t=run("flash",width,count,s,op); o=load(op)
        same=all(struct.pack('<f',x)==struct.pack('<f',y) for x,y in zip(o,ref))
        err=max(abs(x-y) for x,y in zip(o,serial)) if len(o)==len(serial) else -1
        rec=dict(width=width,count=count,splits=s,us_median=t,shipped_splits=ship,shipped_us=t_ship,bitwise_vs_shipped=same,max_abs_err_vs_serial=err)
        rows.append(rec); print(rec,flush=True)
with open(f"{EV}/flash_evals.csv","w",newline="") as f:
    w=csv.DictWriter(f,fieldnames=list(rows[0].keys())); w.writeheader(); w.writerows(rows)
print("FLASH_CENSUS_DONE",flush=True)

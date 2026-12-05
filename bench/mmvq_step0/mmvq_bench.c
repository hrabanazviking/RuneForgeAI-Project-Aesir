
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
#include "ggml.h"
#include "ggml-cuda.h"
#include "ggml-backend.h"
static double now_s(){ struct timespec ts; clock_gettime(CLOCK_MONOTONIC,&ts); return ts.tv_sec+ts.tv_nsec*1e-9; }
int main(int argc, char** argv){
  // args: weights.bin cols rows iters out.bin
  const char* wpath=argv[1]; int64_t cols=atoll(argv[2]); int64_t rows=atoll(argv[3]); int iters=atoi(argv[4]); const char* opath=argv[5];
  FILE* f=fopen(wpath,"rb"); fseek(f,0,SEEK_END); long wbytes=ftell(f); fseek(f,0,SEEK_SET);
  uint8_t* wbuf=malloc(wbytes); if(fread(wbuf,1,wbytes,f)!=(size_t)wbytes) return 9; fclose(f);
  float* x=malloc(cols*4); uint32_t st=88172645u;
  for(int64_t i=0;i<cols;i++){ st=st*1103515245u+12345u; x[i]=(((st>>16)&0x7fff)/16384.0f)-1.0f; }
  FILE* xf=fopen("/tmp/m0/act.bin","wb"); fwrite(x,4,cols,xf); fclose(xf);
  struct ggml_init_params ip={16*1024*1024,NULL,true};
  struct ggml_context* ctx=ggml_init(ip);
  struct ggml_tensor* W=ggml_new_tensor_2d(ctx,GGML_TYPE_Q4_K,cols,rows);
  struct ggml_tensor* X=ggml_new_tensor_2d(ctx,GGML_TYPE_F32,cols,1);
  struct ggml_tensor* Y=ggml_mul_mat(ctx,W,X);
  ggml_backend_t be=ggml_backend_cuda_init(0);
  if(!be){ fprintf(stderr,"no cuda backend\n"); return 2; }
  ggml_backend_buffer_t buf=ggml_backend_alloc_ctx_tensors(ctx,be);
  ggml_backend_tensor_set(W,wbuf,0,wbytes);
  ggml_backend_tensor_set(X,x,0,cols*4);
  struct ggml_cgraph* g=ggml_new_graph(ctx); ggml_build_forward_expand(g,Y);
  ggml_backend_graph_compute(be,g); ggml_backend_synchronize(be);
  float* y=malloc(rows*4); ggml_backend_tensor_get(Y,y,0,rows*4);
  FILE* of=fopen(opath,"wb"); fwrite(y,4,rows,of); fclose(of);
  double best=1e30;
  for(int r=0;r<5;r++){ double t0=now_s(); for(int i=0;i<iters;i++) ggml_backend_graph_compute(be,g); ggml_backend_synchronize(be); double dt=(now_s()-t0)/iters; if(dt<best) best=dt; }
  printf("MMVQ cols=%lld rows=%lld bytes=%ld us_per_matvec=%.3f GBps=%.2f\n",(long long)cols,(long long)rows,wbytes,best*1e6,wbytes/best/1e9);
  return 0; }

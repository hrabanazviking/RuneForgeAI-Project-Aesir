#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <dlfcn.h>
typedef int CUresult;
typedef void* CUfunction; typedef void* CUstream; typedef void* CUgraphExec; typedef void CUlaunchConfig;
static long n_kernel=0, n_graph=0;
CUresult cuLaunchKernel(CUfunction f,unsigned a,unsigned b,unsigned c,unsigned d,unsigned e,unsigned g,CUstream s,void** k,void** x){
  typedef CUresult (*t)(CUfunction,unsigned,unsigned,unsigned,unsigned,unsigned,unsigned,CUstream,void**,void**);
  static t real=0; if(!real) real=(t)dlsym(RTLD_NEXT,"cuLaunchKernel");
  __sync_fetch_and_add(&n_kernel,1); return real(f,a,b,c,d,e,g,s,k,x); }
CUresult cuLaunchKernelEx(const CUlaunchConfig* cfg, CUfunction f, void** k){
  typedef CUresult (*t)(const CUlaunchConfig*,CUfunction,void**);
  static t real=0; if(!real) real=(t)dlsym(RTLD_NEXT,"cuLaunchKernelEx");
  __sync_fetch_and_add(&n_kernel,1); return real(cfg,f,k); }
CUresult cuGraphLaunch(CUgraphExec ge, CUstream s){
  typedef CUresult (*t)(CUgraphExec,CUstream);
  static t real=0; if(!real) real=(t)dlsym(RTLD_NEXT,"cuGraphLaunch");
  __sync_fetch_and_add(&n_graph,1); return real(ge,s); }
__attribute__((destructor)) static void report(){
  const char* p=getenv("SHIM_OUT"); if(!p) p="/tmp/m0/shim_count.txt";
  FILE* f=fopen(p,"w"); if(f){ fprintf(f,"cuLaunchKernel(+Ex)=%ld cuGraphLaunch=%ld\n", n_kernel, n_graph); fclose(f);} }

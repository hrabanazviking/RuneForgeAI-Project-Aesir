
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
// Real ggml Q8_1 byte stream from the house build's own exported quantizer.
typedef struct { uint16_t d; uint16_t s; int8_t qs[32]; } blk36;
extern void quantize_row_q8_1_ref(const float*, void*, int64_t);
int main(){
  float x[64]; uint32_t st=88172645u;
  for(int i=0;i<64;i++){ st=st*1103515245u+12345u; x[i]=(((st>>16)&0x7fff)/16384.0f)-1.0f; }
  blk36 out[2]; quantize_row_q8_1_ref(x, out, 64);
  FILE* f=fopen("/tmp/m0/q81_stream.bin","wb"); fwrite(out,1,sizeof(out),f); fclose(f);
  FILE* g=fopen("/tmp/m0/q81_input.bin","wb"); fwrite(x,4,64,g); fclose(g);
  printf("wrote %zu bytes for 64 elems = %zu bytes/block\n", sizeof(out), sizeof(out)/2);
  return 0; }

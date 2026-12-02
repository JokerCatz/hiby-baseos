/* Throughput of dependent float/int operations and a 64-tap FIR, float against Q15/Q31. */
#include <stdio.h>
#include <stdint.h>
#include <time.h>
static double now(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec*1e-9;}
#define N 20000000
#define CHAIN(name,T,seed,expr) do{ volatile T sa=seed,sb=(T)seed,sink; T a=sa,b=sb,x=sa; \
  double t0=now(); for(int i=0;i<N;i++){x=expr;} double dt=now()-t0; sink=x; (void)sink; (void)a;(void)b; \
  printf("%-12s %7.2f ns/op\n",name,dt*1e9/N);}while(0)
#define TAPS 64
#define SAMPLES 200000
int main(void){
  CHAIN("int32 add",int32_t,3,(x+b)^a);
  CHAIN("int32 mul",int32_t,3,x*b+a);
  CHAIN("int64 mac",int64_t,3,x+(int64_t)(int32_t)x*(int32_t)b);
  CHAIN("float add",float,1.0001f,x+b);
  CHAIN("float mul",float,1.0000001f,x*b);
  CHAIN("float mac",float,0.5f,x*a+b);
  CHAIN("double mac",double,0.5,x*a+b);
  CHAIN("float div",float,1.0000001f,a/x);
  static float cf[TAPS],xf[SAMPLES+TAPS]; static int16_t ci[TAPS],xi[SAMPLES+TAPS];
  volatile int seed=7; unsigned r=seed;
  for(int i=0;i<TAPS;i++){r=r*1103515245u+12345u;ci[i]=(int16_t)(r>>20);cf[i]=ci[i]/32768.f;}
  for(int i=0;i<SAMPLES+TAPS;i++){r=r*1103515245u+12345u;xi[i]=(int16_t)(r>>16);xf[i]=xi[i]/32768.f;}
  volatile float fs=0; volatile int64_t is=0;
  double t0=now(); for(int n=0;n<SAMPLES;n++){float acc=0;for(int k=0;k<TAPS;k++)acc+=cf[k]*xf[n+k];fs+=acc;}
  double tf=now()-t0; t0=now();
  for(int n=0;n<SAMPLES;n++){int64_t acc=0;for(int k=0;k<TAPS;k++)acc+=(int32_t)ci[k]*xi[n+k];is+=acc;}
  double ti=now()-t0;
  printf("FIR64 float  %7.2f ns/tap\nFIR64 int    %7.2f ns/tap\n",tf*1e9/SAMPLES/TAPS,ti*1e9/SAMPLES/TAPS);
  return 0;}

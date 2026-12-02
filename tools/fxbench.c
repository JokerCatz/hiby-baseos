/* Kernels of candidate audio effects, per stereo frame. Kernels, not ports: no parameter smoothing. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <time.h>
static double now(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec*1e-9;}
#define FR 4096
#define REP 200
static int16_t in[FR*2], out[FR*2];
static float buf[FR*2];
static volatile float vb0=0.2f, vb1=0.4f, vb2=0.2f, va1=-0.3695f, va2=0.1958f;
static void report(const char*n,double dt,int frames){double ns=dt*1e9/frames;printf("%-34s %8.1f ns/frame  %5.2f %% at 44.1k  %5.1f %% at 192k\n",n,ns,ns*44100/1e7,ns*192000/1e7);}
static void convert_in(void){for(int i=0;i<FR*2;i++)buf[i]=in[i]*(1.f/32768);}
#define BIQUAD(T,name,STAGES) static void name(void){ static T z[STAGES][2][2]; T b0=vb0,b1=vb1,b2=vb2,a1=va1,a2=va2; \
 for(int i=0;i<FR;i++)for(int c=0;c<2;c++){T x=buf[2*i+c];for(int s=0;s<STAGES;s++){T y=b0*x+z[s][c][0];z[s][c][0]=b1*x-a1*y+z[s][c][1];z[s][c][1]=b2*x-a2*y;x=y;}buf[2*i+c]=(float)x;}}
BIQUAD(float,bqf,10)
BIQUAD(double,bqd,10)
static void tube(void){ static float last[2],lf[2],dcx[2],dcy[2]; volatile float vg=2.0f,vbi=0.25f; float g=vg,b=vbi,tb=tanhf(b),back=1.f/(g*(1-tb*tb));
 for(int i=0;i<FR;i++)for(int c=0;c<2;c++){float u=buf[2*i+c]*g,a=fabsf(u+b),fu=a+log1pf(expf(-2*a))-0.69314718f-u*tb,d=u-last[c];
  float bent=fabsf(d)<1e-4f?tanhf((u+last[c])*0.5f+b)-tb:(fu-lf[c])/d;last[c]=u;lf[c]=fu;float y=bent-dcx[c]+0.9986f*dcy[c];dcx[c]=bent;dcy[c]=y;buf[2*i+c]=y*back;}}
static void velvet(void){ static float line[2048];static int w;static int at[25];static float gn[25];static int init;
 if(!init){init=1;for(int k=0;k<25;k++){at[k]=k*44+(k*17)%44;gn[k]=((k&1)?-1:1)*powf(10,-3.f*k/25)*0.7f;}}
 for(int i=0;i<FR;i++){line[w&2047]=(buf[2*i]+buf[2*i+1])*0.5f;float v=0;for(int k=0;k<25;k++)v+=line[(w-at[k])&2047]*gn[k];w++;buf[2*i]+=v*0.7f;buf[2*i+1]-=v*0.7f;}}
static void out16(void){static uint32_t r=1;for(int i=0;i<FR*2;i++){r^=r<<13;r^=r>>17;r^=r<<5;float d=((int)(r&0xffff)-(int)(r>>16))*(1.f/65536);float s=buf[i]*32767+d;if(s>32767)s=32767;if(s<-32768)s=-32768;out[i]=(int16_t)lrintf(s);}}
static void run(const char*n,void(*f)(void)){double t=0;for(int r=0;r<REP;r++){convert_in();double a=now();f();t+=now()-a;}report(n,t,FR*REP);}
/* A filter ringing down into silence: the numbers go denormal. */
static void tail(const char*n){float z1=1e-30f,z2=0;volatile float a1=-1.9f,a2=0.9025f,sink;float A1=a1,A2=a2,acc=0;const int N=400000;double t=now();
 for(int i=0;i<N;i++){float y=z1;z1=-A1*y+z2;z2=-A2*y;acc+=y;if((i&1023)==0){z1+=1e-39f;}}sink=acc;(void)sink;printf("%-34s %8.1f ns/step\n",n,(now()-t)*1e9/N);}
int main(void){uint32_t r=12345;for(int i=0;i<FR*2;i++){r=r*1103515245u+12345u;in[i]=(int16_t)((int16_t)(r>>16)/4);}
 for(int pass=0;pass<2;pass++){printf("-- pass %d\n",pass+1);
 run("10 stereo biquads, float",bqf);run("10 stereo biquads, double",bqd);run("valve (ADAA), expf+log1pf",tube);run("velvet widener, 25 taps",velvet);run("float to 16-bit with dither",out16);}
 tail("denormal tail, default FPU");
#ifdef __mips__
 unsigned f;__asm__ volatile("cfc1 %0,$31":"=r"(f));printf("FCSR=%08x\n",f);f|=1u<<24;__asm__ volatile("ctc1 %0,$31"::"r"(f));
 tail("denormal tail, flush-to-zero");
#endif
 return 0;}

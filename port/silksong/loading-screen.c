// Small SDL2 loading display. SDL is loaded at runtime so the firmware supplies its own driver.
#define _GNU_SOURCE
#include <ctype.h>
#include <dlfcn.h>
#include <math.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef struct { int x,y,w,h; } Rect;
static volatile sig_atomic_t running = 1;
static void stop(int sig) { (void)sig; running = 0; }

// Five columns, seven rows. Uppercase letters and digits.
static const unsigned char glyphs[36][7] = {
 {14,17,17,31,17,17,17},{30,17,17,30,17,17,30},{14,17,16,16,16,17,14},
 {30,17,17,17,17,17,30},{31,16,16,30,16,16,31},{31,16,16,30,16,16,16},
 {14,17,16,23,17,17,15},{17,17,17,31,17,17,17},{31,4,4,4,4,4,31},
 {7,2,2,2,18,18,12},{17,18,20,24,20,18,17},{16,16,16,16,16,16,31},
 {17,27,21,21,17,17,17},{17,25,21,19,17,17,17},{14,17,17,17,17,17,14},
 {30,17,17,30,16,16,16},{14,17,17,17,21,18,13},{30,17,17,30,20,18,17},
 {15,16,16,14,1,1,30},{31,4,4,4,4,4,4},{17,17,17,17,17,17,14},
 {17,17,17,17,17,10,4},{17,17,17,21,21,21,10},{17,17,10,4,10,17,17},
 {17,17,10,4,4,4,4},{31,1,2,4,8,16,31},
 {14,17,19,21,25,17,14},{4,12,4,4,4,4,14},{14,17,1,2,4,8,31},
 {30,1,1,14,1,1,30},{2,6,10,18,31,2,2},{31,16,16,30,1,1,30},
 {14,16,16,30,17,17,14},{31,1,2,4,8,8,8},{14,17,17,14,17,17,14},
 {14,17,17,15,1,1,14}
};
static int (*color)(void *,uint8_t,uint8_t,uint8_t,uint8_t);
static int (*fill)(void *,const Rect *);
static void text(void *r, int x, int y, int scale, const char *s)
{
 for (; *s; s++, x += 6*scale) {
  int c=toupper((unsigned char)*s);
  int n = c >= 'A' && c <= 'Z' ? c-'A' : c >= '0' && c <= '9' ? 26+c-'0' : -1;
  if (n < 0) {
   if (c == '.') { Rect p={x+2*scale,y+6*scale,scale,scale}; fill(r,&p); }
   if (c == ':') { Rect a={x+2*scale,y+2*scale,scale,scale}, b={x+2*scale,y+5*scale,scale,scale}; fill(r,&a); fill(r,&b); }
   if (c == '-') { Rect p={x+scale,y+3*scale,3*scale,scale}; fill(r,&p); }
   if (c == '/') for (int j=0;j<7;j++) { Rect p={x+(4-j*4/6)*scale,y+j*scale,scale,scale}; fill(r,&p); }
   continue;
  }
  for (int j=0;j<7;j++) for (int i=0;i<5;i++) if (glyphs[n][j] & (16>>i)) {
   Rect p={x+i*scale,y+j*scale,scale,scale}; fill(r,&p);
  }
 }
}
// Keep long setup messages inside the panel.
static void wrapped(void *r, int y, const char *s, int lines)
{
 for (int i=0; i<lines && *s; i++, y+=19) {
  char part[43];
  size_t n=strlen(s);
  if (n>42) {
   n=42;
   while (n>24 && s[n]!=' ') n--;
  }
  memcpy(part,s,n); part[n]=0;
  text(r,68,y,2,part);
  s+=n;
  while (*s==' ') s++;
 }
}
int main(int argc, char **argv)
{
 if (argc != 2) return 1;
 void *lib=dlopen("libSDL2-2.0.so.0",RTLD_NOW|RTLD_LOCAL);
 if (!lib) lib=dlopen("libSDL2.so",RTLD_NOW|RTLD_LOCAL);
 if (!lib) return 1;
 #define LOAD(type,name) type = (__typeof__(type))dlsym(lib,name)
 int (*init)(uint32_t); LOAD(init,"SDL_Init");
 void *(*window)(const char *,int,int,int,int,uint32_t); LOAD(window,"SDL_CreateWindow");
 void *(*renderer)(void *,int,uint32_t); LOAD(renderer,"SDL_CreateRenderer");
 int (*logical)(void *,int,int); LOAD(logical,"SDL_RenderSetLogicalSize");
 int (*clear)(void *); LOAD(clear,"SDL_RenderClear");
 void (*present)(void *); LOAD(present,"SDL_RenderPresent");
 void (*pump)(void); LOAD(pump,"SDL_PumpEvents");
 void (*destroy_r)(void *); LOAD(destroy_r,"SDL_DestroyRenderer");
 void (*destroy_w)(void *); LOAD(destroy_w,"SDL_DestroyWindow");
 void (*quit)(void); LOAD(quit,"SDL_Quit");
 LOAD(color,"SDL_SetRenderDrawColor"); LOAD(fill,"SDL_RenderFillRect");
 if (!init||!window||!renderer||!logical||!clear||!present||!pump||!destroy_r||!destroy_w||!quit||!color||!fill) return 1;
 if (init(0x20)) return 1;
 void *w=window("Silksong loading",0x2fff0000,0x2fff0000,640,480,0x1001);
 if (!w) { quit(); return 1; }
 void *r=renderer(w,-1,0);
 if (!r) { destroy_w(w); quit(); return 1; }
 logical(r,640,480);
 signal(SIGTERM,stop); signal(SIGINT,stop); signal(SIGHUP,stop);
 struct timespec begin,now; clock_gettime(CLOCK_MONOTONIC,&begin);
 char stage[80]="COPYING GAME CODE", line[80], detail[80]="";
 unsigned frame=0;
 while (running) {
  clock_gettime(CLOCK_MONOTONIC,&now);
  int elapsed=(int)(now.tv_sec-begin.tv_sec);
  if (frame%12==0) {
   FILE *f=fopen(argv[1],"r");
   if (f) {
    if (fgets(line,sizeof line,f)) { line[strcspn(line,"\r\n")]=0; snprintf(stage,sizeof stage,"%s",line); }
    if (fgets(line,sizeof line,f)) { line[strcspn(line,"\r\n")]=0; snprintf(detail,sizeof detail,"%s",line); }
    fclose(f);
   }
  }
  pump();
  color(r,13,18,29,255); clear(r);
  for (int i=0;i<48;i++) {
   int x=(i*97+(int)(frame*(1+i%3)/3))%660-10;
   int y=(i*71)%480;
   int c=35+(i%4)*12;
   color(r,c,c+12,c+24,255); Rect p={x,y,3+i%3,3+i%3}; fill(r,&p);
  }
  color(r,23,32,48,255); Rect panel={40,95,560,290}; fill(r,&panel);
  color(r,142,199,219,255); text(r,68,122,3,"SILKSONG");
  color(r,220,230,238,255); wrapped(r,170,stage,1);
  if (*detail) wrapped(r,198,detail,3);
  char timer[40]; snprintf(timer,sizeof timer,"ELAPSED %d",elapsed);
  text(r,68,267,2,timer);
  for (int i=0;i<8;i++) {
   double a=(double)frame*0.12+i*0.785398;
   int x=320+(int)(22*cos(a)), y=330+(int)(22*sin(a));
   color(r,70+i*22,110+i*17,145+i*14,255);
   Rect p={x,y,8,8}; fill(r,&p);
  }
  present(r); frame++;
  struct timespec delay={0,83333333}; nanosleep(&delay,NULL);
 }
 destroy_r(r); destroy_w(w); quit(); dlclose(lib);
 return 0;
}

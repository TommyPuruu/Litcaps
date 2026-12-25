/* Prova di salvataggio e lettura con una memoria finta. */
#include <stdio.h>
#include <string.h>
#include "wt59f164.h"
#include "rgb.h"
#include "usb.h"
#include "spi_flash.h"
#include "storage.h"
#include "remap.h"
uint8_t host_mem[0x20000]; static uint32_t now; static uint8_t fl[4096]; static int writes;
uint32_t timer_read_ms(void){return now;} void delay_ms(uint32_t m){(void)m;} void delay_us(uint32_t m){(void)m;}
bool usb_is_suspended(void){return false;} bool usb_is_configured(void){return true;} uint8_t usb_get_kbd_leds(void){return 0;}
uint16_t matrix_get_row(uint8_t r){(void)r;return 0;}
void spi_flash_read(uint32_t a,uint8_t*b,uint32_t n){memcpy(b,fl+(a-STORAGE_SPI1_ADDR),n);}
void spi_flash_erase_4k(uint32_t a){(void)a;memset(fl,255,4096);writes++;}
void spi_flash_program_page(uint32_t a,const uint8_t*b,uint32_t n){ a-=STORAGE_SPI1_ADDR; if((a&255)+n>256){puts("pagina superata");n=0;} for(uint32_t i=0;i<n;i++) fl[a+i]&=b[i]; }
static uint16_t crc(const uint8_t*d,int n){uint16_t c=0xFFFF;while(n--){c^=(uint16_t)(*d++<<8);for(int b=0;b<8;b++)c=(uint16_t)((c&0x8000)?(c<<1)^0x1021:c<<1);}return c;}
static int ko; static void T(int c,const char*n){printf("  %s %s\n",c?"ok  ":"ERRORE",n);ko+=!c;}
int main(void){
  puts("Salvataggio"); settings_t*s=settings_raw(); memset(fl,255,4096); settings_defaults(); storage_load(); T(s->brightness==80&&s->mode==RGB_KEYS,"memoria vuota: impostazioni iniziali");
  s->brightness=33; s->typing=2; s->top_row=1; s->arrows=2; (*key_map_raw())[2][1]=0x433; (*key_colors_raw())[4][12][2]=7; settings_t c=*s; storage_mark_dirty(); storage_task(); int early=writes; now=1600; storage_task(); storage_task();
  T(early==0&&writes==1,"scrive una volta sola, dopo 1,5 s"); settings_defaults(); remap_defaults(); storage_load(); T((*key_map_raw())[2][1]==0x433&&!memcmp(&c,s,sizeof c)&&(*key_colors_raw())[4][12][2]==7,"tutto riletto uguale");
  fl[40]^=1; settings_defaults(); storage_load(); T(s->brightness==80,"dati rovinati ignorati");
  uint8_t o[16]={0x31,0x36,0x4B,0x53,0x02,0x4D,0,0, 1,144,128,0,0,85,255,0}; uint16_t k=crc(o,16); o[6]=(uint8_t)k;o[7]=(uint8_t)(k>>8); memset(fl,255,4096); memcpy(fl,o,16); settings_defaults(); storage_load(); T(s->brightness==144&&s->mode==RGB_KEYS&&s->caps_rgb[1]==255,"luminosita' della 3.7 conservata");
  uint8_t v[232]={0x31,0x36,0x4B,0x53,0x03,0x4D,0,0, 1,60,50,2,9,8,7,0,255,0,3,1,1,30}; for(int i=22;i<232;i++) v[i]=(uint8_t)i; k=crc(v,232); v[6]=(uint8_t)k;v[7]=(uint8_t)(k>>8); memset(fl,255,4096); memcpy(fl,v,232); settings_defaults(); storage_load();
  T(s->brightness==60&&s->typing==2&&s->startup==3&&s->top_row==1&&s->caps_hold==30&&s->fx_brightness==60&&!memcmp(key_colors_raw(),v+22,210),"tutte le impostazioni della 4.0 conservate");
  v[8+3]=3; v[6]=v[7]=0; k=crc(v,232); v[6]=(uint8_t)k;v[7]=(uint8_t)(k>>8); memcpy(fl,v,232); settings_defaults(); storage_load(); T(s->typing==TYPING_GLOW&&s->typing_color==COLOR_RANDOM,"effetto \"colori a caso\" della 4.0 convertito");
  { uint8_t n[248]={0x31,0x36,0x4B,0x53,0x04,0x4D,0,0, 4,255,17,2,9,8,7,0,255,0,6,1,2,25,254,1,1,2,3,4,5,6,3,77,1,50,60,70,80}; for(int i=37;i<247;i++) n[i]=(uint8_t)i; k=crc(n,248); n[6]=(uint8_t)k;n[7]=(uint8_t)(k>>8); memset(fl,255,4096); memcpy(fl,n,248); settings_defaults(); remap_defaults(); storage_load();
    T(!memcmp(s,n+8,29)&&!memcmp(key_colors_raw(),n+37,210)&&s->startup_color==STARTC_CUSTOM&&!memcmp(s->startup_rgb,n+12,3)&&s->arrows==0&&(*key_map_raw())[0][0]==0,"tutte le impostazioni della 4.1 conservate"); }
  { /* 4.3 -> 4.4: tutto uguale, nessun tasto fisso */ settings_defaults(); s->mode=RGB_MOON; s->brightness=61; (*key_map_raw())[1][3]=0x35; (*key_colors_raw())[4][13][2]=9; settings_t c2=*s; storage_save_now(); fl[4]=0x05; memset(fl+392,255,40); fl[6]=fl[7]=0; k=crc(fl,392); fl[6]=(uint8_t)k; fl[7]=(uint8_t)(k>>8); settings_defaults(); remap_defaults(); storage_load(); int z=1; for(int r=0;r<5;r++) z&=(*key_fixed_raw())[r]==0;
    T(z&&!memcmp(&c2,s,sizeof c2)&&(*key_map_raw())[1][3]==0x35&&(*key_colors_raw())[4][13][2]==9,"tutto cio' che c'era nella 4.3 conservato");
    (*key_fixed_raw())[2]=0x0E; storage_save_now(); settings_defaults(); storage_load(); T((*key_fixed_raw())[2]==0x0E&&(*key_fixed_raw())[0]==0&&s->mode==RGB_MOON,"tasti a colore fisso salvati"); }
  printf("MEMORIA: %d errori\n",ko); return ko; }

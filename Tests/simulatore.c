/* Tastiera finta per provare l'app: 32 byte in ingresso, 32 in uscita, con il vero codice del canale. */
#include <stdio.h>
#include <string.h>
#include <time.h>
#include "wt59f164.h"
#include "rgb.h"
#include "usb.h"
#include "storage.h"
uint8_t host_mem[0x20000];
uint32_t timer_read_ms(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return (uint32_t)(t.tv_sec*1000+t.tv_nsec/1000000);}
void delay_ms(uint32_t m){(void)m;} void delay_us(uint32_t m){(void)m;}
bool usb_is_suspended(void){return false;} bool usb_is_configured(void){return true;} uint8_t usb_get_kbd_leds(void){return 0;}
/* SHIFT_DOPO=n: i due Shift risultano premuti dalla richiesta 0x27 numero n in poi */
static int shift_dopo=0,viste=0; uint16_t matrix_get_row(uint8_t r){return (r==3&&shift_dopo&&viste>=shift_dopo)?0x1001:0;} void reboot_to_cdboot(void){}
void spi_flash_read(uint32_t a,uint8_t*b,uint32_t n){(void)a;memset(b,255,n);} void spi_flash_erase_4k(uint32_t a){(void)a;} void spi_flash_program_page(uint32_t a,const uint8_t*b,uint32_t n){(void)a;(void)b;(void)n;}
#include <stdlib.h>
int main(void){ if(getenv("SHIFT_DOPO")) shift_dopo=atoi(getenv("SHIFT_DOPO")); uint8_t p[32]; settings_defaults(); while(fread(p,1,32,stdin)==32){ if(p[0]==0x27) viste++; via_process_packet(p); fwrite(p,1,32,stdout); fflush(stdout);} return 0; }

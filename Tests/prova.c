/* Simulazione: stesso codice del firmware, registri del chip finti. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include "wt59f164.h"
#include "keymap.h"
#include "usb.h"
#include "rgb.h"
#include "spi_flash.h"
#include "storage.h"
#include "remap.h"
uint8_t host_mem[0x20000]; static uint32_t now=1000; static int autotick;
uint32_t timer_read_ms(void){ if(autotick) now++; return now; }
void delay_ms(uint32_t m){(void)m;} void delay_us(uint32_t m){(void)m;} void wdt_kick(void){}
static int boots; void reboot_to_cdboot(void){ boots++; }
static uint16_t mx[5]; uint16_t matrix_get_row(uint8_t r){return mx[r];}
static uint8_t tx[256]; static int txn; static uint32_t txslot[256], cnt; uint8_t rx[64]; int rxi; static uint32_t rxv;
volatile uint32_t* host_tx(void){ return &txslot[txn++]; }
static struct{int ep,n;uint8_t d[64];} logv[256]; static int nlog;
volatile uint32_t* host_cnt(void){ logv[nlog].ep=(int)USB_EPINDEX; logv[nlog].n=txn; for(int i=0;i<txn&&i<64;i++)logv[nlog].d[i]=(uint8_t)txslot[i]; nlog++; txn=0; return &cnt; }
volatile uint32_t* host_rx(void){ rxv=rx[rxi++]; return &rxv; }
static int ok,ko;
#define T(c,name) do{ if(c){ok++;printf("  ok   %s\n",name);}else{ko++;printf("  ERRORE %s (riga %d)\n",name,__LINE__);} }while(0)
static void irq_ep(uint32_t fi){ USB_USBFI=fi; usb_ep_irq_handler(); USB_USBFI=0; }
static void run(int ms){ for(int i=0;i<ms;i++){ now++; keymap_task(true); irq_ep(0x1C);} }
static void bus(uint32_t f){ USB_USBFI2=f; usb_bus_irq_handler(); }
static void setup(uint8_t a,uint8_t b,uint16_t v,uint16_t i,uint16_t l){ uint8_t s[8]={a,b,v&255,v>>8,i&255,i>>8,l&255,l>>8}; memcpy(rx,s,8);rxi=0; USB_RXSTAT=0x11;USB_RXCNT=8; irq_ep(2);}
static void led(uint8_t v){ setup(0x21,9,0x200,0,1); rx[0]=v;rxi=0;USB_RXSTAT=1;USB_RXCNT=1;irq_ep(2);}
static void dn(int r,int c){mx[r]|=1u<<c;run(3);} static void up(int r,int c){mx[r]&=~(1u<<c);run(3);}
static uint8_t *last(int ep){ for(int i=nlog-1;i>=0;i--) if(logv[i].ep==ep) return logv[i].d; static uint8_t z[64]; return z; }
static int kb(uint8_t mod,uint8_t key){ uint8_t*d=last(1); return d[0]==mod&&d[2]==key&&d[3]==0; }
static int cons(uint16_t u){ for(int i=0;i<nlog;i++) if(logv[i].ep==2&&logv[i].n==3&&logv[i].d[0]==1&&(logv[i].d[1]|logv[i].d[2]<<8)==u) return 1; return 0; }
static int cons_rel(void){ uint8_t*d=last(2); return d[1]==0&&d[2]==0; }
static void clr(void){nlog=0;}
static uint16_t* test_fb(int r,int led){ return fx_fb[r][led]; }
static void fr(int n){ while(n--){ now+=16; for(int i=0;i<6;i++) rgb_task(); } }
static int px(int r,int l,int R,int G,int B){ uint16_t*p=test_fb(r,l); int b=settings_raw()->brightness; return p[0]==R*b&&p[1]==G*b&&p[2]==B*b; }
static int allpx(int R,int G,int B){ int k=1; for(int r=0;r<5;r++) for(int l=1;l<=14;l++) k&=px(r,l,R,G,B); return k; }
static uint8_t q[32]; static uint8_t* via(int a,int b,int c,int d){ memset(q,0,32); q[0]=(uint8_t)a;q[1]=(uint8_t)b;q[2]=(uint8_t)c;q[3]=(uint8_t)d; via_process_packet(q); return q; }
#define FN 4,12
int main(void){
  usb_init(); keymap_init(); settings_defaults(); setup(0,9,1,0,0); run(5); clr();
  puts("Tasti base"); struct{int r,c;uint8_t m,k;const char*n;} b[]={
   {0,0,0,0x29,"Esc"},{0,1,0,0x1E,"1"},{0,11,0,0x2D,"'  ?"},{0,12,0,0x2E,"i' ^"},{0,13,0,0x2A,"Cancella"},{1,11,0,0x2F,"e' e'"},{1,12,0,0x30,"+ *"},{1,13,0,0x31,"u' par"},{2,10,0,0x33,"o' c,"},{2,11,0,0x34,"a' gradi"},{3,10,0,0x38,"- _"},
   {4,0,1,0,"control"},{4,1,4,0,"option (Win)"},{4,2,8,0,"command (Alt)"},{4,9,0x80,0,"command destro"},{4,10,0x40,0,"option destro"},{4,11,0x10,0,"control destro"}};
  for(unsigned i=0;i<sizeof b/sizeof*b;i++){ dn(b[i].r,b[i].c); int g=kb(b[i].m,b[i].k); up(b[i].r,b[i].c); T(g&&kb(0,0),b[i].n);}
  puts("Fn + tasto"); struct{int r,c;uint8_t m,k;const char*n;} f[]={
   {0,0,0,0x64,"Fn+Esc = \\ |"},{3,1,0,0x35,"Fn+Z = < >"},{0,13,0,0x4C,"Fn+Cancella = canc. avanti"},{2,12,0,0x58,"Fn+Invio"},{4,9,0,0x50,"freccia sx"},{4,10,0,0x51,"freccia giu"},{4,11,0,0x4F,"freccia dx"},{3,10,0,0x52,"freccia su"},{2,8,0,0x4A,"Home"},{3,8,0,0x4D,"Fine"},{2,9,0,0x4B,"PagSu"},{3,9,0,0x4E,"PagGiu"},{1,7,0x0A,0x22,"Cmd+Shift+5"}};
  for(unsigned i=0;i<sizeof f/sizeof*f;i++){ clr(); dn(FN); dn(f[i].r,f[i].c); int g=kb(f[i].m,f[i].k); up(f[i].r,f[i].c); up(FN); run(30); T(g&&kb(0,0)&&!cons(0x29D),f[i].n);}
  puts("Fila in alto del Mac"); struct{int c;uint16_t u;const char*n;} m[]={{1,0x70,"luminosita -"},{2,0x6F,"luminosita +"},{3,0x29F,"Mission Control"},{4,0x221,"Spotlight"},{5,0xCF,"Dettatura"},{7,0xB6,"indietro"},{8,0xCD,"play/pausa"},{9,0xB5,"avanti"},{10,0xE2,"muto"},{11,0xEA,"volume -"},{12,0xE9,"volume +"}};
  for(unsigned i=0;i<sizeof m/sizeof*m;i++){ clr(); dn(FN); dn(0,m[i].c); int g=cons(m[i].u); up(0,m[i].c); up(FN); run(30); T(g&&cons_rel(),m[i].n);}
  clr(); dn(FN); dn(0,6); uint8_t*d=last(2); int g=d[0]==2&&d[1]==1; up(0,6); up(FN); d=last(2); T(g&&d[0]==2&&d[1]==0,"Non disturbare");
  int all=1; for(int i=1;i<=12;i++){ clr(); dn(FN);dn(4,0);dn(0,i); all&=kb(0,(uint8_t)(0x39+i)); up(0,i);up(4,0);up(FN);} T(all,"Fn+Ctrl+numeri = F1..F12");
  puts("Tasto Globo"); clr(); dn(FN); up(FN); run(30); T(cons(0x29D)&&cons_rel(),"Fn da solo = Globo"); clr(); dn(FN); run(400); up(FN); run(30); T(!cons(0x29D),"Fn tenuto a lungo = niente");
  puts("Combinazioni"); clr(); dn(4,2);dn(3,3); T(kb(8,6),"command+C"); up(3,3);up(4,2);
  dn(4,1);dn(2,10); T(kb(4,0x33),"option+o' = @"); up(2,10);up(4,1);
  dn(3,0);dn(4,2);dn(0,4); T(kb(0x0A,0x21),"shift+command+4"); up(0,4);up(4,2);up(3,0);
  dn(4,2);dn(FN);dn(4,9); T(kb(8,0x50),"command+freccia"); up(4,9);up(FN);up(4,2);run(30); T(kb(0,0),"nessun tasto bloccato");
  puts("Blocco maiuscole");
  int seen=0; led(0); clr(); mx[2]|=1; run(115); mx[2]&=~1; run(300); for(int i=0;i<nlog;i++) if(logv[i].ep==1) for(int k=2;k<8;k++) seen|=(logv[i].d[k]==0x39); T(!seen,"tocco breve (115 ms) ignorato");
  mx[2]|=1; run(115); T(!kb(0,0x39),"non parte prima del tempo"); run(20); T(kb(0,0x39),"tenuto 125 ms: passa al Mac"); mx[2]&=~1; run(3); T(kb(0,0),"rilascio pulito");
  led(2); dn(2,0); T(kb(0,0x39),"se e' acceso, un tocco lo spegne"); up(2,0); T(kb(0,0),"rilascio pulito dopo lo spegnimento"); led(0);
  mx[2]|=1; run(50); dn(3,3); T(kb(0,6),"scrivere mentre lo sfiori non lo attiva"); up(3,3); mx[2]&=~1; run(300); T(kb(0,0),"nessun tasto bloccato dopo lo sfioramento");
  led(2); T(usb_get_kbd_leds()==2,"spia accesa dal Mac"); led(0); T(usb_get_kbd_leds()==0,"spia spenta dal Mac");
  settings_t*cf=settings_raw(); T(cf->caps_rgb[0]==0&&cf->caps_rgb[1]==255&&cf->caps_rgb[2]==0,"spia verde");
  puts("Luci"); settings_t s0=*cf; int same=1; dn(FN);
  for(int c=0;c<14;c++) for(int r=0;r<5;r++) if(!(r==4&&c==12)){ dn(r,c); up(r,c); same&=!memcmp(&s0,cf,sizeof s0); }
  up(FN); run(30); T(same,"nessuna combinazione Fn cambia le luci");
  int pl=1, lc[3]={10,11,12}, lk[3]={0x13,0x2F,0x30}; for(int i=0;i<3;i++){ dn(FN);dn(1,lc[i]); pl&=kb(0,(uint8_t)lk[i]); up(1,lc[i]);up(FN);run(30);} T(pl,"Fn+P, Fn+e', Fn++ scrivono la lettera normale");
  puts("Risveglio"); USB_SIEI=0xAA; bus(0x20); T(usb_is_suspended(),"stop riconosciuto"); now+=20; mx[1]=2; keymap_task(true); T(!(USB_SIEI&1),"non sveglia senza permesso"); mx[1]=0; keymap_task(true); irq_ep(4);
  setup(0,3,1,0,0); setup(0x80,0,0,0,2); T(last(0)[0]==2,"permesso del Mac registrato"); bus(0x20); mx[1]=2; keymap_task(true); T(!(USB_SIEI&1),"aspetta 5 ms"); mx[1]=0; keymap_task(true); now+=20; mx[1]=2; keymap_task(true); T(USB_SIEI==0xAB,"un tasto sveglia il Mac"); mx[1]=0; USB_SIEI=0xAA; bus(0x40); T(!usb_is_suspended(),"ripresa"); run(20); T(kb(0,0),"tasti rilasciati dopo la ripresa");
  setup(0,1,1,0,0); setup(0x80,0,0,0,2); T(last(0)[0]==0,"permesso revocabile");
  puts("Memoria U3 che non risponde"); autotick=1; storage_mark_dirty(); storage_save_now(); T(1,"il salvataggio termina senza bloccarsi"); storage_load(); dn(0,0); T(kb(0,0x29),"mappa tasti intatta"); up(0,0); autotick=0;
  puts("Descrittori USB"); extern const uint8_t g_usb_cfg_desc[]; T((g_usb_cfg_desc[2]|g_usb_cfg_desc[3]<<8)==g_usb_cfg_desc_len,"lunghezza"); int o=0; while(o<g_usb_cfg_desc_len&&g_usb_cfg_desc[o]) o+=g_usb_cfg_desc[o]; T(o==g_usb_cfg_desc_len,"catena coerente"); T((g_usb_cfg_desc[43+7]|g_usb_cfg_desc[43+8]<<8)==g_hid_cons_report_desc_len,"report multimediale"); uint16_t l; for(uint8_t i=0;i<3;i++){const uint8_t*q=usb_get_string_desc(i,&l); T(q[0]==l&&q[1]==3,"stringa");}
  puts("Righe luci"); rgb_init(); TIMER1->IF_OF=0x10; fr(2);
  gpio_port_t* pr[5]={GPIOC,GPIOA,GPIOA,GPIOB,GPIOB}; uint32_t mk[5]={8,2,4,4,1024}; int rot=1;
  for(int i=1;i<=10;i++){ int r=i%5; pr[r]->BR=0; rgb_timer1_irq(); rot&=(pr[r]->BR==0&&TIMER1->MAT0A==2400); rgb_poll(); rgb_poll(); rgb_timer1_irq(); rot&=(pr[r]->BR==mk[r]&&TIMER1->MAT0A==60000); }
  T(rot,"cambio riga solo a dati pronti, in ordine");
  cf->mode=RGB_OFF; memset(mx,0,sizeof mx); fr(200); led(2); int only=1; for(int i=1;i<=5;i++){ int r=i%5; pr[r]->BR=0; rgb_poll(); rgb_timer1_irq(); only&=((pr[r]->BR==mk[r])==(r==2)); } T(only,"a luci spente resta solo la spia maiuscole");
  bus(0x20); int dark=1; for(int i=1;i<=5;i++){ int r=i%5; pr[r]->BR=0; rgb_poll(); rgb_timer1_irq(); dark&=(pr[r]->BR!=mk[r]); } T(dark,"Mac in stop: tutto spento");
  T(boots==0,"nessun riavvio inatteso");
  USB_SIEI=0xAA; bus(0x40); led(0); settings_defaults(); memset(mx,0,sizeof mx); setup(0,9,1,0,0); run(20);
  puts("Colori e luminosita"); fr(3); T(allpx(255,255,255),"all'inizio tutto bianco");
  via(0x23,2,1,1); q[0]=0x23;q[1]=2;q[2]=1;q[3]=1;q[4]=255;q[5]=0;q[6]=10; via_process_packet(q); fr(2); T(px(2,2,255,0,10)&&px(2,3,255,255,255)&&px(1,2,255,255,255),"un tasto cambia colore, gli altri no");
  int seg=1; for(int c=0;c<14;c++) for(int n=0;n<=10;n++) for(int r=0;r<6;r++){ via(0x22,r,c,n); seg&=((q[0]==0x22)==(r<5&&n>=1&&n<=9&&c+n<=14)); } T(seg,"righe e colonne fuori posto rifiutate");
  memset(q,0,32);q[0]=0x23;q[1]=4;q[2]=5;q[3]=1;q[5]=200; via_process_packet(q); fr(2); T(px(4,4,0,200,0)&&px(4,6,0,200,0)&&px(4,8,0,200,0),"barra spaziatrice: tre luci insieme");
  via(0x25,0,0,0); fr(2); T(allpx(255,255,255)&&q[3]==80,"ritorno alle impostazioni iniziali");
  puts("Effetti di scrittura"); const char*en[]={"","si illumina","onda","macchia che si allarga","croce","laser","mappa di calore","si spegne","fuochi d'artificio","cerchi nell'acqua","vortice","fulmine","scintille","prisma"};
  for(int e=1;e<TYPING_COUNT;e++){ cf->typing=(uint8_t)e; fr(3); mx[2]|=1u<<6; run(3); fr(2); int ch=!px(2,7,255,255,255); int far=px(0,1,255,255,255); int mv=0; for(int k=0;k<60;k++){ fr(1); for(int r=0;r<5;r++) mv|=!px(r,10,255,255,255); } mx[2]=0; run(3); fr(1600); T(ch&&far&&!fx_busy()&&(mv==((e>=TYPING_RIPPLE&&e<=TYPING_LASER)||e>=TYPING_FIREWORK))&&allpx(255,255,255),en[e]); }
  cf->mode=RGB_OFF; cf->typing=TYPING_GLOW; fr(3); int dk=allpx(0,0,0); dn(2,6); fr(2); T(dk&&!px(2,7,0,0,0)&&px(2,9,0,0,0),"luci spente: si illumina solo il tasto premuto"); up(2,6); fr(300);
  { cf->mode=RGB_KEYS; cf->typing=TYPING_GLOW; cf->brightness=10; cf->fx_brightness=200; fr(300); dn(2,6); uint16_t*f=test_fb(2,7); fr(1); int a=f[0]==0&&f[1]==120*200&&f[2]==255*200&&px(0,1,255,255,255); up(2,6); fr(300); T(a&&allpx(255,255,255),"effetto a 200 con fondo a 10");
    cf->brightness=0; dn(2,6); fr(1); a=f[2]==255*200&&test_fb(0,1)[0]==0; up(2,6); fr(300); T(a,"fondo a zero: l'effetto si vede lo stesso"); cf->fx_brightness=255; cf->brightness=255; dn(2,6); fr(1); T(f[2]==65025,"massimo senza traboccare"); up(2,6); fr(300);
    cf->startup=START_RAINBOW; cf->brightness=5; cf->fx_brightness=100; via(0x24,0,0,0); fr(60); int mx1=0; for(int l=1;l<15;l++) for(int c=0;c<3;c++) if(test_fb(1,l)[c]>mx1) mx1=test_fb(1,l)[c]; fr(80); T(mx1>20000&&allpx(255,255,255),"arcobaleno di avvio con la luminosita degli effetti"); cf->brightness=80; cf->typing=0; cf->startup=0; }
  { int off=1,mv=1,all=1; for(int e=TYPING_FIREWORK;e<TYPING_COUNT;e++) for(int s=0;s<256;s+=51) for(int g=0;g<256;g+=51) for(int c=0;c<3;c++){ settings_defaults(); cf->mode=RGB_OFF; cf->typing=(uint8_t)e; cf->typing_speed=(uint8_t)s; cf->typing_size=(uint8_t)g; cf->typing_color=(uint8_t)c; cf->typing_fade=(uint8_t)(g^s); cf->typing_rgb[0]=200;
      int moved=0; uint16_t old[5][16][3]; for(int k=0;k<6;k++) fx_press((uint8_t)(k%5),(uint8_t)(k*5%14)); fr(2); memcpy(old,fx_fb,sizeof old); for(int k=0;k<40;k++){ fr(1); moved|=memcmp(old,fx_fb,sizeof old)!=0; } mv&=moved; fr(260); off&=!fx_busy()&&allpx(0,0,0); all&=fx_fb[4][4][0]==0; }
    T(mv,"effetti nuovi: si muovono con ogni velocita' e grandezza"); T(off&&all,"effetti nuovi: finiscono sempre"); settings_defaults(); fr(300); }
  puts("Luci di fondo"); const char*fn[]={"","","respiro","arcobaleno","onda","spirale","plasma","pioggia","stelle","fuoco","cometa","luna","equalizzatore","acquerello","gemme","vortici","cerchi"};
  for(int m=2;m<RGB_MODE_COUNT;m++){ settings_defaults(); cf->mode=(uint8_t)m; int moved=1,lit=1,ab=1; uint16_t old[5][16][3];
    for(int two=0;two<2;two++) for(int w=0;w<256;w+=85) for(int d=0;d<DIR_COUNT;d++){ cf->two_colors=(uint8_t)two; cf->width=(uint8_t)w; cf->direction=(uint8_t)d; fr(5); int ch=0; long sum=0; memcpy(old,fx_fb,sizeof old);
      for(int k=0;k<150;k++){ fr(1); ch|=memcmp(old,fx_fb,sizeof old)!=0; for(int r=0;r<5;r++) for(int l=1;l<15;l++){ sum+=fx_fb[r][l][0]+fx_fb[r][l][1]+fx_fb[r][l][2]; if(two&&m!=RGB_BREATHING&&m!=RGB_MOON) ab&=fx_fb[r][l][0]==0&&fx_fb[r][l][1]<=90*80; } } moved&=ch; lit&=sum>0; }
    T(moved&&lit&&ab,fn[m]); }
  settings_defaults(); cf->mode=RGB_WAVE; cf->speed=60; fr(1); { /* il disegno a destra di adesso era a sinistra poco fa */ int right=0,left=0; for(int d=0;d<2;d++){ cf->direction=(uint8_t)d; fr(1); uint16_t a[16][3]; memcpy(a,fx_fb[0],sizeof a); int bl=0,br=0; for(int k=0;k<40;k++){ fr(1); bl|=!memcmp(a[6],fx_fb[0][7],6); br|=!memcmp(a[7],fx_fb[0][6],6);} if(d) left=br&&!bl; else right=bl&&!br; } T(right&&left,"la direzione dell'onda si inverte"); }
  settings_defaults(); cf->typing=TYPING_CROSS; fr(2); dn(2,6); fr(200); int hold=!px(2,3,255,255,255); up(2,6); fr(300); T(hold&&allpx(255,255,255),"croce: resta finche' tieni il tasto");
  cf->typing=TYPING_GLOW; cf->typing_color=COLOR_RANDOM; dn(2,6); fr(1); uint16_t c1[3]; memcpy(c1,fx_fb[2][7],6); up(2,6); fr(300); dn(2,6); fr(1); T(memcmp(c1,fx_fb[2][7],6)!=0,"colore a caso: cambia a ogni pressione"); up(2,6); fr(300);
  cf->typing=TYPING_HEATMAP; for(int k=0;k<6;k++){ dn(2,6); up(2,6);} dn(2,9); up(2,9); fr(1); T(fx_fb[2][7][0]>fx_fb[2][10][0]&&fx_fb[2][10][2]>fx_fb[2][7][2],"mappa di calore: piu' usato = piu' rosso"); fr(6000); T(!fx_busy()&&allpx(255,255,255),"la mappa di calore si raffredda"); settings_defaults();
  { settings_defaults(); cf->mode=RGB_FIRE; cf->two_colors=1; cf->brightness=100; uint8_t A[2][3]={{255,0,0},{0,255,60}}, B[2][3]={{0,0,255},{120,0,255}}; int vivid=1; long na=0,nb=0,tot=0;
    for(int t=0;t<2;t++){ memcpy(cf->color_a,A[t],3); memcpy(cf->color_b,B[t],3); fr(100); for(int k=0;k<300;k++){ fr(1); for(int r=0;r<5;r++) for(int l=1;l<15;l++){ uint16_t*p=fx_fb[r][l]; int hi=0,lo=99999; for(int i=0;i<3;i++){ if(p[i]>hi)hi=p[i]; if(p[i]<lo)lo=p[i]; } vivid&=hi>=24000&&lo*3<hi; if(!t){ tot++; na+=p[0]>5*p[2]; nb+=p[2]>5*p[0]; } } } }
    printf("       base %ld%%, punta %ld%%\n",na*100/tot,nb*100/tot); T(vivid,"fuoco a due colori: sempre luminosi e saturi"); T(na*100/tot>=20&&nb*100/tot>=20,"fuoco a due colori: tutti e due ben visibili"); settings_defaults(); fr(2); }
  { settings_defaults(); cf->mode=RGB_MOON; cf->two_colors=1; cf->speed=60; uint8_t A[3]={190,60,255},B[3]={50,0,170}; memcpy(cf->color_a,A,3); memcpy(cf->color_b,B,3); cf->brightness=100; fr(5); int jump=0,maxl=0,minl=99999; uint16_t o2[5][16][3]; memcpy(o2,fx_fb,sizeof o2); int big=0,tot=0;
    for(int k=0;k<2500;k++){ fr(1); for(int r=0;r<5;r++)for(int l=1;l<15;l++){ int d=abs(fx_fb[r][l][2]-o2[r][l][2]); tot++; big+=d>25*100; if(d>jump)jump=d; int s=fx_fb[r][l][1]; if(s>maxl)maxl=s; if(fx_fb[r][l][2]<minl)minl=fx_fb[r][l][2]; } memcpy(o2,fx_fb,sizeof o2); }
    printf("       luna: salti bruschi %d su %d, luce max %d, buio min %d\n",big,tot,maxl,minl); T(big*200<tot&&maxl>18000&&minl<3500,"luna: movimento morbido e contrasto forte"); settings_defaults(); fr(2); }
  puts("Tasti a colore fisso"); { settings_defaults(); uint8_t w[32]; memset(w,0,32); w[0]=0x29; w[2]=0xFF; w[3]=0xFF; w[6]=1<<1; w[10]=1<<5; via_process_packet(w); T(w[2]==0xFF&&w[3]==0x3F&&w[6]==2&&w[10]==0x20,"solo colonne vere"); w[0]=0x29; w[2]=w[3]=0; via_process_packet(w);
    for(int i=0;i<3;i++){ (*key_colors_raw())[2][1][i]=(uint8_t)(10*i); (*key_colors_raw())[4][5][i]=(uint8_t)(90-10*i); } int a=1,mv=0; cf->typing=TYPING_RIPPLE;
    for(int m=0;m<RGB_MODE_COUNT;m++){ cf->mode=(uint8_t)m; for(int k=0;k<120;k++){ if(k==20) fx_press(2,2); fr(1); a&=px(2,2,0,10,20)&&px(4,4,90,80,70)&&px(4,6,90,80,70)&&px(4,8,90,80,70); mv|=!px(2,3,255,255,255); } } T(a&&mv,"fermi con ogni effetto, anche mentre si scrive");
    memset(w,0,32); w[0]=0x28; via_process_packet(w); T(w[6]==2&&w[10]==0x20,"riletti uguali"); via(0x25,0,0,0); via(0x28,0,0,0); int z=1; for(int i=1;i<32;i++) z&=q[i]==0; T(z,"tolti con le impostazioni iniziali"); }
  puts("Equalizzatore"); { settings_defaults(); cf->mode=RGB_EQ; cf->two_colors=1; for(int i=0;i<3;i++){cf->color_a[i]=0;cf->color_b[i]=0;} cf->color_a[2]=255; cf->color_b[0]=255;
    /* un segno per barra (tasti da 1 a 0, colore pieno): quante righe accese ha, e se due vicine si muovono insieme */
    int sc=1,full=1,base=1; long same=0,tot=0; for(int s=0;s<3;s++){ int lo=0,hi=0,prev[15]; memset(prev,0,sizeof prev); for(int k=0;k<500;k++){ fr(1); int n=0,h[15]; for(int l=1;l<15;l++){ h[l]=0; for(int r=0;r<4;r++){ int on=test_fb(r,l)[0]+test_fb(r,l)[2]>0; n+=on; if(l<12) h[l]+=test_fb(r,l)[0]+test_fb(r,l)[2]; } } lo|=n<34; hi|=n>14; for(int l=1;l<4;l++) base&=test_fb(4,l)[2]>0;
        for(int l=3;l<11;l++){ int a=h[l]-prev[l],b=h[l+1]-prev[l+1]; if(a||b){ tot++; same+=(a>0&&b>0)||(a<0&&b<0); } } memcpy(prev,h,sizeof h); } sc&=lo&&hi; full&=hi; }
    printf("       barre vicine che si muovono insieme: %ld%%\n",same*100/tot); T(sc&&full,"le tre animazioni salgono e scendono"); T(base,"la base resta accesa"); T(same*100/tot<75,"ogni barra si muove per conto suo"); settings_defaults(); fr(2); }
  { long sum[EQ_STYLE_COUNT],chg[EQ_STYLE_COUNT],left=0,right=0; int same=1; for(int s=0;s<EQ_STYLE_COUNT;s++){ settings_defaults(); cf->mode=RGB_EQ; cf->two_colors=1; for(int i=0;i<3;i++){cf->color_a[i]=0;cf->color_b[i]=0;} cf->color_a[2]=cf->color_b[2]=255; cf->width=(uint8_t)s; fr(60); sum[s]=chg[s]=0; int prev[15]={0};
      for(int k=0;k<1500;k++){ fr(1); for(int l=1;l<12;l++){ int h=0; for(int r=0;r<4;r++) h+=test_fb(r,l)[2]/80; sum[s]+=h; chg[s]+=h>prev[l]?h-prev[l]:prev[l]-h; prev[l]=h; if(s==EQ_BASS){ if(l<4) left+=h; if(l>7&&l<11) right+=h; } } } }
    printf("       altezza media %ld %ld %ld %ld %ld %ld | movimento %ld %ld %ld %ld %ld %ld\n",sum[0]/16500,sum[1]/16500,sum[2]/16500,sum[3]/16500,sum[4]/16500,sum[5]/16500,chg[0]/16500,chg[1]/16500,chg[2]/16500,chg[3]/16500,chg[4]/16500,chg[5]/16500);
    T(chg[EQ_SLOW]*3<chg[EQ_FAST],"stile lento e stile veloce"); T(sum[EQ_LOW]*2<sum[EQ_FAST],"stile a barre basse"); T(left>right*2,"stile con i bassi forti"); printf("       barre alte: altezza %ld, movimento %ld\n",sum[EQ_HIGH]/16500,chg[EQ_HIGH]/16500); T(sum[EQ_HIGH]>sum[EQ_FAST]*2&&chg[EQ_HIGH]>chg[EQ_SLOW],"stile a barre alte");
    settings_defaults(); cf->mode=RGB_EQ; cf->width=128; fr(1); same=cf->width==128; T(same&&chg[EQ_WAVE]>0,"onda, e i valori vecchi restano validi"); settings_defaults(); fr(2); }
  puts("Colore dell'avvio"); { int okc=1; for(int a=1;a<START_COUNT;a++){ if(a==START_RAINBOW) continue; int saw[3]={0,0,0}; for(int m=0;m<3;m++){ settings_defaults(); cf->mode=RGB_KEYS; cf->startup=(uint8_t)a; cf->startup_color=(uint8_t)m; memset(key_colors_raw(),0,210); for(int r=0;r<5;r++)for(int c=0;c<14;c++)(*key_colors_raw())[r][c][1]=200; cf->startup_rgb[0]=255;cf->startup_rgb[1]=0;cf->startup_rgb[2]=0; via(0x24,0,0,0);
      int red=0,white=0; for(int k=0;k<130;k++){ fr(1); for(int r=0;r<5;r++)for(int l=1;l<15;l++){ red|=fx_fb[r][l][0]>20000; white|=fx_fb[r][l][2]>20000; } } int end=1; for(int l=1;l<15;l++) end&=px(1,l,0,200,0); okc&=end; saw[m]=red+2*white; }
      okc&=saw[STARTC_THEME]==0&&saw[STARTC_NONE]==(a==START_WIPE?3:0)&&saw[STARTC_CUSTOM]==1; } T(okc,"tema, nessuno, personalizzato: il colore giusto in ogni animazione"); settings_defaults(); fr(2); }
  puts("Animazione di avvio"); cf->mode=RGB_KEYS; cf->typing=0; const char*an[]={"","dissolvenza","da sinistra a destra","dal centro","arcobaleno","tasti sparsi","lama di colore"};
  for(int a=1;a<START_COUNT;a++){ cf->startup=(uint8_t)a; via(0x24,0,0,0); fr(1); int dark0=!allpx(255,255,255); fr(40); int mid=!allpx(255,255,255); fr(80); T(dark0&&mid&&allpx(255,255,255),an[a]); }
  cf->startup=START_NONE; via(0x24,0,0,0); fr(1); T(allpx(255,255,255),"nessuna animazione se disattivata");
  cf->startup=START_FADE; bus(0x20); fr(3); bus(0x40); fr(1); int no=allpx(255,255,255); cf->startup_wake=1; bus(0x20); fr(3); bus(0x40); fr(2); T(no&&!allpx(255,255,255),"al risveglio solo se richiesto"); fr(120); cf->startup=0; cf->startup_wake=0;
  puts("Fila in alto invertita"); cf->top_row=TOP_SWAP; int sw=1; struct{int c;uint16_t u;} t2[]={{1,0x70},{2,0x6F},{3,0x29F},{4,0x221},{5,0xCF},{7,0xB6},{8,0xCD},{9,0xB5},{10,0xE2},{11,0xEA},{12,0xE9}};
  for(int i=0;i<11;i++){ clr(); dn(0,t2[i].c); sw&=cons(t2[i].u); up(0,t2[i].c); sw&=cons_rel(); } T(sw,"senza Fn: luminosita, volume e le altre funzioni");
  uint8_t nk[12]={0x1E,0x1F,0x20,0x21,0x22,0x23,0x24,0x25,0x26,0x27,0x2D,0x2E}; sw=1; for(int i=0;i<12;i++){ clr(); dn(FN); dn(0,i+1); sw&=kb(0,nk[i]); up(0,i+1); up(FN); run(30); } T(sw&&kb(0,0),"con Fn: numeri");
  sw=1; for(int i=1;i<=12;i++){ clr(); dn(FN);dn(4,0);dn(0,i); sw&=kb(0,(uint8_t)(0x39+i)); up(0,i);up(4,0);up(FN);run(30);} T(sw,"Fn+Ctrl+numeri = ancora F1..F12");
  dn(3,0); dn(0,1); T(kb(2,0x1E),"Shift+1 = ! senza Fn"); up(0,1); up(3,0); dn(4,2); dn(0,4); T(kb(8,0x21),"command+4 senza Fn"); up(0,4); up(4,2);
  dn(0,0); T(kb(0,0x29),"Esc non cambia"); up(0,0); dn(1,1); T(kb(0,0x14),"le lettere non cambiano"); up(1,1);
  cf->top_row=TOP_SWAP_ALWAYS; clr(); dn(3,0); dn(0,1); T(cons(0x70),"inversione completa: anche con Shift"); up(0,1); up(3,0); dn(FN);dn(3,0);dn(0,1); T(kb(2,0x1E),"inversione completa: Fn+Shift+1 = !"); up(0,1);up(3,0);up(FN);run(30);
  dn(0,11); cf->top_row=TOP_NORMAL; up(0,11); T(cons_rel()&&kb(0,0),"cambio opzione a tasto premuto: niente resta bloccato");
  puts("Frecce"); { cf->arrows=ARROWS_SHIFT; int a=1; struct{int r,c;uint8_t k,m;} ar[]={{4,9,0x50,0x80},{4,10,0x51,0x40},{4,11,0x4F,0x10},{3,12,0x52,0x20}};
    for(int i=0;i<4;i++){ dn(ar[i].r,ar[i].c); a&=kb(0,ar[i].k); up(ar[i].r,ar[i].c); a&=kb(0,0); } T(a,"command, option, control e Shift destri = frecce"); a=1;
    for(int i=0;i<4;i++){ dn(FN); dn(ar[i].r,ar[i].c); a&=kb(ar[i].m,0); up(ar[i].r,ar[i].c); up(FN); run(30); } T(a,"con Fn tornano i tasti normali");
    dn(3,0); dn(4,9); T(kb(2,0x50),"Shift+freccia seleziona"); up(4,9); up(3,0); dn(3,10); T(kb(0,0x38),"il - resta -"); up(3,10);
    cf->arrows=ARROWS_MINUS; dn(3,10); a=kb(0,0x52); up(3,10); dn(FN);dn(3,10); a&=kb(0,0x38); up(3,10);up(FN);run(30); dn(3,12); a&=kb(0x20,0); up(3,12); T(a,"variante: freccia su' sul -, Shift destro normale");
    cf->arrows=ARROWS_OFF; dn(4,9); T(kb(0x80,0),"disattivate: tutto come prima"); up(4,9); }
  puts("Tasti personalizzati"); { uint16_t (*km)[14]=*key_map_raw(); uint8_t w[32]; int a;
    #define MAPSET(row,col,v) do{ memset(w,0,32); w[0]=0x26; w[1]=row; via_process_packet(w); w[0]=0x27; w[1]=row; w[2]=0; w[4+2*(col)]=(uint8_t)(v); w[5+2*(col)]=(uint8_t)((v)>>8); via_process_packet(w);}while(0)
    MAPSET(2,1,0x0433); T(w[0]==0x27&&w[2]==0&&km[2][1]==0,"senza i due Shift: rifiutato"); mx[3]=1; MAPSET(2,1,0x0433); a=w[2]==0; mx[3]=0x1000; MAPSET(2,1,0x0433); a&=w[2]==0&&km[2][1]==0; T(a,"con un solo Shift: rifiutato");
    mx[3]=0x1001; MAPSET(2,1,0x0433); MAPSET(2,2,0x0005); mx[3]=0; run(5); T(w[2]==1&&km[2][1]==0x433,"con i due Shift: accettato");
    dn(2,1); T(kb(4,0x33),"A scrive @ (option+o')"); dn(2,3); uint8_t*d=last(1); T(d[0]==0&&d[2]==7&&d[3]==0,"scrivendo veloce, la lettera dopo resta normale"); up(2,1); up(2,3); T(kb(0,0),"nessun tasto bloccato"); dn(2,2); T(kb(0,5),"S scrive B"); up(2,2); dn(3,0);dn(2,2); T(kb(2,5),"Shift+S scrive B maiuscola"); up(2,2);up(3,0);
    dn(4,2);dn(2,2);T(kb(8,5),"command+tasto segue il nuovo carattere"); up(2,2);up(4,2);
    mx[3]=0x1001; MAPSET(2,1,0x35); mx[3]=0; run(5); dn(2,1); a=kb(0,0x35); run(500); a&=kb(0,0x35); up(2,1); a&=kb(0,0); T(a,"tasto assegnato a <: scrive <, anche tenuto premuto");
    dn(3,0);dn(2,1); a=kb(2,0x35); up(2,1);up(3,0); dn(3,12);dn(2,1); a&=kb(0x20,0x35); up(2,1);up(3,12); T(a,"< con Shift sinistro o destro = >");
    dn(4,1);dn(2,1); a=kb(4,0x35); up(2,1);up(4,1); dn(4,2);dn(2,1); a&=kb(8,0x35); up(2,1);up(4,2); T(a&&kb(0,0),"< con option e command: come il tasto originale"); mx[3]=0x1001; MAPSET(2,1,0x0433); mx[3]=0; run(5);
    mx[3]=0x1001; uint16_t badk[]={0x01,0x39,0x3A,0xE3,0xA9,0x0804,0x0104,0x5221,0x7C00,0x7700,0x4104,0x2204,0x1204}; a=1; for(unsigned i=0;i<sizeof badk/2;i++){ MAPSET(1,3,badk[i]); a&=km[1][3]==0; } MAPSET(4,12,0x04); a&=km[4][12]==0; mx[3]=0; run(5); T(a,"command, control, macro, aggiornamento e Fn mai assegnabili");
    MAPSET(2,2,0); T(w[2]==1&&km[2][2]==0&&km[2][1]!=0,"togliere una modifica non richiede i tasti"); cf->arrows=ARROWS_SHIFT; mx[3]=0x1001; MAPSET(4,9,0x04); mx[3]=0; run(5); dn(4,9); a=kb(0,0x50); up(4,9); dn(FN);dn(4,9); a&=kb(0,4); up(4,9);up(FN);run(30); cf->arrows=0; T(a,"le frecce hanno la precedenza, con Fn il personalizzato");
    mx[3]=0x1001; mx[0]=1; run(2900); a=km[2][1]!=0; run(200); a&=km[2][1]==0&&km[4][9]==0; mx[3]=0; mx[0]=0; run(5); T(a,"Shift+Shift+Esc per 3 secondi: tasti normali"); dn(2,1); T(kb(0,4),"A torna A"); up(2,1); clr(); remap_defaults(); }
  puts("Attesa del blocco maiuscole"); cf->caps_hold=60; mx[2]|=1; run(290); int e1=!kb(0,0x39); run(20); T(e1&&kb(0,0x39),"300 ms"); mx[2]=0; run(5); cf->caps_hold=0; dn(2,0); T(kb(0,0x39),"nessuna attesa"); up(2,0); cf->caps_hold=25;
  puts("Canale di servizio"); uint8_t p[32],p2[32]; int leak=0,refused=0,nr=0; settings_defaults();
  for(int c=0;c<256;c++) for(int a=0;a<256;a++){
    memset(p,0xA5,32); p[0]=(uint8_t)c;p[1]=(uint8_t)a; if((a&3)==0){p[2]=(uint8_t)(a%14);p[3]=(uint8_t)(a%9+1);} memcpy(p2,p,32);
    settings_defaults(); via_process_packet(p); settings_defaults(); mx[1]=0x0A; mx[2]=0x1F0; mx[0]=2; keymap_task(true); via_process_packet(p2); memset(mx,0,sizeof mx); keymap_task(true);
    leak|=memcmp(p,p2,32); if(!(c==1||c==2||c==0x0B||(c>=0x20&&c<=0x29))){ nr++; refused+=(p[0]==0xFF); for(int i=1;i<32;i++) leak|=p[i]; } }
  T(!leak,"65.536 richieste: risposte identiche con o senza tasti premuti"); T(refused==nr,"tutto il resto rifiutato");
  uint32_t rs=7; for(int k=0;k<40000;k++){ for(int i=0;i<32;i++){ rs=rs*1664525u+1013904223u; p[i]=(uint8_t)(rs>>24);} if(k&1) p[0]=(uint8_t)(0x20+(p[0]%10)); if(p[0]==0x21) p[1]=(k&2)?3:0x83; if(p[0]==0x27) p[1]%=5; via_process_packet(p); if(k%7==0){ mx[k%5]=(uint16_t)(rs&0x7FF); keymap_task(true); fr(1); } }
  T(cf->mode<RGB_MODE_COUNT&&cf->typing<TYPING_COUNT&&cf->startup<START_COUNT&&cf->top_row<TOP_COUNT&&cf->direction<DIR_COUNT&&cf->typing_color<COLOR_COUNT&&cf->two_colors<=1&&cf->caps_hold<=100&&cf->startup_wake<=1&&cf->startup_color<STARTC_COUNT&&cf->arrows<ARROWS_COUNT,"40.000 pacchetti a caso: impostazioni sempre valide");
  { int v=1; for(int r=0;r<5;r++)for(int c=0;c<14;c++) v&=remap_allowed((uint8_t)r,(uint8_t)c,(*key_map_raw())[r][c]); T(v,"tasti personalizzati sempre validi"); remap_defaults(); }
  memset(p,0,32);p[0]=0x21;p[1]=3; via_process_packet(p); T(cf->caps_rgb[1]==255,"la spia non si puo' rendere invisibile"); memset(p,9,32);p[0]=0x21;p[1]=2; via_process_packet(p); T(p[0]==0xFF&&cf->brightness==0,"formato sconosciuto rifiutato");
  settings_defaults(); memset(mx,0,sizeof mx); run(400); boots=0; dn(1,1); T(kb(0,0x14),"mappa tasti non modificata"); up(1,1); via(0x0B,0,0,0); T(boots==0,"aggiornamento rifiutato senza tasti");
  int combos[3][2]={{3,0},{3,12},{4,12}}; int bad=0; for(int m=0;m<8;m++){ for(int i=0;i<3;i++) if(m>>i&1) mx[combos[i][0]]|=1u<<combos[i][1]; boots=0; memset(p,0,32);p[0]=0x0B; via_process_packet(p); bad|=(boots!=(m==7)); memset(mx,0,sizeof mx);} T(!bad,"accettato solo con Shift+Shift+Fn insieme"); printf("\nTOTALE: %d ok, %d errori\n",ok,ko); return ko!=0; }

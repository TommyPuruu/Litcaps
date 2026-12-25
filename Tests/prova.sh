#!/bin/bash
# Compila la logica del firmware per il Mac e simula i tasti. Non usa la tastiera.
set -euo pipefail
cd "$(dirname "$0")"; rm -rf sim; mkdir sim; cp ../Firmware/src/*.[ch] prova.c memoria.c simulatore.c sim/
python3 -I - <<'P'
import re
t=open("sim/wt59f164.h").read()
t=t.replace("(*(volatile uint32_t *)(uintptr_t)(addr))","(*(volatile uint32_t *)(host_mem + ((addr) - 0x1F0000UL)))")
t=t.replace("#define REG32","extern uint8_t host_mem[];\nvolatile uint32_t* host_tx(void); volatile uint32_t* host_cnt(void); volatile uint32_t* host_rx(void);\n#define REG32",1)
t=re.sub(r"\(\((\w+_t) \*\)(GPIO\w_BASE|0x[0-9A-F]+UL)\)",r"((\1 *)(host_mem + (\2 - 0x1F0000UL)))",t)
t=re.sub(r"__asm__ volatile\(.*?\);","",t,flags=re.S).replace("uint32_t mask) {\n    \n}","uint32_t mask) { (void)mask; }")
t=re.sub(r"(#define USB_TXDAT\s+).*",r"\1(*host_tx())",t); t=re.sub(r"(#define USB_TXCNT\s+).*",r"\1(*host_cnt())",t); t=re.sub(r"(#define USB_RXDAT\s+).*",r"\1(*host_rx())",t)
t=t.replace(" __attribute__((noreturn))","").replace("} timer_t;","} hw_timer_t;").replace("(timer_t *)","(hw_timer_t *)")
open("sim/wt59f164.h","w").write(t)
P
cd sim; F="-std=gnu11 -O1 -g -Wall -fsanitize=address,undefined"
# tre programmi indipendenti, in parallelo
( clang $F prova.c keymap.c usb.c usb_desc.c rgb.c effects.c remap.c spi_flash.c storage.c via.c -o prova && ./prova ) > prova.log 2>&1 & a=$!
( clang $F memoria.c storage.c rgb.c effects.c remap.c -o memoria && ./memoria ) > memoria.log 2>&1 & b=$!
( clang -std=gnu11 -O1 -Wall -D_FORTIFY_SOURCE=0 simulatore.c via.c storage.c rgb.c effects.c remap.c -o simulatore ) > simulatore.log 2>&1 & c=$!
e=0; wait $a || e=1; wait $b || e=1; wait $c || e=1; cat prova.log memoria.log simulatore.log; exit $e

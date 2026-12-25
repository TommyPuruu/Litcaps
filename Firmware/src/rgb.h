#ifndef RGB_H
#define RGB_H

#include <stdint.h>
#include "matrix.h"
#include "effects.h"

/* Trasmissione ai LED; i colori li calcola effects.c */
void rgb_init(void);
void rgb_task(void);
void rgb_poll(void);
void rgb_timer1_irq(void);
void rgb_play_startup(void);

#endif /* RGB_H */

#ifndef REMAP_H
#define REMAP_H

/* Tasti personalizzati: ogni tasto puo' valere come UN altro tasto, da solo o con Shift/option.
 * Niente sequenze, control o command: non ci si puo' costruire una macro. */
#include <stdint.h>
#include <stdbool.h>
#include "effects.h"

typedef uint16_t key_map_t[FX_ROWS][FX_COLS]; /* 0 = tasto normale */

key_map_t *key_map_raw(void);
void remap_defaults(void);
void remap_sanitize(void);
bool remap_allowed(uint8_t row, uint8_t col, uint16_t kc);

#endif /* REMAP_H */

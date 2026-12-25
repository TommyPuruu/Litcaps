#include "remap.h"

static key_map_t g_map;

key_map_t *key_map_raw(void) { return &g_map; }

void remap_defaults(void) {
    for (uint8_t r = 0; r < FX_ROWS; r++) for (uint8_t c = 0; c < FX_COLS; c++) g_map[r][c] = 0;
}

bool remap_allowed(uint8_t row, uint8_t col, uint16_t kc) {
    uint8_t mods = (uint8_t)(kc >> 8), key = (uint8_t)kc;
    if (kc == 0U) return true;
    if (row >= FX_ROWS || col >= FX_COLS) return false;
    if (row == 4U && col == 12U) return false;             /* Fn resta Fn */
    if ((mods & (uint8_t)~0x06U) != 0U) return false;      /* solo Shift (2) e option (4) a sinistra */
    return (key >= 0x04U && key <= 0x38U && key != 0x32U) || /* lettere, numeri, simboli, Invio, Esc, Tab, spazio */
           (key >= 0x4AU && key <= 0x52U) ||               /* Home, Pagina, cancella avanti, Fine, frecce */
           key == 0x64U;                                   /* il tasto \ */
}

void remap_sanitize(void) {
    for (uint8_t r = 0; r < FX_ROWS; r++) {
        for (uint8_t c = 0; c < FX_COLS; c++) if (!remap_allowed(r, c, g_map[r][c])) g_map[r][c] = 0;
    }
}

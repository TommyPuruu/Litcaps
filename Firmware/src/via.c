#include "wt59f164.h"
#include "usb.h"
#include "matrix.h"
#include "storage.h"
#include "rgb.h"
#include "remap.h"

/* Canale di servizio, volutamente ridotto al minimo.
 * Dal computer si puo':
 *   - leggere versione e tempo di accensione;
 *   - leggere e cambiare luci, animazioni, fila in alto e attesa del blocco maiuscole;
 *   - tenere fisso il colore di alcuni tasti;
 *   - assegnare a un tasto un altro carattere, SOLO con i due Shift premuti sulla tastiera;
 *   - chiedere l'aggiornamento, accettato SOLO con i due Shift + Fn premuti sulla tastiera.
 * Non si possono leggere i tasti premuti, creare sequenze o scorciatoie. */
enum {
    CMD_PROTOCOL   = 0x01,
    CMD_INFO       = 0x02,
    CMD_BOOTLOADER = 0x0B,
    CMD_CFG_GET    = 0x20, /* parte (0/1) -> [2..] impostazioni */
    CMD_CFG_SET    = 0x21, /* formato + parte, [2..] impostazioni -> valori accettati */
    CMD_KEYS_GET   = 0x22, /* riga, colonna, quanti (max 9) -> colori RGB */
    CMD_KEYS_SET   = 0x23, /* riga, colonna, quanti, colori RGB */
    CMD_PLAY       = 0x24, /* mostra l'animazione di avvio */
    CMD_DEFAULTS   = 0x25, /* torna alle impostazioni iniziali */
    CMD_MAP_GET    = 0x26, /* riga -> [4..] 14 tasti da 2 byte */
    CMD_MAP_SET    = 0x27, /* riga, [4..] tasti -> [2] = 1 accettato, 0 servono i due Shift */
    CMD_FIXED_GET  = 0x28, /* -> [2..] 5 righe da 2 byte, un bit per colonna */
    CMD_FIXED_SET  = 0x29, /* [2..] come sopra -> valori accettati */
    CMD_REFUSED    = 0xFF,
};
#define CFG_FORMAT 3U    /* cambia se cambia settings_t */
#define CFG_PART2  0x80U /* seconda parte: le impostazioni non entrano in un pacchetto */
#define CFG_CHUNK  (RAW_EPSIZE - 2U)

static void reply_settings(uint8_t data[RAW_EPSIZE], bool part2) {
    const uint8_t *s = (const uint8_t *)settings_raw();
    data[1] = part2 ? (CFG_FORMAT | CFG_PART2) : CFG_FORMAT;
    if (part2) memcpy(&data[2], s + CFG_CHUNK, sizeof(settings_t) - CFG_CHUNK);
    else memcpy(&data[2], s, CFG_CHUNK);
}

static bool both_shifts_held(void) { return (matrix_get_row(3) & 0x1001U) == 0x1001U; }

/* Togliere una personalizzazione e' sempre permesso; metterne una nuova richiede i due Shift */
static bool set_map_row(uint8_t row, const uint8_t in[]) {
    uint16_t *map = (*key_map_raw())[row];
    bool adds = false;
    for (uint8_t c = 0; c < MATRIX_COLS; c++) {
        uint16_t kc = (uint16_t)(in[c * 2U] | (in[c * 2U + 1U] << 8));
        if (kc != 0U && kc != map[c]) adds = true;
    }
    if (adds && !both_shifts_held()) return false;
    for (uint8_t c = 0; c < MATRIX_COLS; c++) map[c] = (uint16_t)(in[c * 2U] | (in[c * 2U + 1U] << 8));
    remap_sanitize();
    storage_mark_dirty();
    return true;
}

static bool unlock_keys_held(void) {
    return (matrix_get_row(3) & (1U << 0))  != 0 && /* Shift sinistro */
           (matrix_get_row(3) & (1U << 12)) != 0 && /* Shift destro */
           (matrix_get_row(4) & (1U << 12)) != 0;   /* Fn */
}

void via_process_packet(uint8_t data[RAW_EPSIZE]) {
    uint8_t cmd = data[0];
    uint8_t arg = data[1];
    uint8_t in[RAW_EPSIZE];
    memcpy(in, data, RAW_EPSIZE);
    for (uint8_t i = 0; i < RAW_EPSIZE; i++) data[i] = 0;
    data[0] = cmd;

    if (cmd == CMD_PROTOCOL) {
        data[2] = 0x0C;
    } else if (cmd == CMD_INFO && arg == 0x01) {
        uint32_t up = timer_read_ms();
        data[1] = arg;
        data[2] = (uint8_t)(up >> 24);
        data[3] = (uint8_t)(up >> 16);
        data[4] = (uint8_t)(up >> 8);
        data[5] = (uint8_t)up;
    } else if (cmd == CMD_INFO && arg == 0x04) {
        data[1] = arg;
        data[4] = 4; /* versione 4.4 */
        data[5] = 4;
    } else if (cmd == CMD_BOOTLOADER) {
        if (unlock_keys_held()) {
            storage_flush_if_dirty();
            reboot_to_cdboot();
        }
        /* data[1] = 0: rifiutato, tasti non premuti */
    } else if (cmd == CMD_CFG_GET) {
        reply_settings(data, arg == 1U);
    } else if (cmd == CMD_CFG_SET && (arg & (uint8_t)~CFG_PART2) == CFG_FORMAT) {
        bool part2 = (arg & CFG_PART2) != 0;
        uint8_t *s = (uint8_t *)settings_raw();
        if (part2) memcpy(s + CFG_CHUNK, &in[2], sizeof(settings_t) - CFG_CHUNK);
        else memcpy(s, &in[2], CFG_CHUNK);
        settings_sanitize();
        storage_mark_dirty();
        reply_settings(data, part2);
    } else if ((cmd == CMD_KEYS_GET || cmd == CMD_KEYS_SET) && in[1] < MATRIX_ROWS &&
               in[2] < MATRIX_COLS && in[3] >= 1U && in[3] <= 9U && in[2] + in[3] <= MATRIX_COLS) {
        uint8_t *c = (*key_colors_raw())[in[1]][in[2]];
        if (cmd == CMD_KEYS_SET) {
            memcpy(c, &in[4], in[3] * 3U);
            storage_mark_dirty();
        }
        data[1] = in[1]; data[2] = in[2]; data[3] = in[3];
        memcpy(&data[4], c, in[3] * 3U);
    } else if ((cmd == CMD_MAP_GET || cmd == CMD_MAP_SET) && arg < MATRIX_ROWS) {
        if (cmd == CMD_MAP_SET) data[2] = set_map_row(arg, &in[4]) ? 1U : 0U;
        data[1] = arg;
        memcpy(&data[4], (*key_map_raw())[arg], sizeof(uint16_t) * MATRIX_COLS);
    } else if (cmd == CMD_FIXED_GET || cmd == CMD_FIXED_SET) {
        if (cmd == CMD_FIXED_SET) {
            memcpy(*key_fixed_raw(), &in[2], sizeof(key_fixed_t));
            settings_sanitize();
            storage_mark_dirty();
        }
        memcpy(&data[2], *key_fixed_raw(), sizeof(key_fixed_t));
    } else if (cmd == CMD_PLAY) {
        rgb_play_startup();
    } else if (cmd == CMD_DEFAULTS) {
        settings_defaults();
        remap_defaults();
        storage_mark_dirty();
        reply_settings(data, false);
    } else {
        data[0] = CMD_REFUSED;
    }
}

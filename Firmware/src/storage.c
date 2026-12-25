#include "wt59f164.h"
#include "storage.h"
#include "spi_flash.h"
#include "rgb.h"
#include "remap.h"

#define STORAGE_MAGIC   0x534B3631UL /* "SK61" */
#define STORAGE_VERSION 0x4D06U /* luci e poche opzioni: mai tasti premuti o macro */
#define STORAGE_V43     0x4D05U /* 4.2 e 4.3: uguale, senza i tasti a colore fisso in fondo */
#define STORAGE_V41     0x4D04U /* 4.1: 29 impostazioni, poi i colori */
#define STORAGE_V40     0x4D03U /* 4.0: 14 impostazioni, poi i colori */
#define STORAGE_V37     0x4D02U /* formato della versione 3.7 */
#define SAVE_DEBOUNCE_MS 1500UL

typedef struct {
    uint32_t magic;
    uint16_t version;
    uint16_t crc16;
    settings_t   cfg;
    key_colors_t keys;
    key_map_t    map;
    key_fixed_t  fixed;
} sk61_nv_t;

static sk61_nv_t g_nv_scratch;
static bool      g_dirty = false;
static uint32_t  g_dirty_since_ms = 0;

static uint16_t calc_crc16(const uint8_t *data, uint32_t len) {
    uint16_t crc = 0xFFFFU;
    for (uint32_t i = 0; i < len; i++) {
        crc ^= (uint16_t)data[i] << 8;
        for (uint8_t b = 0; b < 8; b++) {
            crc = (crc & 0x8000U) ? (uint16_t)((crc << 1) ^ 0x1021U) : (uint16_t)(crc << 1);
        }
    }
    return crc;
}

static bool crc_ok(void *p, uint32_t len) {
    sk61_nv_t *h = (sk61_nv_t *)p;
    uint16_t stored = h->crc16;
    h->crc16 = 0;
    return calc_crc16((const uint8_t *)p, len) == stored;
}

void storage_load(void) {
    spi_flash_read(STORAGE_SPI1_ADDR, (uint8_t *)&g_nv_scratch, sizeof(g_nv_scratch));
    if (g_nv_scratch.magic != STORAGE_MAGIC) return;
    bool same = g_nv_scratch.version == STORAGE_VERSION && crc_ok(&g_nv_scratch, sizeof(g_nv_scratch));
    if (same || (g_nv_scratch.version == STORAGE_V43 && crc_ok(&g_nv_scratch, 392U))) {
        if (same) memcpy(key_fixed_raw(), g_nv_scratch.fixed, sizeof(g_nv_scratch.fixed));
        memcpy(settings_raw(), &g_nv_scratch.cfg, sizeof(g_nv_scratch.cfg));
        memcpy(key_colors_raw(), g_nv_scratch.keys, sizeof(g_nv_scratch.keys));
        memcpy(key_map_raw(), g_nv_scratch.map, sizeof(g_nv_scratch.map));
        settings_sanitize();
        remap_sanitize();
    } else if (g_nv_scratch.version == STORAGE_V41 && crc_ok(&g_nv_scratch, 248U)) {
        const uint8_t *old = (const uint8_t *)&g_nv_scratch.cfg;
        settings_t *s = settings_raw();
        memcpy(s, old, 29U);
        memcpy(key_colors_raw(), old + 29, sizeof(key_colors_t));
        memcpy(s->startup_rgb, s->typing_rgb, 3U); /* prima la lama usava quel colore */
        s->startup_color = (s->startup == START_WIPE) ? STARTC_CUSTOM : STARTC_NONE;
        settings_sanitize();
    } else if (g_nv_scratch.version == STORAGE_V40 && crc_ok(&g_nv_scratch, 232U)) {
        const uint8_t *old = (const uint8_t *)&g_nv_scratch.cfg;
        memcpy(settings_raw(), old, 14U);
        memcpy(key_colors_raw(), old + 14, sizeof(key_colors_t));
        settings_raw()->fx_brightness = old[1]; /* prima era la stessa */
        if (old[3] == 3U) { settings_raw()->typing = TYPING_GLOW; settings_raw()->typing_color = COLOR_RANDOM; }
        if (old[3] == 4U) settings_raw()->typing = TYPING_DARK;
        settings_sanitize();
    } else if (g_nv_scratch.version == STORAGE_V37 && crc_ok(&g_nv_scratch, 16U)) {
        /* Dalla 3.7 si conservano luci accese/spente e luminosita' */
        const uint8_t *old = (const uint8_t *)&g_nv_scratch.cfg;
        settings_raw()->mode = (old[0] == 0U) ? RGB_OFF : RGB_KEYS;
        settings_raw()->brightness = old[1];
    }
}

void storage_mark_dirty(void) {
    g_dirty = true;
    g_dirty_since_ms = timer_read_ms();
}

void storage_save_now(void) {
    g_dirty = false;
    memset(&g_nv_scratch, 0, sizeof(g_nv_scratch));
    g_nv_scratch.magic           = STORAGE_MAGIC;
    g_nv_scratch.version         = STORAGE_VERSION;
    memcpy(&g_nv_scratch.cfg, settings_raw(), sizeof(g_nv_scratch.cfg));
    memcpy(g_nv_scratch.keys, key_colors_raw(), sizeof(g_nv_scratch.keys));
    memcpy(g_nv_scratch.map, key_map_raw(), sizeof(g_nv_scratch.map));
    memcpy(g_nv_scratch.fixed, key_fixed_raw(), sizeof(g_nv_scratch.fixed));
    g_nv_scratch.crc16 = 0;
    g_nv_scratch.crc16 = calc_crc16((const uint8_t *)&g_nv_scratch, sizeof(g_nv_scratch));

    spi_flash_erase_4k(STORAGE_SPI1_ADDR);
    const uint8_t *p = (const uint8_t *)&g_nv_scratch;
    uint32_t rem = sizeof(g_nv_scratch);
    uint32_t addr = STORAGE_SPI1_ADDR;
    while (rem > 0) {
        uint32_t n = (rem > 256UL) ? 256UL : rem;
        spi_flash_program_page(addr, p, n);
        addr += n;
        p    += n;
        rem  -= n;
    }
}

void storage_flush_if_dirty(void) {
    if (g_dirty) {
        storage_save_now();
    }
}

void storage_task(void) {
    if (g_dirty && (uint32_t)(timer_read_ms() - g_dirty_since_ms) >= SAVE_DEBOUNCE_MS) {
        storage_save_now();
    }
}

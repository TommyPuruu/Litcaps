#include "wt59f164.h"
#include "keymap.h"
#include "matrix.h"
#include "usb.h"
#include "rgb.h"
#include "remap.h"
#include "storage.h"

/* SK61 come tastiera Mac italiana (il layout "Italiano" lo applica macOS).
 *  - Fila in basso nelle posizioni del Mac: control, option, command, spazio, command, option, control.
 *  - Fn + numeri = icone della fila in alto del Mac; Fn + Ctrl sinistro + numeri = F1..F12.
 *  - Fn + Esc = \ |     Fn + Z = < >     Fn da solo = tasto Globo.
 *  - Shift sinistro + Shift destro + Esc per 3 secondi = toglie i tasti personalizzati.
 *  - Esc tenuto premuto mentre si collega il cavo = CDBoot (recupero). */
static const uint16_t g_keymap[KEYMAP_LAYERS][MATRIX_ROWS][MATRIX_COLS] = {
    [0] = {
        { KC_ESC  , KC_1    , KC_2    , KC_3    , KC_4    , KC_5    , KC_6    , KC_7    , KC_8    , KC_9    , KC_0    , KC_MINS , KC_EQL  , KC_BSPC },
        { KC_TAB  , KC_Q    , KC_W    , KC_E    , KC_R    , KC_T    , KC_Y    , KC_U    , KC_I    , KC_O    , KC_P    , KC_LBRC , KC_RBRC , KC_BSLS },
        { KC_CAPS , KC_A    , KC_S    , KC_D    , KC_F    , KC_G    , KC_H    , KC_J    , KC_K    , KC_L    , KC_SCLN , KC_QUOT , KC_ENT  , KC_NO },
        { KC_LSFT , KC_Z    , KC_X    , KC_C    , KC_V    , KC_B    , KC_N    , KC_M    , KC_COMM , KC_DOT  , KC_SLSH , KC_NO   , KC_RSFT , KC_NO },
        { KC_LCTL , KC_LALT , KC_LGUI , KC_NO   , KC_NO   , KC_SPC  , KC_NO   , KC_NO   , KC_NO   , KC_RGUI , KC_RALT , KC_RCTL , MAC_FN  , KC_NO },
    },
    [1] = {
        { KC_NUBS , KC_BRID , KC_BRIU , KC_MCTL , KC_WSCH , MAC_DICT, MAC_DND , KC_MPRV , KC_MPLY , KC_MNXT , KC_MUTE , KC_VOLD , KC_VOLU , KC_DEL },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , MAC_SHOT, KC_NO   , KC_NO   , KC_TRNS , KC_TRNS , KC_TRNS , KC_DEL },
        { KC_TRNS , KC_MPLY , KC_MPRV , KC_MNXT , KC_MUTE , KC_VOLD , KC_VOLU , KC_NO   , KC_HOME , KC_PGUP , KC_TRNS , KC_TRNS , KC_PENT , KC_NO },
        { KC_TRNS , KC_GRV  , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_DEL  , KC_END  , KC_PGDN , KC_UP   , KC_NO   , KC_TRNS , KC_NO },
        { MO(2)   , KC_TRNS , KC_TRNS , KC_NO   , KC_NO   , KC_TRNS , KC_NO   , KC_NO   , KC_NO   , KC_LEFT , KC_DOWN , KC_RGHT , KC_TRNS , KC_NO },
    },
    [2] = {
        { KC_TRNS , KC_F1   , KC_F2   , KC_F3   , KC_F4   , KC_F5   , KC_F6   , KC_F7   , KC_F8   , KC_F9   , KC_F10  , KC_F11  , KC_F12  , KC_TRNS },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_NO },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_NO   , KC_TRNS , KC_NO },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_NO   , KC_NO   , KC_TRNS , KC_NO   , KC_NO   , KC_NO   , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_NO },
    },
    [3] = {
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_NO },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_NO   , KC_TRNS , KC_NO },
        { KC_TRNS , KC_TRNS , KC_TRNS , KC_NO   , KC_NO   , KC_TRNS , KC_NO   , KC_NO   , KC_NO   , KC_TRNS , KC_TRNS , KC_TRNS , KC_TRNS , KC_NO },
    },
};

#define TAPPING_TERM_MS 200U
/* Blocco maiuscole: si attiva solo tenendo il tasto, si disattiva subito.
 * macOS aggiunge i suoi 75 ms (IOHIDKeyboardFilter) all'attesa scelta nelle impostazioni. */
#define CAPS_HOLD_MS    ((uint32_t)settings_raw()->caps_hold * 5U)

/* Per-key state to bind releases to press-time resolved actions & track Tap-Hold */
enum {
    KS_UP = 0,
    KS_DOWN_RESOLVED = 1,
    KS_TAPHOLD_PENDING = 2,
    KS_TAPHOLD_HELD = 3,
    KS_CAPS_PENDING = 4,
};

typedef struct {
    uint8_t  state;
    uint16_t kc;          /* Press-time keycode (or tap-hold original keycode) */
    uint32_t press_ms;
} key_state_t;

static key_state_t g_ks[MATRIX_ROWS][MATRIX_COLS];
static uint16_t g_prev_matrix[MATRIX_ROWS];
static uint8_t  g_toggled_layers = 0;   /* Bitmask of TG() layers */
static uint8_t  g_momentary_layers = 0; /* Bitmask of active MO() / held LT() layers */

/* Active HID state */
static uint8_t  g_kbd_report[8];
static uint8_t  g_last_kbd_report[8];
static uint16_t g_consumer_usage = 0;
static uint16_t g_last_consumer_usage = 0;
static bool     g_dnd = false;
static bool     g_last_dnd = false;

/* Pending synthetic tap pulse (for tap-hold released before tapping term) */
static uint8_t  g_tap_kc = 0;
static uint32_t g_tap_until_ms = 0;

static bool modifier_held(void) {
    for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
        for (uint8_t c = 0; c < MATRIX_COLS; c++) {
            if (g_ks[r][c].state == KS_DOWN_RESOLVED && g_ks[r][c].kc >= KC_LCTL && g_ks[r][c].kc <= KC_RGUI) return true;
        }
    }
    return false;
}

/* Tasto senza Fn: quello personalizzato, se c'e' */
static uint16_t base_keycode(uint8_t row, uint8_t col) {
    uint16_t custom = (*key_map_raw())[row][col];
    return custom ? custom : g_keymap[0][row][col];
}

/* Freccia assegnata a questo tasto, 0 se nessuna */
static uint16_t arrow_keycode(uint8_t row, uint8_t col) {
    uint8_t a = settings_raw()->arrows;
    if (a == ARROWS_OFF) return 0;
    if (row == 4 && col == 9)  return KC_LEFT;
    if (row == 4 && col == 10) return KC_DOWN;
    if (row == 4 && col == 11) return KC_RGHT;
    if (row == 3 && col == ((a == ARROWS_SHIFT) ? 12U : 10U)) return KC_UP;
    return 0;
}

static uint16_t resolve_keycode(uint8_t row, uint8_t col) {
    uint8_t active = (uint8_t)(g_toggled_layers | g_momentary_layers);
    /* Frecce senza Fn: con Fn torna il tasto originale */
    uint16_t arrow = arrow_keycode(row, col);
    if (arrow && (active & ~2U) == 0) return (active & 2U) ? base_keycode(row, col) : arrow;
    /* Fila in alto invertita: funzioni senza Fn, numeri con Fn. Fn+Ctrl resta F1..F12.
     * Con TOP_SWAP, Shift, control, option e command danno sempre numeri e simboli (! " @ ...). */
    uint8_t top = settings_raw()->top_row;
    if (top != TOP_NORMAL && row == 0 && col >= 1 && col <= 12 && (active & ~3U) == 0) {
        bool fn = (active & 2U) != 0;
        if (fn || (top == TOP_SWAP && modifier_held())) return base_keycode(row, col);
        return g_keymap[1][row][col];
    }
    for (int l = KEYMAP_LAYERS - 1; l >= 0; l--) {
        if (l == 0 || (active & (1U << l))) {
            uint16_t kc = (l == 0) ? base_keycode(row, col) : g_keymap[l][row][col];
            if (kc != KC_TRNS) return kc;
        }
    }
    return KC_NO;
}

static uint16_t consumer_usage_for_kc(uint16_t kc) {
    switch (kc) {
        case KC_MUTE: return 0x00E2; /* Audio Mute */
        case KC_VOLU: return 0x00E9; /* Audio Vol Up */
        case KC_VOLD: return 0x00EA; /* Audio Vol Down */
        case KC_MNXT: return 0x00B5; /* Scan Next Track */
        case KC_MPRV: return 0x00B6; /* Scan Previous Track */
        case KC_MSTP: return 0x00B7; /* Stop */
        case KC_MPLY: return 0x00CD; /* Play/Pause */
        case KC_MSEL: return 0x0183; /* AL Consumer Control Config (Media Player) */
        case KC_EJCT: return 0x00B8; /* Eject */
        case KC_MAIL: return 0x018A; /* AL Email Reader */
        case KC_CALC: return 0x0192; /* AL Calculator */
        case KC_MYCM: return 0x0194; /* AL Local Machine Browser */
        case KC_WSCH: return 0x0221; /* AC Search */
        case KC_WHOM: return 0x0223; /* AC Home */
        case KC_WBAK: return 0x0224; /* AC Back */
        case KC_WFWD: return 0x0225; /* AC Forward */
        case KC_WSTP: return 0x0226; /* AC Stop */
        case KC_WREF: return 0x0227; /* AC Refresh */
        case KC_WFAV: return 0x022A; /* AC Bookmarks */
        case KC_MFFD: return 0x00B3; /* Fast Forward */
        case KC_MRWD: return 0x00B4; /* Rewind */
        case KC_BRIU: return 0x006F; /* Display Brightness Increment */
        case KC_BRID: return 0x0070; /* Display Brightness Decrement */
        case KC_MCTL: return 0x029F; /* AC Desktop Show All Windows */
        case KC_LPAD: return 0x02A2; /* AC Desktop Show All Applications */
        case MAC_DICT: return 0x00CF; /* Voice Command */
        default:      return 0;
    }
}

static bool is_taphold(uint16_t kc) {
    return (kc >= QK_MOD_TAP && kc <= QK_MOD_TAP_MAX) ||
           (kc >= QK_LAYER_TAP && kc <= QK_LAYER_TAP_MAX);
}

static uint8_t mod_bits_from_qmk5(uint8_t mod5) {
    /* QMK 5-bit mod encoding: bit4=right-hand, bits3..0=GUI,ALT,SFT,CTL */
    uint8_t low4 = mod5 & 0x0FU;
    return (mod5 & 0x10U) ? (uint8_t)(low4 << 4) : low4;
}

static void activate_taphold_as_hold(key_state_t *ks) {
    ks->state = KS_TAPHOLD_HELD;
    if (ks->kc >= QK_LAYER_TAP && ks->kc <= QK_LAYER_TAP_MAX) {
        uint8_t layer = (uint8_t)((ks->kc >> 8) & 0x0FU);
        if (layer < KEYMAP_LAYERS) g_momentary_layers |= (uint8_t)(1U << layer);
    }
}

static void promote_all_pending_tapholds(void) {
    /* Permissive hold / hold-on-other-key: if another key is pressed while a
     * tap-hold key is pending, immediately commit the tap-hold as HOLD first! */
    for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
        for (uint8_t c = 0; c < MATRIX_COLS; c++) {
            if (g_ks[r][c].state == KS_TAPHOLD_PENDING) {
                activate_taphold_as_hold(&g_ks[r][c]);
            }
        }
    }
}

/* Un tasto con Shift/option incorporati (@, #, {...) vale finche' non se ne preme un altro:
 * scrivendo veloce, la lettera dopo non deve ereditarne Shift o option. */
static void release_combos(void) {
    for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
        for (uint8_t c = 0; c < MATRIX_COLS; c++) {
            key_state_t *ks = &g_ks[r][c];
            if (ks->state == KS_DOWN_RESOLVED && ks->kc >= QK_MODS_MIN && ks->kc <= QK_MODS_MAX) ks->kc = KC_NO;
        }
    }
}

/* Uscita di sicurezza se i tasti personalizzati rendono scomodo scrivere */
static void check_remap_reset(uint32_t now) {
    static uint32_t since = 0;
    static bool held = false;
    bool combo = (matrix_get_row(3) & 0x1001U) == 0x1001U && (matrix_get_row(0) & 1U) != 0;
    if (!combo) { held = false; return; }
    if (!held) { held = true; since = now; }
    else if (since != 0 && (uint32_t)(now - since) >= 3000U) {
        since = 0; /* una volta sola per pressione */
        remap_defaults();
        storage_mark_dirty();
    }
}

static void rebuild_reports(uint32_t now_ms) {
    uint8_t mods = 0;
    uint8_t keys[6] = { 0 };
    uint8_t kcnt = 0;
    uint16_t cons = 0;
    uint8_t mom_layers = 0;
    bool dnd = false;

    for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
        for (uint8_t c = 0; c < MATRIX_COLS; c++) {
            key_state_t *ks = &g_ks[r][c];
            if (ks->state == KS_UP || ks->state == KS_TAPHOLD_PENDING ||
                ks->state == KS_CAPS_PENDING) continue;

            uint16_t kc = ks->kc;
            if (ks->state == KS_TAPHOLD_HELD) {
                if (kc >= QK_MOD_TAP && kc <= QK_MOD_TAP_MAX) {
                    mods |= mod_bits_from_qmk5((uint8_t)((kc >> 8) & 0x1FU));
                } else if (kc >= QK_LAYER_TAP && kc <= QK_LAYER_TAP_MAX) {
                    uint8_t layer = (uint8_t)((kc >> 8) & 0x0FU);
                    if (layer < KEYMAP_LAYERS) mom_layers |= (uint8_t)(1U << layer);
                }
                continue;
            }

            if (kc >= QK_MOMENTARY && kc < (QK_MOMENTARY + KEYMAP_LAYERS)) {
                mom_layers |= (uint8_t)(1U << (kc - QK_MOMENTARY));
            } else if (kc >= QK_MODS_MIN && kc <= QK_MODS_MAX) {
                mods |= mod_bits_from_qmk5((uint8_t)((kc >> 8) & 0x1FU));
                uint8_t base = (uint8_t)(kc & 0xFFU);
                if (base >= 0x04 && base <= 0xE7 && kcnt < 6) keys[kcnt++] = base;
            } else if (kc >= KC_LCTL && kc <= KC_RGUI) {
                mods |= (uint8_t)(1U << (kc - KC_LCTL));
            } else if (kc == MAC_DND) {
                dnd = true;
            } else if ((kc >= KC_MUTE && kc <= KC_LPAD) || kc == MAC_DICT) {
                cons = consumer_usage_for_kc(kc);
            } else if (kc >= 0x0004 && kc <= 0x00E7) {
                if (kcnt < 6) keys[kcnt++] = (uint8_t)kc;
            }
        }
    }

    if (g_tap_kc != 0) {
        if ((int32_t)(g_tap_until_ms - now_ms) > 0) {
            if (g_tap_kc == KC_GLOBE_TAP) cons = 0x029D; /* Globo */
            else if (kcnt < 6) keys[kcnt++] = g_tap_kc;
        } else {
            g_tap_kc = 0;
        }
    }

    g_momentary_layers = mom_layers;
    g_kbd_report[0] = mods;
    g_kbd_report[1] = 0;
    for (uint8_t i = 0; i < 6; i++) g_kbd_report[2 + i] = keys[i];
    g_consumer_usage = cons;
    g_dnd = dnd;
}

void keymap_init(void) {
    for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
        g_prev_matrix[r] = 0;
        for (uint8_t c = 0; c < MATRIX_COLS; c++) {
            g_ks[r][c].state = KS_UP;
            g_ks[r][c].kc = KC_NO;
            g_ks[r][c].press_ms = 0;
        }
    }
    for (uint8_t i = 0; i < 8; i++) {
        g_kbd_report[i] = 0;
        g_last_kbd_report[i] = 0;
    }
}

void keymap_task(bool matrix_changed) {
    uint32_t now = timer_read_ms();
    bool dirty = false;
    check_remap_reset(now);

    /* 1. Check elapsed tapping term on any pending tap-hold keys */
    for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
        for (uint8_t c = 0; c < MATRIX_COLS; c++) {
            key_state_t *ks = &g_ks[r][c];
            if (ks->state == KS_TAPHOLD_PENDING &&
                (uint32_t)(now - ks->press_ms) >= TAPPING_TERM_MS) {
                activate_taphold_as_hold(ks);
                dirty = true;
            } else if (ks->state == KS_CAPS_PENDING &&
                       (uint32_t)(now - ks->press_ms) >= CAPS_HOLD_MS) {
                ks->state = KS_DOWN_RESOLVED;
                dirty = true;
            }
        }
    }

    /* 2. Process matrix edges */
    if (matrix_changed) {
        for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
            uint16_t cur = matrix_get_row(r);
            uint16_t diff = cur ^ g_prev_matrix[r];
            if (!diff) continue;
            g_prev_matrix[r] = cur;

            for (uint8_t c = 0; c < MATRIX_COLS; c++) {
                uint16_t bit = (uint16_t)(1U << c);
                if (!(diff & bit)) continue;

                key_state_t *ks = &g_ks[r][c];
                if (cur & bit) {
                    /* Key pressed: first promote any pending tap-holds (permissive hold) */
                    promote_all_pending_tapholds();
                    usb_remote_wakeup(); /* sveglia il Mac se e' in stop */
                    fx_press(r, c);
                    uint16_t kc = resolve_keycode(r, c);
                    if (kc < KC_LCTL || kc > KC_RGUI) release_combos();
                    if (kc == QK_BOOT) {
                        reboot_to_cdboot();
                    } else if (kc >= QK_TOGGLE_LAYER && kc < (QK_TOGGLE_LAYER + KEYMAP_LAYERS)) {
                        g_toggled_layers ^= (uint8_t)(1U << (kc - QK_TOGGLE_LAYER));
                        ks->state = KS_DOWN_RESOLVED;
                        ks->kc = KC_NO;
                    } else if (kc == KC_CAPS && (usb_get_kbd_leds() & 0x02U) == 0) {
                        ks->state = KS_CAPS_PENDING; /* spento: aspetta la pressione lunga */
                        ks->kc = kc;
                        ks->press_ms = now;
                    } else if (is_taphold(kc)) {
                        ks->state = KS_TAPHOLD_PENDING;
                        ks->kc = kc;
                        ks->press_ms = now;
                    } else {
                        ks->state = KS_DOWN_RESOLVED;
                        ks->kc = kc;
                    }
                    dirty = true;
                } else {
                    /* Key released */
                    if (ks->state == KS_TAPHOLD_PENDING) {
                        /* Released before tapping term -> emit tap keycode for 20ms */
                        g_tap_kc = (uint8_t)(ks->kc & 0xFFU);
                        g_tap_until_ms = now + 20U;
                    }
                    ks->state = KS_UP;
                    ks->kc = KC_NO;
                    dirty = true;
                }
            }
        }
    }

    if (g_tap_kc != 0 && (int32_t)(g_tap_until_ms - now) <= 0) {
        dirty = true;
    }

    if (dirty) {
        rebuild_reports(now);
    }

    /* 3. Push USB HID reports whenever state differs */
    if (usb_is_configured()) {
        bool kbd_diff = false;
        for (uint8_t i = 0; i < 8; i++) {
            if (g_kbd_report[i] != g_last_kbd_report[i]) { kbd_diff = true; break; }
        }
        if (kbd_diff && usb_send_keyboard(g_kbd_report)) {
            for (uint8_t i = 0; i < 8; i++) g_last_kbd_report[i] = g_kbd_report[i];
        }
        if (g_consumer_usage != g_last_consumer_usage &&
            usb_send_consumer(g_consumer_usage)) {
            g_last_consumer_usage = g_consumer_usage;
        }
        if (g_dnd != g_last_dnd && usb_send_system_dnd(g_dnd)) {
            g_last_dnd = g_dnd;
        }
    }
}

#include "effects.h"

/* Centro di ogni LED in sedicesimi di tasto, e angolo attorno al centro (256 = un giro) */
static const uint8_t g_x[FX_ROWS][16] = {
    {   0,   8,  24,  40,  56,  72,  88, 104, 120, 136, 152, 168, 184, 200, 224,   0 },
    {   0,  12,  32,  48,  64,  80,  96, 112, 128, 144, 160, 176, 192, 208, 228,   0 },
    {   0,  14,  36,  52,  68,  84, 100, 116, 132, 148, 164, 180, 196, 222,   0,   0 },
    {   0,  18,  44,  60,  76,  92, 108, 124, 140, 156, 172, 188,   0, 218,   0,   0 },
    {   0,  10,  30,  50,  77,   0, 110,   0, 143,   0, 170, 190, 210, 230,   0,   0 }
};
static const uint8_t g_angle[FX_ROWS][16] = {
    { 148, 149, 152, 155, 160, 166, 173, 182, 192, 202, 211, 218, 224, 229, 234, 148 },
    { 139, 140, 142, 145, 149, 155, 166, 182, 202, 218, 229, 235, 239, 242, 244, 139 },
    { 128, 128, 128, 128, 128, 128, 128, 128,   0,   0,   0,   0,   0,   0, 128, 128 },
    { 117, 116, 112, 108, 102,  93,  79,  59,  41,  30,  22,  18, 117,  13, 117, 117 },
    { 108, 107, 103,  98,  88, 108,  70, 108,  50, 108,  37,  30,  25,  21, 108, 108 }
};

uint16_t fx_fb[FX_ROWS][16][3];
static settings_t   g_cfg;
static key_colors_t g_keys;
static key_fixed_t  g_fixed;

/* Effetti di scrittura */
static uint16_t g_rows[FX_ROWS];
static uint8_t  g_heat[FX_ROWS][FX_COLS];  /* luce del singolo tasto */
static uint8_t  g_usage[FX_ROWS][FX_COLS]; /* mappa di calore: solo in memoria, mai leggibile dal computer */
static uint8_t  g_hue[FX_ROWS][FX_COLS];
static uint8_t  g_next_hue = 0;
#define PRESSES 6
typedef struct { uint8_t row, col, x, y, hue, life; uint16_t age; } press_t;
static press_t  g_press[PRESSES]; /* life 0 = libero */
static uint8_t  g_next_press = 0;
static uint8_t  g_usage_tick = 0;
static uint16_t g_edge_inv = 0;   /* 65280 / spessore */
static uint8_t  g_edge = 1;

/* Luce di fondo */
static uint32_t g_ph = 0;
static uint32_t g_rng = 0x2545F491UL;
static uint8_t  g_fire[FX_ROWS][16];
static int32_t  g_moon_x, g_moon_y; /* centro della luna, in 1/256 di tasto */

/* Equalizzatore */
static uint8_t  g_eq_target[EQ_BANDS], g_eq_level[EQ_BANDS];
static uint16_t g_eq_beat = 0;

/* Cerchi: tre gocce che cadono a caso */
#define RINGS 3
typedef struct { uint8_t x, y, hue; uint16_t age; } ring_t;
static ring_t g_ring[RINGS] = { { 60, 24, 0, 0 }, { 180, 56, 90, 21000 }, { 120, 40, 170, 42000 } };

/* Avvio: aspetta che il Mac riconosca la tastiera (o 2 s) */
enum { ANIM_WAITING, ANIM_RUNNING, ANIM_DONE };
#define ANIM_END 320U
static uint8_t  g_anim = ANIM_WAITING;
static bool     g_anim_timed = false;
static uint32_t g_anim_ms = 0;
static uint16_t g_p = ANIM_END;
static bool     g_was_asleep = false;

settings_t   *settings_raw(void)   { return &g_cfg; }
key_colors_t *key_colors_raw(void) { return &g_keys; }
key_fixed_t  *key_fixed_raw(void)  { return &g_fixed; }

/* ---- Utilita' ---- */
static uint8_t scale8(uint8_t v, uint8_t k) { return (uint8_t)(((uint16_t)v * (k + 1U)) >> 8); }
static uint8_t absdiff(uint8_t a, uint8_t b) { return (a > b) ? (uint8_t)(a - b) : (uint8_t)(b - a); }
static uint8_t clamp8(uint32_t v) { return (v > 255U) ? 255U : (uint8_t)v; }
static uint8_t rnd8(void) {
    g_rng ^= g_rng << 13; g_rng ^= g_rng >> 17; g_rng ^= g_rng << 5;
    return (uint8_t)(g_rng >> 11);
}
/* Onda morbida 0..253..0 */
static uint8_t wave8(uint8_t t) {
    uint32_t v = (t < 128U) ? t * 2U : (255U - t) * 2U;
    return (uint8_t)((v * v * (765U - 2U * v)) >> 16);
}
/* La stessa onda, 0..65023, abbastanza fine per movimenti lenti senza scatti */
static uint32_t wave16(uint16_t t) {
    uint32_t f = t & 255U;
    return wave8((uint8_t)(t >> 8)) * (256U - f) + wave8((uint8_t)((t >> 8) + 1U)) * f;
}
/* Angolo di un punto, 256 = un giro: approssimato, ma senza salti */
static uint8_t angle8(int16_t dx, int16_t dy) {
    uint16_t ax = (uint16_t)((dx < 0) ? -dx : dx), ay = (uint16_t)((dy < 0) ? -dy : dy);
    if (!ax && !ay) return 0;
    uint8_t a = (ax >= ay) ? (uint8_t)(ay * 32U / ax) : (uint8_t)(64U - ax * 32U / ay);
    if (dx < 0) a = (uint8_t)(128U - a);
    return (dy < 0) ? (uint8_t)(0U - a) : a;
}
static uint8_t dist(uint8_t dx, uint8_t dy) {
    return clamp8((dx > dy) ? (uint32_t)dx + dy / 2U : (uint32_t)dy + dx / 2U);
}
void fx_hsv(uint8_t h, uint8_t s, uint8_t v, uint8_t c[3]) {
    uint8_t region = (uint8_t)(h / 43U);
    uint8_t rem    = (uint8_t)((h - region * 43U) * 6U);
    uint8_t p = scale8(v, (uint8_t)(255U - s));
    uint8_t q = scale8(v, (uint8_t)(255U - scale8(s, rem)));
    uint8_t t = scale8(v, (uint8_t)(255U - scale8(s, (uint8_t)(255U - rem))));
    switch (region) {
        case 0:  c[0] = v; c[1] = t; c[2] = p; break;
        case 1:  c[0] = q; c[1] = v; c[2] = p; break;
        case 2:  c[0] = p; c[1] = v; c[2] = t; break;
        case 3:  c[0] = p; c[1] = q; c[2] = v; break;
        case 4:  c[0] = t; c[1] = p; c[2] = v; break;
        default: c[0] = v; c[1] = p; c[2] = q; break;
    }
}
/* Sfuma a -> b a 8 bit */
static void mix(uint8_t out[3], const uint8_t a[3], const uint8_t b[3], uint8_t k) {
    uint16_t w = (uint16_t)(k + (k >> 7));
    for (uint8_t i = 0; i < 3; i++) out[i] = (uint8_t)((a[i] * (256U - w) + b[i] * w) >> 8);
}
static uint8_t max3(const uint8_t c[3]) { uint8_t m = (c[0] > c[1]) ? c[0] : c[1]; return (m > c[2]) ? m : c[2]; }
static uint8_t min3(const uint8_t c[3]) { uint8_t m = (c[0] < c[1]) ? c[0] : c[1]; return (m < c[2]) ? m : c[2]; }
/* Sfuma tra i due colori scelti (k = 255: il primo) senza sbiadire: a meta' strada
 * la media sarebbe scura e grigiastra, qui si riporta a luce e saturazione dei due colori. */
static void blend2(uint8_t out[3], const uint8_t a[3], const uint8_t b[3], uint8_t k) {
    uint16_t w = (uint16_t)(k + (k >> 7));
    mix(out, b, a, k);
    uint8_t hi = max3(out), lo = min3(out);
    uint8_t want_hi = (uint8_t)((max3(b) * (256U - w) + max3(a) * w) >> 8);
    uint8_t want_lo = (uint8_t)((min3(b) * (256U - w) + min3(a) * w) >> 8);
    if (hi <= lo || want_hi <= want_lo) return;
    uint32_t gain = ((uint32_t)(want_hi - want_lo) << 8) / (uint32_t)(hi - lo);
    if (gain > 1024U) gain = 1024U; /* colori opposti: niente salti di tinta vicino al grigio */
    for (uint8_t i = 0; i < 3; i++) {
        uint32_t d = ((uint32_t)(hi - out[i]) * gain) >> 8;
        out[i] = (d < want_hi) ? (uint8_t)(want_hi - d) : 0U;
    }
}
static void duo(uint8_t out[3], uint8_t k) { blend2(out, g_cfg.color_a, g_cfg.color_b, k); }
/* Colore t (0..255, ciclico) della tavolozza scelta */
static void palette(uint8_t t, uint8_t c[3]) {
    if (g_cfg.two_colors) duo(c, (uint8_t)(255U - wave8(t)));
    else fx_hsv(t, 255, 255, c);
}
/* Sovrappone il colore di un effetto, che ha la sua luminosita' */
static void blend(uint16_t out[3], const uint8_t to[3], uint8_t k) {
    uint32_t w = (uint32_t)k + (k >> 7);
    for (uint8_t i = 0; i < 3; i++) {
        uint32_t fx = (uint32_t)to[i] * g_cfg.fx_brightness;
        out[i] = (uint16_t)((out[i] * (256U - w) + fx * w) >> 8);
    }
}

/* ---- Impostazioni ---- */
void settings_defaults(void) {
    static const settings_t def = {
        .mode = RGB_KEYS, .brightness = 80, .speed = 128,
        .typing = TYPING_NONE, .typing_rgb = { 0, 120, 255 },
        .caps_rgb = { 0, 255, 0 }, /* verde, come la spia del Mac */
        .startup = START_NONE, .startup_wake = 0,
        .top_row = TOP_NORMAL, .caps_hold = 25, /* 125 ms + 75 di macOS */
        .fx_brightness = 160, .two_colors = 0,
        .color_a = { 0, 90, 255 }, .color_b = { 0, 0, 0 },
        .direction = DIR_RIGHT, .width = 128,
        .typing_color = COLOR_FIXED, .typing_speed = 128, .typing_size = 64, .typing_fade = 160,
        .startup_speed = 128,
        .startup_color = STARTC_THEME, .startup_rgb = { 130, 0, 255 },
        .arrows = ARROWS_OFF,
    };
    g_cfg = def;
    for (uint8_t r = 0; r < FX_ROWS; r++) {
        g_fixed[r] = 0;
        for (uint8_t c = 0; c < FX_COLS; c++) {
            g_keys[r][c][0] = g_keys[r][c][1] = g_keys[r][c][2] = 255; /* bianco */
            g_heat[r][c] = 0;
            g_usage[r][c] = 0;
        }
    }
    for (uint8_t i = 0; i < PRESSES; i++) g_press[i].life = 0;
}

void settings_sanitize(void) {
    for (uint8_t r = 0; r < FX_ROWS; r++) g_fixed[r] &= (1U << FX_COLS) - 1U;
    if (g_cfg.mode >= RGB_MODE_COUNT) g_cfg.mode = RGB_KEYS;
    if (g_cfg.typing >= TYPING_COUNT) g_cfg.typing = TYPING_NONE;
    if (g_cfg.startup >= START_COUNT) g_cfg.startup = START_NONE;
    if (g_cfg.startup_wake > 1U) g_cfg.startup_wake = 1U;
    if (g_cfg.top_row >= TOP_COUNT) g_cfg.top_row = TOP_NORMAL;
    if (g_cfg.caps_hold > 100U) g_cfg.caps_hold = 100U; /* mezzo secondo */
    if (g_cfg.two_colors > 1U) g_cfg.two_colors = 1U;
    if (g_cfg.direction >= DIR_COUNT) g_cfg.direction = DIR_RIGHT;
    if (g_cfg.typing_color >= COLOR_COUNT) g_cfg.typing_color = COLOR_FIXED;
    if (g_cfg.startup_color >= STARTC_COUNT) g_cfg.startup_color = STARTC_THEME;
    if (g_cfg.arrows >= ARROWS_COUNT) g_cfg.arrows = ARROWS_OFF;
    if (g_cfg.caps_rgb[0] < 32U && g_cfg.caps_rgb[1] < 32U && g_cfg.caps_rgb[2] < 32U) {
        g_cfg.caps_rgb[1] = 255U; /* la spia deve restare visibile */
    }
}

/* ---- Eventi ---- */
/* Effetti che partono dal punto premuto e si muovono */
static bool from_presses(uint8_t fx) {
    return (fx >= TYPING_RIPPLE && fx <= TYPING_LASER) || fx >= TYPING_FIREWORK;
}
void fx_press(uint8_t row, uint8_t col) {
    if (row >= FX_ROWS || col >= FX_COLS) return;
    uint8_t led = (uint8_t)(col + 1U);
    g_next_hue = (uint8_t)(g_next_hue + 97U);
    g_hue[row][col] = g_next_hue;
    if (g_cfg.typing == TYPING_GLOW || g_cfg.typing == TYPING_DARK) g_heat[row][col] = 255;
    if (g_cfg.typing == TYPING_HEATMAP) {
        g_usage[row][col] = clamp8((uint32_t)g_usage[row][col] + 24U + g_cfg.typing_size / 2U);
    }
    if (!from_presses(g_cfg.typing)) return;
    press_t *p = &g_press[g_next_press];
    p->row = row; p->col = col;
    p->x = g_x[row][led];
    p->y = (uint8_t)(row * 16U);
    p->hue = g_next_hue;
    p->age = 0;
    p->life = 255;
    g_next_press = (uint8_t)((g_next_press + 1U) % PRESSES);
}

/* Le barre salgono di scatto e scendono piano */
static void eq_step(void) {
    /* Tre animazioni che si alternano. In tutte ogni barra si muove per conto suo, come con la musica:
     * ritmo con i bassi in primo piano, barre che oscillano ognuna a un tempo diverso, colpi che si spostano */
    uint8_t style = (g_cfg.width < EQ_STYLE_COUNT) ? g_cfg.width : EQ_MIXED;
    uint8_t scene = (uint8_t)((g_ph >> 16) % 3U), t = (uint8_t)(g_ph >> 5);
    if (style == EQ_SLOW) { scene = 1U; t = (uint8_t)(g_ph >> 8); }
    if (style == EQ_FAST || style == EQ_LOW || style == EQ_HIGH) scene = 2U;
    if (style == EQ_BASS) scene = 0U;
    if (style == EQ_WAVE) { scene = 3U; t = (uint8_t)(g_ph >> 6); }
    uint16_t before = g_eq_beat;
    g_eq_beat = (uint16_t)(g_eq_beat + (4U + g_cfg.speed) * ((style == EQ_FAST) ? 2U : 1U));
    bool beat = (before >> 12) != (g_eq_beat >> 12), half = (before >> 11) != (g_eq_beat >> 11);
    for (uint8_t b = 0; b < EQ_BANDS; b++) {
        uint8_t *v = &g_eq_target[b];
        if (scene == 1U) *v = (uint8_t)(30U + scale8(wave8((uint8_t)(t * (1U + (b * 5U & 3U)) + b * 89U)), 215));
        else if (scene == 2U && half) *v = (uint8_t)(25U + scale8(rnd8(), (uint8_t)(90U + wave8((uint8_t)(b * 18U - (uint8_t)(g_ph >> 8))) / 2U)) + ((b ^ (g_eq_beat >> 11)) & 1U) * 25U);
        else if (scene == 0U && (b < 4U ? beat : half)) *v = (b < 4U) ? (uint8_t)(160U + rnd8() % 90U) : (uint8_t)(190U - b * 9U + rnd8() % 60U - rnd8() / 3U);
        else if (scene == 3U) *v = (uint8_t)(25U + scale8(wave8((uint8_t)(b * 23U - t)), 225));
        else *v = (uint8_t)(*v - *v / 16U);
    }
    uint8_t fall = (uint8_t)((3U + g_cfg.speed / 24U) * ((style == EQ_FAST) ? 3U : 1U));
    for (uint8_t b = 0; b < EQ_BANDS; b++) {
        uint8_t want = g_eq_target[b], now = g_eq_level[b];
        if (style == EQ_LOW) want = (uint8_t)(want * 5U / 8U);             /* al massimo le due file in basso */
        if (style == EQ_HIGH) want = (uint8_t)(135U + want * 15U / 32U);   /* sempre almeno a meta', spesso in cima */
        if (style == EQ_BASS && b >= 4U) want = (uint8_t)(want / 2U);      /* spiccano le barre a sinistra */
        if (want >= now) now = (uint8_t)(now + (want - now + 1U) / 2U);
        else now = (now - want > fall) ? (uint8_t)(now - fall) : want;
        g_eq_level[b] = now;
    }
}

void fx_play_startup(uint32_t now_ms) {
    g_anim_ms = now_ms;
    g_anim = ANIM_RUNNING;
}

/* Avanzamento dell'avvio; ANIM_END = finito */
static uint16_t startup_progress(uint32_t now, bool ready, bool asleep) {
    if (g_was_asleep && !asleep && g_cfg.startup_wake) fx_play_startup(now);
    g_was_asleep = asleep;
    if (g_anim == ANIM_WAITING) {
        if (!g_anim_timed) { g_anim_timed = true; g_anim_ms = now; }
        if (g_cfg.startup == START_NONE) g_anim = ANIM_DONE;
        else if (ready || (uint32_t)(now - g_anim_ms) >= 2000U) fx_play_startup(now);
        else return 0;
    }
    if (g_anim == ANIM_RUNNING) {
        uint32_t ms = now - g_anim_ms;
        if (g_cfg.startup != START_NONE && ms < 6000U) {
            uint32_t p = ms * (64U + g_cfg.startup_speed) / 960U; /* da 1 a 4,8 s */
            if (p < ANIM_END) return (uint16_t)p;
        }
        g_anim = ANIM_DONE;
    }
    return ANIM_END;
}

void fx_frame(uint32_t now_ms, const uint16_t rows[FX_ROWS], bool usb_ready, bool asleep) {
    g_ph += 4U + g_cfg.speed;
    /* Va e viene lentamente, alzandosi e abbassandosi */
    g_moon_x = 512 + (int32_t)((wave16((uint16_t)(g_ph >> 1)) * 11U) >> 8);
    g_moon_y = 200 + (int32_t)((wave16((uint16_t)(g_ph + 9000U)) * 2U) >> 8);
    g_p = startup_progress(now_ms, usb_ready, asleep);
    if (g_cfg.mode == RGB_EQ) eq_step();
    if (g_cfg.mode == RGB_RINGS) {
        for (uint8_t i = 0; i < RINGS; i++) {
            ring_t *p = &g_ring[i];
            uint32_t age = (uint32_t)p->age + 60U + g_cfg.speed * 5U;
            if (age <= 0xFFFFU) { p->age = (uint16_t)age; continue; }
            p->age = 0; p->x = (uint8_t)(16U + rnd8() % 208U); p->y = (uint8_t)(8U + rnd8() % 64U);
            p->hue = (uint8_t)(p->hue + 64U + rnd8() / 2U); /* sempre una tinta lontana dalla precedente */
        }
    }
    g_edge = (uint8_t)(8U + g_cfg.typing_size / 4U);
    g_edge_inv = (uint16_t)(65280U / g_edge);

    uint8_t dec = (uint8_t)(1U + ((255U - g_cfg.typing_fade) >> 4));
    bool cool = false;
    if (++g_usage_tick > (uint8_t)(1U + g_cfg.typing_fade / 8U)) { g_usage_tick = 0; cool = true; }
    for (uint8_t r = 0; r < FX_ROWS; r++) {
        g_rows[r] = rows[r];
        for (uint8_t c = 0; c < FX_COLS; c++) {
            uint8_t h = g_heat[r][c];
            if (h && !(rows[r] & (1U << c))) g_heat[r][c] = (h > dec) ? (uint8_t)(h - dec) : 0U;
            if (cool && g_usage[r][c]) g_usage[r][c]--;
        }
    }
    for (uint8_t i = 0; i < PRESSES; i++) {
        press_t *p = &g_press[i];
        if (!p->life) continue;
        uint32_t age = (uint32_t)p->age + 128U + g_cfg.typing_speed * 10U;
        /* Vortice, fulmine e scintille girano finche' si vedono; gli altri finiscono uscendo dalla tastiera */
        bool loops = g_cfg.typing >= TYPING_SWIRL && g_cfg.typing <= TYPING_SPARKS;
        bool out = age > 0xFF00U && !loops;
        p->age = out ? 0xFF00U : (uint16_t)age;
        if (out && g_cfg.typing >= TYPING_FIREWORK) { p->life = (p->life > 16U) ? (uint8_t)(p->life - 16U) : 0U; continue; }
        /* La croce resta accesa finche' il tasto e' premuto */
        if (g_cfg.typing == TYPING_CROSS && (rows[p->row] & (1U << p->col))) continue;
        p->life = (p->life > dec) ? (uint8_t)(p->life - dec) : 0U;
    }
}

bool fx_busy(void) {
    if (g_anim != ANIM_DONE) return true;
    for (uint8_t i = 0; i < PRESSES; i++) if (g_press[i].life) return true;
    for (uint8_t r = 0; r < FX_ROWS; r++) {
        for (uint8_t c = 0; c < FX_COLS; c++) if (g_heat[r][c] || g_usage[r][c]) return true;
    }
    return false;
}

/* ---- Luce di fondo ---- */
static void background(uint8_t r, uint8_t led, uint8_t col, uint8_t px[3]) {
    const uint8_t *key = g_keys[r][col];
    uint8_t x = g_x[r][led], y = (uint8_t)(r * 16U + 8U), ph = (uint8_t)(g_ph >> 6);
    uint8_t hash = (uint8_t)(led * 73U + r * 151U + led * r * 29U);
    uint8_t center = dist(absdiff(x, 120), (uint8_t)(absdiff(y, 40) * 2U));
    uint32_t k = 8U + (255U - g_cfg.width) / 4U; /* piu' larga = meno onde sulla tastiera */

    switch (g_cfg.mode) {
    case RGB_KEYS:
        px[0] = key[0]; px[1] = key[1]; px[2] = key[2];
        break;
    case RGB_BREATHING: {
        uint8_t v = wave8(ph);
        if (v < 12U) v = 12U;
        for (uint8_t i = 0; i < 3; i++) px[i] = scale8(key[i], v);
        break;
    }
    case RGB_CYCLE:
        palette(ph, px);
        break;
    case RGB_WAVE: {
        uint32_t pos = x;
        if (g_cfg.direction == DIR_LEFT) pos = 255U - x;
        else if (g_cfg.direction == DIR_DOWN) pos = y * 3U;
        else if (g_cfg.direction == DIR_UP) pos = 255U - y * 3U;
        else if (g_cfg.direction == DIR_OUT) pos = center;
        else if (g_cfg.direction == DIR_IN) pos = 255U - center;
        palette((uint8_t)(((pos * k) >> 5) - ph), px);
        break;
    }
    case RGB_SPIRAL: {
        uint8_t arms = (uint8_t)(1U + (255U - g_cfg.width) / 86U);
        uint8_t a = (uint8_t)(g_angle[r][led] * arms);
        palette((g_cfg.direction & 1U) ? (uint8_t)(a + center + ph) : (uint8_t)(a - center - ph), px);
        break;
    }
    case RGB_PLASMA: {
        uint32_t v = wave8((uint8_t)(((x * k) >> 5) + ph));
        v += wave8((uint8_t)(y * 3U - (uint8_t)(g_ph >> 7)));
        v += wave8((uint8_t)((((uint32_t)x + y * 2U) * k >> 6) - (uint8_t)((g_ph * 3U) >> 8)));
        v += wave8((uint8_t)(((center * k) >> 5) + (uint8_t)(g_ph >> 7)));
        palette((uint8_t)((v >> 2) + (uint8_t)(g_ph >> 8)), px);
        break;
    }
    case RGB_RAIN: {
        uint8_t lane = (uint8_t)((x >> 4) * 89U + 37U);
        uint8_t head = (uint8_t)(((g_ph * (6U + (lane & 7U))) >> 9) + lane);
        uint8_t ry = (uint8_t)((g_cfg.direction == DIR_UP ? 4U - r : r) * 28U);
        uint8_t d = (uint8_t)(head - ry), tail = (uint8_t)(24U + g_cfg.width / 2U);
        uint8_t v = (d < tail) ? (uint8_t)(255U - (uint32_t)d * 255U / tail) : 0U;
        static const uint8_t black[3] = { 0, 0, 0 };
        uint8_t c[3];
        if (g_cfg.two_colors) { duo(px, v); break; }
        fx_hsv((uint8_t)(lane + (uint8_t)(g_ph >> 9)), 255, 255, c);
        mix(px, black, c, v);
        break;
    }
    case RGB_STARS: {
        static const uint8_t black[3] = { 0, 0, 0 };
        uint8_t t = (uint8_t)(((g_ph * (5U + (hash & 7U))) >> 10) + hash * 3U);
        uint8_t w = wave8(t), min = (uint8_t)(230U - (g_cfg.width * 3U) / 4U);
        uint8_t v = (w > min) ? clamp8((uint32_t)(w - min) * 255U / (253U - min)) : 0U, c[3];
        if (g_cfg.two_colors) { duo(px, v); break; }
        fx_hsv((uint8_t)(hash * 5U), 200, 255, c);
        mix(px, black, c, v);
        break;
    }
    case RGB_FIRE: {
        uint8_t *f = &g_fire[r][led];
        if (rnd8() < (uint8_t)(24U + g_cfg.speed / 2U)) {
            uint32_t cold = (4U - r) * (14U + (255U - g_cfg.width) / 5U) + (rnd8() >> 1);
            uint8_t target = (cold < 255U) ? (uint8_t)(255U - cold) : 0U;
            *f = (uint8_t)((*f + target) / 2U);
        }
        if (g_cfg.two_colors) duo(px, wave8((uint8_t)(clamp8((*f > 48U) ? (*f - 48U) * 2U : 0U) >> 1))); /* base e punta nei due colori pieni */
        else { px[0] = clamp8(*f * 2U); px[1] = (*f > 90U) ? (uint8_t)(((*f - 90U) * 7U) / 8U) : 0U; px[2] = (*f > 235U) ? 30U : 0U; }
        break;
    }
    case RGB_COMET: {
        static const uint8_t black[3] = { 0, 0, 0 };
        uint8_t t = ph, pos = (uint8_t)((((t < 128U) ? t * 2U : (255U - t) * 2U) * 232U) >> 8);
        uint8_t d = absdiff(x, pos), w = (uint8_t)(16U + g_cfg.width / 2U), c[3];
        /* La scia sta dietro alla testa */
        bool behind = (t < 128U) ? (x <= pos) : (x >= pos);
        if (!behind) w = 16U;
        uint8_t v = (d < w) ? (uint8_t)(255U - (uint32_t)d * 255U / w) : 0U;
        if (g_cfg.two_colors) { duo(px, v); break; }
        fx_hsv((uint8_t)(g_ph >> 8), 255, 255, c);
        mix(px, black, c, v);
        break;
    }
    case RGB_MOON: {
        /* Una luna attraversa il cielo; la sua luce fa la marea, lontano brillano le stelle
         * e ogni tanto passa una cometa. color_a = luna, color_b = cielo. */
        static const uint8_t white[3] = { 255, 255, 255 };
        uint8_t moon[3], sky[3], pale[3];
        for (uint8_t i = 0; i < 3; i++) { moon[i] = g_cfg.color_a[i]; sky[i] = g_cfg.color_b[i]; }
        if (!g_cfg.two_colors) {
            fx_hsv((uint8_t)(g_ph >> 10), 230, 255, moon);
            fx_hsv((uint8_t)((g_ph >> 10) - 40U), 255, 200, sky);
        }
        mix(pale, moon, white, 190);

        int32_t dx = (int32_t)x * 16 - g_moon_x, dy = (int32_t)y * 16 - g_moon_y;
        uint32_t d2 = (uint32_t)(dx * dx + dy * dy) >> 8, rad = 20U + g_cfg.width / 6U, r2 = rad * rad;
        uint8_t glow = (uint8_t)(255U * r2 / (r2 + d2));

        /* Cielo: due correnti lente e poco luminose, cosi' la luna risalta */
        uint8_t n = (uint8_t)((wave8((uint8_t)((x >> 1) + (uint8_t)(g_ph >> 8))) + wave8((uint8_t)(y * 2U + (x >> 2) - (uint8_t)(g_ph >> 7)))) / 2U);
        blend2(px, moon, sky, clamp8((uint32_t)n / 4U + glow));
        /* Marea: creste che si allargano dalla luna e si perdono nel buio */
        uint8_t far = dist(clamp8((uint32_t)((dx < 0) ? -dx : dx) >> 4), clamp8((uint32_t)((dy < 0) ? -dy : dy) >> 4));
        uint8_t crest = wave8((uint8_t)(far * 4U - (uint8_t)(g_ph >> 6)));
        uint8_t light = clamp8(20U + n / 5U + ((uint32_t)glow * (70U + crest) >> 8));
        for (uint8_t i = 0; i < 3; i++) px[i] = scale8(px[i], light);

        if (d2 < r2 / 2U) mix(px, px, pale, clamp8(600U * (r2 / 2U - d2) / (r2 / 2U)));
        if (glow < 100U && (hash & 3U) == 0U) {
            uint8_t tw = wave8((uint8_t)(((g_ph * (3U + (hash >> 6))) >> 10) + hash * 5U));
            if (tw > 200U) mix(px, px, pale, (uint8_t)((tw - 200U) * 4U));
        }
        uint32_t when = (g_ph >> 6) & 511U, arrive = r * 5U;
        uint8_t path = (uint8_t)(((g_ph >> 15) * 97U & 127U) + r * 22U + 24U), off = absdiff(x, path);
        if (when >= arrive && when - arrive < 42U && off < 16U) {
            mix(px, px, white, (uint8_t)((255U - (when - arrive) * 6U) * (16U - off) / 16U));
        }
        break;
    }
    case RGB_EQ: {
        static const uint8_t black[3] = { 0, 0, 0 };
        bool mid = g_cfg.direction == EQ_CENTER;
        uint8_t b = (g_cfg.direction == EQ_MIRROR) ? (uint8_t)(absdiff(x, 120) * EQ_BANDS / 120U) : (uint8_t)(x * EQ_BANDS / 240U);
        if (b >= EQ_BANDS) b = EQ_BANDS - 1U; /* le posizioni senza LED hanno x = 0 */
        uint8_t h = mid ? absdiff(r, 2) : (uint8_t)(4U - r), steps = mid ? 3U : 5U, c[3];
        uint8_t t = (uint8_t)(h * 255U / (steps - 1U));
        uint32_t top = (uint32_t)g_eq_level[b] * steps, from = h * 255U;
        uint8_t v = (top > from) ? clamp8(top - from) : 0U;
        if (h == 0U && v < 40U) v = 40U; /* la base resta sempre accesa */
        if (g_cfg.two_colors) duo(c, (uint8_t)(255U - t));
        else fx_hsv((uint8_t)(85U - t / 3U), 255, 255, c); /* verde, giallo, rosso */
        mix(px, black, c, v);
        break;
    }
    case RGB_WATERCOLOR: {
        /* Macchie larghe che si deformano e si mescolano, con tinte a volte piene a volte pastello */
        uint16_t bend = (uint16_t)(x + wave8((uint8_t)(y * 2U + (uint8_t)(g_ph >> 7))) / 2U);
        uint8_t flow = wave8((uint8_t)(((bend * k) >> 6) - (uint8_t)(g_ph >> 8)));
        uint8_t hue = (uint8_t)(((bend * k) >> 6) + flow / 2U + y + (uint8_t)(g_ph >> 8));
        if (g_cfg.two_colors) duo(px, wave8(hue));
        else fx_hsv(hue, (uint8_t)(255U - wave8((uint8_t)(y * 2U - bend + (uint8_t)(g_ph >> 7))) / 3U), 255, px);
        break;
    }
    case RGB_GEMS: {
        /* Ogni tasto resta su un colore, poi sfuma in un altro per conto suo */
        uint32_t t = (g_ph * (2U + (hash & 3U)) >> 3) + hash * 97U;
        uint8_t n = (uint8_t)(t >> 11), f = (uint8_t)(t >> 3), a[3], b[3];
        uint8_t from = (uint8_t)(hash * 5U + n * 101U), hold = g_cfg.width / 2U;
        if (f <= hold) { palette(from, px); break; } /* fermo: un colore solo da calcolare */
        palette(from, a); palette((uint8_t)(from + 101U), b);
        blend2(px, b, a, wave8((uint8_t)((f - hold) * 127U / (255U - hold))));
        break;
    }
    case RGB_VORTEX: {
        /* Due vortici speculari, che girano uno contro l'altro */
        int16_t dx = (int16_t)(absdiff(x, 120) - 60), dy = (int16_t)(y - 40);
        uint8_t d = dist(absdiff(absdiff(x, 120), 60), (uint8_t)(absdiff(y, 40) * 2U));
        uint8_t a = angle8(dx, (int16_t)(dy * 2)), turn = (g_cfg.direction & 1U) ? (uint8_t)(0U - ph) : ph;
        palette((uint8_t)(a + ((d * k) >> 5) - turn), px);
        break;
    }
    case RGB_RINGS: {
        static const uint8_t black[3] = { 0, 0, 0 };
        uint8_t edge = (uint8_t)(12U + g_cfg.width / 8U), c[3], most = 0;
        for (uint8_t i = 0; i < RINGS; i++) {
            const ring_t *p = &g_ring[i];
            uint8_t age = (uint8_t)(p->age >> 8), d = dist(absdiff(x, p->x), absdiff(y, p->y));
            uint8_t gap = absdiff(d, (uint8_t)(age / 2U + age / 8U));
            if (d > (uint8_t)(age / 2U + age / 8U)) gap = clamp8(gap * 2U); /* davanti netto, dietro la scia */
            if (gap >= edge * 2U) continue;
            uint8_t v = scale8((uint8_t)(255U - gap * 255U / (edge * 2U)), (age < 96U) ? 255U : (uint8_t)((255U - age) * 8U / 5U));
            if (v > most) most = v;
            if (g_cfg.two_colors || !v) continue;
            fx_hsv((uint8_t)(p->hue + d / 3U), 255, 255, c);
            mix(c, black, c, v);
            for (uint8_t j = 0; j < 3; j++) px[j] = clamp8((uint32_t)px[j] + c[j]);
        }
        if (g_cfg.two_colors) duo(px, most);
        break;
    }
    default:
        break;
    }
}

/* ---- Effetti di scrittura ---- */
static void typing_color(uint8_t hue, uint8_t spread, uint8_t c[3]) {
    if (g_cfg.typing_color == COLOR_FIXED) {
        c[0] = g_cfg.typing_rgb[0]; c[1] = g_cfg.typing_rgb[1]; c[2] = g_cfg.typing_rgb[2];
    } else {
        fx_hsv((g_cfg.typing_color == COLOR_RANDOM) ? hue : (uint8_t)(spread + (uint8_t)(g_ph >> 7)), 255, 255, c);
    }
}

/* Quanto resta di 255 a distanza d, se la luce finisce a (spessore << s) */
static uint8_t fade_at(uint16_t d, uint8_t s) {
    uint32_t k = ((uint32_t)d * g_edge_inv) >> (8U + s);
    return (k < 255U) ? (uint8_t)(255U - k) : 0U;
}
static void burst(const press_t *p, uint8_t r, uint8_t led, uint16_t out[3]) {
    uint8_t x = g_x[r][led], y = (uint8_t)(r * 16U), c[3];
    uint8_t dx = absdiff(x, p->x), age = (uint8_t)(p->age >> 8);
    uint8_t d = dist(dx, absdiff(y, p->y)), v = 0, hue = p->hue;
    int16_t sx = (int16_t)(x - p->x), sy = (int16_t)(y - p->y);

    switch (g_cfg.typing) {
    case TYPING_FIREWORK: { /* otto scintille che si allontanano, ognuna con la sua scia */
        if (d < 8U) { v = (uint8_t)(255U - age * 3U / 4U); break; } /* il lampo dello scoppio */
        if (d > age) return;
        v = fade_at((uint16_t)(age - d), 2);
        if (!v) return;
        uint8_t a = (uint8_t)(angle8(sx, sy) + p->hue), off = a & 31U;
        if (off > 16U) off = (uint8_t)(32U - off);
        uint16_t side = (uint16_t)(off * d);
        if (side >= 680U) return;
        v = scale8(v, (uint8_t)(255U - side * 3U / 8U));
        hue = (uint8_t)(hue + (uint8_t)(a + 16U) / 32U * 32U);
        break;
    }
    case TYPING_WATER: { /* tre cerchi, uno dentro l'altro, sempre piu' deboli */
        if (d > (uint16_t)(age + g_edge)) return;
        uint16_t behind = (uint16_t)(age + g_edge - d), step = (uint16_t)(g_edge * 3U);
        uint8_t n = 0;
        while (behind >= step) { behind = (uint16_t)(behind - step); if (++n > 2U) return; }
        uint8_t gap = clamp8((behind > g_edge) ? (uint32_t)(behind - g_edge) : (uint32_t)(g_edge - behind));
        v = (uint8_t)(fade_at(gap, 0) >> n);
        break;
    }
    case TYPING_SWIRL: { /* due braccia che girano attorno al tasto */
        if (d < 8U) { v = 255; break; }
        uint8_t near = fade_at(d, 2);
        if (!near) return;
        v = wave8((uint8_t)(angle8(sx, sy) * 2U + d * 2U - age * 3U));
        v = scale8(scale8(v, v), near);
        hue = (uint8_t)(hue + d);
        break;
    }
    case TYPING_BOLT: { /* una saetta che salta da una riga all'altra e cambia strada */
        if (d > age * 4U) return;
        uint8_t step = (uint8_t)((dx + 8U) >> 4), row = p->row;
        uint8_t h = (uint8_t)(step * 73U + p->hue * 31U + (age >> 5) * 151U + ((x > p->x) ? 57U : 0U));
        h = (uint8_t)(h ^ (h >> 4));
        if (step && (h & 3U) == 1U) row = row ? (uint8_t)(row - 1U) : 1U;
        if (step && (h & 3U) == 2U) row = (row < FX_ROWS - 1U) ? (uint8_t)(row + 1U) : (uint8_t)(FX_ROWS - 2U);
        uint8_t rows = absdiff(r, row);
        if (rows > 1U) return;
        v = rows ? (uint8_t)(g_cfg.typing_size / 3U) : (uint8_t)(255U - (h >> 3));
        break;
    }
    case TYPING_SPARKS: { /* i tasti attorno luccicano, ognuno al suo momento */
        if (d < 8U) { v = 255; break; }
        uint8_t near = fade_at(d, 2);
        if (!near) return;
        uint8_t h = (uint8_t)(led * 73U + r * 151U + p->hue);
        h = (uint8_t)((h ^ (h >> 3)) * 29U);
        v = wave8((uint8_t)(h + age * 2U));
        v = scale8(scale8(v, v), near);
        hue = (uint8_t)(hue + (h >> 2));
        break;
    }
    default: { /* Prisma: un cerchio che si allarga con tutto l'arcobaleno dentro */
        if (d > age) return;
        v = scale8(fade_at((uint16_t)(age - d), 2), p->life);
        if (!v) return;
        fx_hsv((uint8_t)(p->hue + (((uint32_t)(age - d) * g_edge_inv) >> 10)), 255, 255, c);
        blend(out, c, v);
        return;
    }
    }
    v = scale8(v, p->life);
    if (!v) return;
    typing_color(hue, (uint8_t)(d * 2U + hue - p->hue), c);
    blend(out, c, v);
}

static void typing(uint8_t r, uint8_t led, uint8_t col, uint16_t out[3]) {
    static const uint8_t black[3] = { 0, 0, 0 };
    uint8_t x = g_x[r][led], y = (uint8_t)(r * 16U), c[3];
    uint8_t fx = g_cfg.typing;

    if (fx == TYPING_GLOW || fx == TYPING_DARK) {
        uint8_t h = g_heat[r][col];
        if (!h) return;
        if (fx == TYPING_DARK) { blend(out, black, h); return; }
        typing_color(g_hue[r][col], x, c);
        blend(out, c, h);
        return;
    }
    if (fx == TYPING_HEATMAP) {
        uint8_t u = g_usage[r][col];
        if (!u) return;
        if (g_cfg.typing_color == COLOR_FIXED) { blend(out, g_cfg.typing_rgb, u); return; }
        fx_hsv((uint8_t)(170U - scale8(170, u)), 255, 255, c); /* blu -> rosso */
        blend(out, c, clamp8(u * 4U));
        return;
    }
    if (!from_presses(fx)) return;
    for (uint8_t i = 0; i < PRESSES; i++) {
        const press_t *p = &g_press[i];
        if (!p->life) continue;
        if (fx >= TYPING_FIREWORK) { burst(p, r, led, out); continue; }
        uint8_t dx = absdiff(x, p->x), dy = absdiff(y, p->y), age = (uint8_t)(p->age >> 8), d;
        if (fx == TYPING_LASER) { if (dy) continue; d = dx; }
        else if (fx == TYPING_CROSS) { if (dy && dx > 9U) continue; d = dy ? dy : dx; }
        else d = dist(dx, dy);
        uint8_t v;
        if (fx == TYPING_RIPPLE || fx == TYPING_LASER) {
            uint8_t gap = absdiff(d, age);
            if (gap >= g_edge) continue;
            v = (uint8_t)(((uint32_t)(g_edge - gap) * g_edge_inv) >> 8);
        } else {
            if (d > age) continue;
            v = clamp8(((uint32_t)(age - d + 8U) * g_edge_inv) >> 8);
        }
        v = scale8(v, p->life);
        if (!v) continue;
        typing_color(p->hue, (uint8_t)(d * 2U), c);
        blend(out, c, v);
    }
}

/* ---- Animazione di avvio ---- */
/* false = nessun colore da aggiungere */
static bool startup_color(uint8_t r, uint8_t led, uint8_t col, uint8_t c[3]) {
    uint8_t x = g_x[r][led];
    const uint8_t *from = g_cfg.startup_rgb;
    if (g_cfg.startup_color == STARTC_NONE) return false;
    if (g_cfg.startup_color == STARTC_THEME) {
        if (g_cfg.mode == RGB_KEYS || g_cfg.mode == RGB_BREATHING) from = g_keys[r][col];
        else if (g_cfg.mode == RGB_OFF) { typing_color(x, x, c); return true; }
        else if (g_cfg.two_colors) {
            if (max3(g_cfg.color_b) >= 32U) { duo(c, (uint8_t)(255U - x)); return true; }
            from = g_cfg.color_a; /* il secondo e' uno sfondo quasi spento */
        } else { fx_hsv((g_cfg.mode == RGB_FIRE) ? (uint8_t)(x >> 3) : x, 255, 255, c); return true; }
    }
    c[0] = from[0]; c[1] = from[1]; c[2] = from[2];
    return true;
}
static void startup(uint8_t r, uint8_t led, uint8_t col, uint16_t out[3]) {
    if (g_p >= ANIM_END) return;
    uint8_t x = g_x[r][led], c[3];
    if (g_cfg.startup == START_RAINBOW) {
        fx_hsv((uint8_t)(g_p * 2U - x - r * 12U), 255, clamp8(g_p * 8U), c);
        blend(out, c, (g_p < 256U) ? 255U : (uint8_t)(255U - (g_p - 256U) * 4U));
        return;
    }
    uint32_t off = 0, m;
    if (g_cfg.startup == START_SWEEP || g_cfg.startup == START_WIPE) off = x;
    if (g_cfg.startup == START_CENTER) off = (absdiff(x, 120) * 7U) / 4U + absdiff(r, 2) * 8U;
    if (g_cfg.startup == START_POP) off = (uint8_t)(led * 73U + r * 151U + led * r * 29U);
    if (g_cfg.startup == START_FADE) m = clamp8(g_p);
    else m = (g_p > off) ? clamp8((g_p - off) * 4U) : 0U;
    for (uint8_t i = 0; i < 3; i++) out[i] = (uint16_t)((out[i] * (m + (m >> 7))) >> 8);
    if (!startup_color(r, led, col, c)) {
        if (g_cfg.startup != START_WIPE) return;
        c[0] = c[1] = c[2] = 255; /* la lama senza colore e' bianca */
    }
    /* Il colore corre sul bordo che scopre la tastiera; nella dissolvenza sale e poi lascia il posto alle luci */
    uint8_t d;
    if (g_cfg.startup == START_FADE) d = (g_p < 128U) ? (uint8_t)(255U - g_p * 2U) : clamp8((g_p - 128U) * 2U);
    else if (g_cfg.startup == START_WIPE) d = clamp8((g_p > off) ? (g_p - off) * 4U : (off - g_p) * 10U);
    else d = clamp8((g_p > off) ? (g_p - off) * ((g_cfg.startup == START_POP) ? 4U : 3U) : (off - g_p) * 16U);
    blend(out, c, (uint8_t)(255U - d));
}

void fx_render_row(uint8_t r) {
    if (r >= FX_ROWS) return;
    for (uint8_t led = 1; led <= FX_COLS; led++) {
        /* La barra spaziatrice (colonna 5) ha i LED 4, 6 e 8 */
        uint8_t col = (r == 4 && (led == 4 || led == 6 || led == 8)) ? 5U : (uint8_t)(led - 1U);
        uint8_t px[3] = { 0, 0, 0 };
        uint16_t *out = fx_fb[r][led];
        uint16_t v[3];
        bool fixed = (g_fixed[r] & (1U << col)) != 0;
        if (fixed) { for (uint8_t i = 0; i < 3; i++) px[i] = g_keys[r][col][i]; }
        else background(r, led, col, px);
        for (uint8_t i = 0; i < 3; i++) v[i] = (uint16_t)((uint16_t)px[i] * g_cfg.brightness);
        if (!fixed) typing(r, led, col, v);
        startup(r, led, col, v);
        out[0] = v[0]; out[1] = v[1]; out[2] = v[2];
    }
}

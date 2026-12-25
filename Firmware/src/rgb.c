#include "wt59f164.h"
#include "rgb.h"
#include "usb.h"

/* 3x daisy-chained SM16159S LED drivers (U4, U5, U6):
 *   SDI  = GPIOB12 (open-drain)
 *   DCLK = GPIOB13 (open-drain)
 *   LE   = GPIOB14 (open-drain)
 *   SDO  = GPIOB15 (input pull-up, readback echoes 0x0030)
 *   GCLK = GPIOB6  (Timer2 hardware clock output)
 *   PWR  = GPIOB8  (push-pull, HIGH = LED rail enabled)
 *   5 active-LOW open-drain row MOSFETs: C3, A1, A2, B2, B10.
 *
 * PCB LED-to-chip channel mapping:
 *   Each row has 16 LED slots (0..15) x 3 colors (R, G, B) = 48 channels:
 *     - Slot 0:      U4=LED0.R, U5=LED0.G, U6=LED0.B  (shifted first!)
 *     - Slots 1..15: U4 drives LEDs 1..5 (R/G/B),
 *                    U5 drives LEDs 6..10 (R/G/B),
 *                    U6 drives LEDs 11..15 (R/G/B),
 *                    shifted as led_hi=15..11, color=B,G,R!
 *   NOTE: Never touch GPIOA14/A15 or clear JTAG_EN.
 */

#define PIN_SDI     (1UL << 12)
#define PIN_DCLK    (1UL << 13)
#define PIN_LE      (1UL << 14)
#define PIN_SDO     (1UL << 15)
#define PIN_GCLK    (1UL << 6)
#define PIN_PWR     (1UL << 8)

static const gpio_pin_t g_rgb_rows[MATRIX_ROWS] = {
    { GPIOC, 1UL << 3  }, /* Row 0 */
    { GPIOA, 1UL << 1  }, /* Row 1 */
    { GPIOA, 1UL << 2  }, /* Row 2 */
    { GPIOB, 1UL << 2  }, /* Row 3 */
    { GPIOB, 1UL << 10 }, /* Row 4 */
};

/* Runtime state */
#define ROW_TICKS       60000UL /* 2,5 ms a riga = 80 Hz su 5 righe */
#define ROW_RETRY_TICKS 2400UL  /* 0,1 ms */
static volatile uint8_t g_cur_row = 0;
static volatile bool g_row_loaded = false; /* riga pronta, in attesa di Timer1 */
static volatile bool g_row_lit = false;
static bool     g_rgb_ready = false;
static uint32_t g_last_anim_ms = 0;
static uint8_t  g_render_row = MATRIX_ROWS; /* riga da calcolare; MATRIX_ROWS = quadro finito */

static inline void sdi_set(bool v) {
    if (v) { GPIOB->BS = PIN_SDI; (void)GPIOB->BS; }
    else   { GPIOB->BR = PIN_SDI; (void)GPIOB->BR; }
}
static inline void dclk_hi(void) { GPIOB->BS = PIN_DCLK; }
static inline void dclk_lo(void) { GPIOB->BR = PIN_DCLK; }
static inline void le_hi(void)   { GPIOB->BS = PIN_LE; }
static inline void le_lo(void)   { GPIOB->BR = PIN_LE; }

static void sm_pulse_le(uint8_t clks) {
    dclk_lo();
    le_hi();
    for (uint8_t i = 0; i < clks; i++) {
        dclk_lo();
        dclk_hi();
    }
    dclk_lo();
    le_lo();
}

static void sm_write_config(const uint16_t cfg[3]) {
    le_lo();
    for (int chip = 2; chip >= 0; chip--) {
        uint16_t w = cfg[chip];
        for (int b = 15; b >= 0; b--) {
            dclk_lo();
            if (chip == 0 && b == 3) le_hi();
            sdi_set((w >> b) & 1U);
            dclk_hi();
        }
    }
    le_lo();
}

static void sm_read_sdo(uint16_t out[3]) {
    /* 5 DCLK pulses with LE HIGH (Read Config cmd), then clock out 48 bits */
    sm_pulse_le(5);
    out[0] = out[1] = out[2] = 0;
    for (int chip = 2; chip >= 0; chip--) {
        uint16_t w = 0;
        for (int b = 15; b >= 0; b--) {
            dclk_hi();
            dclk_lo();
            if (GPIOB->IN_DATA & PIN_SDO) {
                w |= (uint16_t)(1U << b);
            }
        }
        out[chip] = w;
    }
    dclk_lo();
}

/* Shift one 48-bit group (w2 -> U6, w1 -> U5, w0 -> U4) with LE HIGH on final bit */
static inline void sm_shift_triple(uint16_t w2, uint16_t w1, uint16_t w0) {
    for (int b = 15; b >= 0; b--) {
        dclk_lo();
        sdi_set((w2 >> b) & 1U);
        dclk_hi();
    }
    for (int b = 15; b >= 0; b--) {
        dclk_lo();
        sdi_set((w1 >> b) & 1U);
        dclk_hi();
    }
    for (int b = 15; b >= 1; b--) {
        dclk_lo();
        sdi_set((w0 >> b) & 1U);
        dclk_hi();
    }
    dclk_lo();
    le_hi();
    sdi_set(w0 & 1U);
    dclk_hi();
    le_lo();
}

static void sm_shift_row(const uint16_t buf[48]) {
    /* Interleaved 3-chip shift sequence:
     *   buf[3*k + 0] = LED k Red, buf[3*k + 1] = LED k Green, buf[3*k + 2] = LED k Blue
     *   1) Shift LED 0 across (U6=B, U5=G, U4=R).
     *   2) For led_hi = 15 down to 11, color = 2(B), 1(G), 0(R):
     *      Shift (U6=LED[led_hi], U5=LED[led_hi-5], U4=LED[led_hi-10]). */
    le_lo();
    sm_shift_triple(buf[2], buf[1], buf[0]);

    for (int led_hi = 15; led_hi >= 11; led_hi--) {
        for (int c = 2; c >= 0; c--) {
            uint16_t w2 = buf[3 * led_hi + c];
            uint16_t w1 = buf[3 * (led_hi - 5) + c];
            uint16_t w0 = buf[3 * (led_hi - 10) + c];
            sm_shift_triple(w2, w1, w0);
        }
    }
}

void rgb_init(void) {
    /* 1. Power enable rail (GPIOB8 HIGH) */
    gpio_config_output_pp(GPIOB, PIN_PWR, true);

    /* 2. SM16159S serial bus (B12/B13/B14 open-drain, B15 pull-up input) */
    gpio_config_output_od(GPIOB, PIN_SDI | PIN_DCLK | PIN_LE, false);
    gpio_config_input_pullup(GPIOB, PIN_SDO);

    /* 3. Five active-LOW row MOSFETs initialized OFF (HIGH) */
    for (uint8_t r = 0; r < MATRIX_ROWS; r++) {
        gpio_config_output_od(g_rgb_rows[r].port, g_rgb_rows[r].mask, true);
    }

    /* 4. Timer2 GCLK output on GPIOB6 */
    GPIOB->ACT &= ~PIN_GCLK;
    TIMER2->CTL   = 0;
    TIMER2->MCTL  = 3UL;
    TIMER2->MOCTL = 1UL;
    TIMER2->MAT0A = 0UL;
    TIMER2->CTL   = (1UL << 7);
    TIMER2->CTL   = (1UL << 0);
    TIMER2->CTL  |= (1UL << 15);

    /* 5. SM16159S initialization sequence */
    delay_ms(100);
    sm_pulse_le(5); /* Pre-active / sync */
    delay_ms(100);

    const uint16_t cfg[3] = { 0x0030, 0x0030, 0x0030 };
    uint16_t rb[3] = { 0 };
    for (uint8_t tries = 0; tries < 5; tries++) {
        delay_us(20);
        sm_pulse_le(14); /* Config write enable */
        sm_write_config(cfg);
        sm_read_sdo(rb);
        if (rb[0] == 0x0030 && rb[1] == 0x0030 && rb[2] == 0x0030) {
            break;
        }
    }

    g_last_anim_ms = timer_read_ms();
    g_rgb_ready = true;
    rgb_task();

    /* 6. Timer1: cambio riga */
    TIMER1->CTL    = 0;
    TIMER1->COUNT  = 0;
    TIMER1->PSCL   = 0;
    TIMER1->MAT0A  = ROW_TICKS;
    TIMER1->MOCTL  = 1UL;
    TIMER1->INT_EN = 0x10UL;
    TIMER1->IF_OF  = 0x10UL;
    TIMER1->CTL    = (1UL << 7);
    TIMER1->CTL    = (1UL << 0);
    TIMER1->CTL   |= (1UL << 15);
    INT0_0_ENABLE |= INT0_TIMER1_BIT;
}

void rgb_play_startup(void) { fx_play_startup(timer_read_ms()); }

/* Un quadro ogni 16 ms, calcolato una riga per giro del ciclo principale:
 * cosi' anche gli effetti piu' ricchi non rallentano la lettura dei tasti. */
void rgb_task(void) {
    if (!g_rgb_ready) return;
    if (g_render_row >= MATRIX_ROWS) {
        uint32_t now = timer_read_ms();
        if ((uint32_t)(now - g_last_anim_ms) < 16U) return;
        g_last_anim_ms = now;
        uint16_t rows[MATRIX_ROWS];
        for (uint8_t r = 0; r < MATRIX_ROWS; r++) rows[r] = matrix_get_row(r);
        fx_frame(now, rows, usb_is_configured(), usb_is_suspended());
        g_render_row = 0;
    }
    fx_render_row(g_render_row++);
}

/* Prepara la riga successiva (768 bit). Gira nel ciclo principale, NON in un interrupt:
 * cosi' orologio, scansione tasti e USB possono interromperla in ogni momento. */
void rgb_poll(void) {
    if (!g_rgb_ready || g_row_loaded) return;

    uint8_t next = (uint8_t)((g_cur_row + 1U) % MATRIX_ROWS);
    uint16_t buf[48];
    bool asleep = usb_is_suspended(); /* Mac in stop: luci spente */
    bool lit = false;
    for (uint8_t col = 0; col < 16; col++) {
        for (uint8_t c = 0; c < 3; c++) {
            uint16_t v = asleep ? 0U : fx_fb[next][col][c];
            buf[col * 3 + c] = v;
            if (v) lit = true;
        }
    }

    /* Spia del blocco maiuscole: sempre visibile, anche a luci spente */
    if (!asleep && next == 2 && (usb_get_kbd_leds() & 0x02U) != 0) {
        const settings_t *cfg = settings_raw();
        uint16_t cscale = (cfg->brightness >= 160U) ? cfg->brightness : 160U;
        buf[3] = (uint16_t)(cfg->caps_rgb[0] * cscale);
        buf[4] = (uint16_t)(cfg->caps_rgb[1] * cscale);
        buf[5] = (uint16_t)(cfg->caps_rgb[2] * cscale);
        lit = true;
    }

    sm_shift_row(buf);
    g_row_lit = lit;
    g_row_loaded = true; /* da qui il bus dei LED e' dell'interrupt */
}

/* Interrupt breve: mostra la riga gia' preparata. */
void rgb_timer1_irq(void) {
    if (!(TIMER1->IF_OF & 0x10UL)) return;
    TIMER1->CTL &= ~1UL;
    TIMER1->COUNT = 0;
    TIMER1->IF_OF = 0x10UL;

    if (g_row_loaded) {
        uint8_t prev = g_cur_row;
        uint8_t next = (uint8_t)((prev + 1U) % MATRIX_ROWS);
        /* Spegne la riga precedente, VSYNC (3 DCLK), accende la nuova solo se ha LED accesi */
        g_rgb_rows[prev].port->BS = g_rgb_rows[prev].mask;
        for (volatile int d = 0; d < 16; d++) { }
        sm_pulse_le(3);
        if (g_row_lit) g_rgb_rows[next].port->BR = g_rgb_rows[next].mask;
        g_cur_row = next;
        g_row_loaded = false;
        TIMER1->MAT0A = ROW_TICKS;
    } else {
        TIMER1->MAT0A = ROW_RETRY_TICKS; /* dati non ancora pronti: riprova a breve */
    }

    TIMER1->CTL = (1UL << 0);
    TIMER1->CTL |= (1UL << 15);
}

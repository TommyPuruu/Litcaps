#ifndef EFFECTS_H
#define EFFECTS_H

/* Motore degli effetti: nessun registro del chip, solo calcoli.
 * Lo stesso file gira nella tastiera e nell'anteprima dell'app. */
#include <stdint.h>
#include <stdbool.h>

#define FX_ROWS 5
#define FX_COLS 14

/* Luce di fondo */
enum { RGB_OFF, RGB_KEYS, RGB_BREATHING, RGB_CYCLE, RGB_WAVE, RGB_SPIRAL, RGB_PLASMA,
       RGB_RAIN, RGB_STARS, RGB_FIRE, RGB_COMET, RGB_MOON, RGB_EQ,
       RGB_WATERCOLOR, RGB_GEMS, RGB_VORTEX, RGB_RINGS, RGB_MODE_COUNT };
/* Effetto quando si scrive, sopra la luce di fondo */
enum { TYPING_NONE, TYPING_GLOW, TYPING_RIPPLE, TYPING_SPLASH, TYPING_CROSS, TYPING_LASER,
       TYPING_HEATMAP, TYPING_DARK,
       TYPING_FIREWORK, TYPING_WATER, TYPING_SWIRL, TYPING_BOLT, TYPING_SPARKS, TYPING_PRISM, TYPING_COUNT };
enum { COLOR_FIXED, COLOR_RANDOM, COLOR_RAINBOW, COLOR_COUNT };
/* Animazione di avvio */
enum { START_NONE, START_FADE, START_SWEEP, START_CENTER, START_RAINBOW, START_POP, START_WIPE, START_COUNT };
/* Colore dell'avvio: quelli del tema attivo, nessuno (scopre solo le luci), uno scelto */
enum { STARTC_THEME, STARTC_NONE, STARTC_CUSTOM, STARTC_COUNT };
/* Frecce senza Fn sui tasti a destra della barra; la freccia su' puo' stare su Shift destro o sul - */
enum { ARROWS_OFF, ARROWS_SHIFT, ARROWS_MINUS, ARROWS_COUNT };
/* Direzione delle onde */
enum { DIR_RIGHT, DIR_LEFT, DIR_DOWN, DIR_UP, DIR_OUT, DIR_IN, DIR_COUNT };
/* Equalizzatore: la stessa impostazione dice da dove partono le barre */
enum { EQ_BOTTOM, EQ_CENTER, EQ_MIRROR };
#define EQ_BANDS 14
/* Stile, nel byte "width": ogni altro valore vale EQ_MIXED */
enum { EQ_MIXED, EQ_SLOW, EQ_FAST, EQ_LOW, EQ_BASS, EQ_WAVE, EQ_HIGH, EQ_STYLE_COUNT };
/* Fila in alto: normale, invertita con i simboli su Shift, sempre invertita */
enum { TOP_NORMAL, TOP_SWAP, TOP_SWAP_ALWAYS, TOP_COUNT };

/* Impostazioni: solo byte, nello stesso ordine usato dall'app (Canale.swift).
 * I primi 14 sono quelli della versione 4.0. */
typedef struct {
    uint8_t mode;
    uint8_t brightness;    /* luce di fondo */
    uint8_t speed;
    uint8_t typing;
    uint8_t typing_rgb[3];
    uint8_t caps_rgb[3];
    uint8_t startup;
    uint8_t startup_wake;  /* ripeti l'animazione al risveglio del Mac */
    uint8_t top_row;
    uint8_t caps_hold;     /* attesa del blocco maiuscole, in passi da 5 ms */
    uint8_t fx_brightness; /* effetti di scrittura e colori dell'avvio */
    uint8_t two_colors;    /* 0 = arcobaleno, 1 = da color_a a color_b */
    uint8_t color_a[3];
    uint8_t color_b[3];
    uint8_t direction;
    uint8_t width;         /* larghezza, scia, quantita': dipende dall'effetto */
    uint8_t typing_color;
    uint8_t typing_speed;
    uint8_t typing_size;
    uint8_t typing_fade;   /* durata */
    uint8_t startup_speed;
    uint8_t startup_color; /* da qui in poi: aggiunte della 4.2 */
    uint8_t startup_rgb[3];
    uint8_t arrows;
} settings_t;

typedef uint8_t key_colors_t[FX_ROWS][FX_COLS][3];
/* Un bit per colonna: quel tasto tiene il suo colore, qualunque sia l'effetto */
typedef uint16_t key_fixed_t[FX_ROWS];

/* [riga][LED 1..14][R,G,B], gia' moltiplicati per la luminosita' (max 65025) */
extern uint16_t fx_fb[FX_ROWS][16][3];

settings_t   *settings_raw(void);
key_colors_t *key_colors_raw(void);
key_fixed_t  *key_fixed_raw(void);
void settings_defaults(void);
void settings_sanitize(void); /* corregge i valori fuori intervallo */

void fx_press(uint8_t row, uint8_t col);
void fx_play_startup(uint32_t now_ms);
/* Un passo ogni 16 ms, poi le righe si calcolano una alla volta */
void fx_frame(uint32_t now_ms, const uint16_t rows[FX_ROWS], bool usb_ready, bool asleep);
void fx_render_row(uint8_t r);
bool fx_busy(void); /* c'e' ancora un effetto di scrittura o di avvio in corso */
void fx_hsv(uint8_t h, uint8_t s, uint8_t v, uint8_t rgb[3]);

#endif /* EFFECTS_H */

/**
 * Standalone LED cube pattern player for the Raspberry Pi Pico.
 *
 * Renders the same effects as Firmware/tools/cube_demo.py directly on the
 * Pico, with no PC or serial link, and moves on to the next effect every
 * PATTERN_SECONDS seconds. Frames go out to the 512-LED WS2812 chain on
 * PIN_TX through PIO + DMA, so the next frame is rendered while the current
 * one is being sent.
 *
 * Based on the Raspberry Pi Pico ws2812 example code:
 * Copyright (c) 2020 Raspberry Pi (Trading) Ltd.
 * SPDX-License-Identifier: BSD-3-Clause
 */

#include <math.h>
#include <stdio.h>

#include "hardware/clocks.h"
#include "hardware/dma.h"
#include "hardware/pio.h"
#include "pico/rand.h"
#include "pico/stdlib.h"
#include "ws2812.pio.h"

#include "effects.h"

/* ------------------------------------------------------------------------- */
/* Settings                                                                  */
/* ------------------------------------------------------------------------- */
#define PIN_TX 21             /* WS2812 data out (same as Software/Test) */
#define PATTERN_SECONDS 15    /* time on each effect */
#define FPS 30                /* 512 LEDs take 15.4 ms to send, so 60 max */
#define BRIGHTNESS 0.3f       /* 0..1, as cube_demo.py --brightness */
#define GAMMA 2.2f            /* as cube_demo.py --gamma */
#define MAX_CURRENT_A 10.0f   /* estimated LED current limit, as --max-current */
#define MA_PER_CHANNEL 20.0f  /* WS2812 current per colour channel at full on */
#define FLIP_Z 0              /* 1: z = 0 is the top layer (as --flip-z) */
#define ROTATE_ODD_LAYERS 1   /* odd layers mounted rotated 180 degrees, as
                                 the FPGA firmware's frame_memory.sv */

/* ------------------------------------------------------------------------- */

uint32_t cube_rand32(void) { return get_rand_32(); }

static frame_t frame;
static uint32_t tx_buf[CUBE_LEDS]; /* GRB << 8, in physical chain order */
static uint8_t gamma_lut[1024];
static int dma_chan;

static PIO pio = pio0;
static const uint sm = 0;

static void ws2812_setup(void) {
    uint offset = pio_add_program(pio, &ws2812_program);
    ws2812_program_init(pio, sm, offset, PIN_TX, 800000, false);

    dma_chan = dma_claim_unused_channel(true);
    dma_channel_config c = dma_channel_get_default_config(dma_chan);
    channel_config_set_transfer_data_size(&c, DMA_SIZE_32);
    channel_config_set_read_increment(&c, true);
    channel_config_set_write_increment(&c, false);
    channel_config_set_dreq(&c, pio_get_dreq(pio, sm, true));
    dma_channel_configure(dma_chan, &c, &pio->txf[sm], tx_buf, CUBE_LEDS, false);
}

/* Wait until the previous frame has been fully sent and latched. */
static void ws2812_wait_idle(void) {
    dma_channel_wait_for_finish_blocking(dma_chan);
    while (!pio_sm_is_tx_fifo_empty(pio, sm))
        tight_loop_contents();
    /* Last word still shifting out (30 us) + WS2812 reset/latch (>280 us). */
    busy_wait_us(350);
}

static void ws2812_send(void) {
    dma_channel_set_read_addr(dma_chan, tx_buf, true);
}

/* Physical chain position of logical address z*64 + y*8 + x. */
static inline int chain_index(int x, int y, int z) {
    int pos = y * CUBE_N + x;
    if (ROTATE_ODD_LAYERS && (z & 1)) pos = CUBE_N * CUBE_N - 1 - pos;
    return z * CUBE_N * CUBE_N + pos;
}

static inline uint8_t to_byte(float c) {
    if (c <= 0.0f) return 0;
    if (c >= 1.0f) return gamma_lut[1023];
    return gamma_lut[(int)(c * 1023.0f + 0.5f)];
}

/* Float frame -> tx_buf, with gamma, brightness and current limit (the same
 * processing as cube_demo.py's Encoder). */
static void encode(void) {
    static uint8_t rgb[CUBE_LEDS][3];
    uint32_t total = 0;
    for (int x = 0; x < CUBE_N; x++)
        for (int y = 0; y < CUBE_N; y++)
            for (int z = 0; z < CUBE_N; z++) {
                rgb_t c = frame[x][y][z];
                uint8_t *p = rgb[chain_index(x, y, FLIP_Z ? CUBE_N - 1 - z : z)];
                p[0] = to_byte(c.r);
                p[1] = to_byte(c.g);
                p[2] = to_byte(c.b);
                total += p[0] + p[1] + p[2];
            }

    /* Estimated current = total / 255 * MA_PER_CHANNEL; scale down if over. */
    const uint32_t limit = (uint32_t)(MAX_CURRENT_A * 1000.0f / MA_PER_CHANNEL * 255.0f);
    uint32_t num = 1, den = 1;
    if (total > limit) {
        num = limit;
        den = total;
    }
    for (int i = 0; i < CUBE_LEDS; i++) {
        uint32_t r = rgb[i][0] * num / den, g = rgb[i][1] * num / den, b = rgb[i][2] * num / den;
        tx_buf[i] = ((g << 16) | (r << 8) | b) << 8;
    }
}

int main(void) {
    stdio_init_all();

    for (int i = 0; i < 1024; i++)
        gamma_lut[i] = (uint8_t)lroundf(powf(i / 1023.0f, GAMMA) * BRIGHTNESS * 255.0f);

    ws2812_setup();

    /* Start dark. */
    for (int i = 0; i < CUBE_LEDS; i++) tx_buf[i] = 0;
    ws2812_send();

    const uint64_t frame_us = 1000000 / FPS;
    int index = 0;
    while (true) {
        const effect_t *fx = &cube_effects[index];
        printf("%s: %s\n", fx->name, fx->description);
        if (fx->init) fx->init();

        uint64_t t0 = time_us_64(), last = t0, next_frame = t0;
        while (last - t0 < (uint64_t)PATTERN_SECONDS * 1000000) {
            uint64_t now = time_us_64();
            fx->frame((now - t0) * 1e-6f, (now - last) * 1e-6f, frame);
            last = now;

            ws2812_wait_idle();
            encode();
            ws2812_send();

            next_frame += frame_us;
            if (time_us_64() < next_frame)
                sleep_until(from_us_since_boot(next_frame));
            else
                next_frame = time_us_64(); /* running behind: don't burst */
        }
        index = (index + 1) % cube_num_effects;
    }
}

/**
 * Cube effects, ported from Firmware/tools/cube_demo.py.
 *
 * Each effect renders a float frame indexed [x][y][z] with colour channels in
 * 0..1, exactly like the Python version. z = 0 is the first layer on the chain.
 *
 * This file and effects.c have no Pico SDK dependencies so they can also be
 * built on a PC for testing (see test/).
 */
#ifndef CUBE_EFFECTS_H
#define CUBE_EFFECTS_H

#include <stdint.h>

#define CUBE_N 8
#define CUBE_LEDS (CUBE_N * CUBE_N * CUBE_N)

typedef struct {
    float r, g, b;
} rgb_t;

typedef rgb_t frame_t[CUBE_N][CUBE_N][CUBE_N];

typedef struct {
    const char *name;
    const char *description;
    void (*init)(void);                          /* reset state, may be NULL */
    void (*frame)(float t, float dt, frame_t f); /* t: seconds since init */
} effect_t;

extern const effect_t cube_effects[];
extern const int cube_num_effects;

/* Supplied by the application: 32 random bits. */
uint32_t cube_rand32(void);

#endif

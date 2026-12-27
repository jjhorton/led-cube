/**
 * Cube effects, ported from Firmware/tools/cube_demo.py (rainbow, plane, wave,
 * sphere, helix, rain, fireworks, snake). The maths follows the Python
 * versions line for line so the patterns look the same.
 */
#include "effects.h"

#include <math.h>
#include <string.h>

#define N CUBE_N
#define C ((N - 1) / 2.0f) /* cube centre */
#define TWO_PI 6.28318530718f

/* ------------------------------------------------------------------------- */
/* Helpers                                                                   */
/* ------------------------------------------------------------------------- */

/* HSV -> RGB. h in turns (wraps), s and v in 0..1. */
static rgb_t hsv(float h, float s, float v) {
    h -= floorf(h);
    float h6 = h * 6.0f;
    int i = (int)h6 % 6;
    float f = h6 - floorf(h6);
    float p = v * (1.0f - s), q = v * (1.0f - s * f), t = v * (1.0f - s * (1.0f - f));
    switch (i) {
    case 0: return (rgb_t){v, t, p};
    case 1: return (rgb_t){q, v, p};
    case 2: return (rgb_t){p, v, t};
    case 3: return (rgb_t){p, q, v};
    case 4: return (rgb_t){t, p, v};
    default: return (rgb_t){v, p, q};
    }
}

static inline float clamp01(float x) { return x < 0.0f ? 0.0f : (x > 1.0f ? 1.0f : x); }

static inline rgb_t scale(rgb_t c, float k) { return (rgb_t){c.r * k, c.g * k, c.b * k}; }

static void blank(frame_t f) { memset(f, 0, sizeof(frame_t)); }

static void fade(frame_t f, float k) {
    rgb_t *p = &f[0][0][0];
    for (int i = 0; i < CUBE_LEDS; i++) p[i] = scale(p[i], k);
}

/* Uniform float in [0, 1). */
static float frand(void) { return (cube_rand32() >> 8) * (1.0f / 16777216.0f); }
static float uniform(float a, float b) { return a + (b - a) * frand(); }
static int randrange(int n) { return (int)(frand() * n); }

/* Poisson-distributed count with mean lambda (Knuth; lambda is small here). */
static int poisson(float lambda) {
    float l = expf(-lambda), p = 1.0f;
    int k = 0;
    do {
        k++;
        p *= frand();
    } while (p > l);
    return k - 1;
}

/* Set a voxel to the per-channel max of itself and c, if it is inside the cube. */
static void plot_max(frame_t f, float px, float py, float pz, rgb_t c) {
    int x = (int)roundf(px), y = (int)roundf(py), z = (int)roundf(pz);
    if (x < 0 || x >= N || y < 0 || y >= N || z < 0 || z >= N) return;
    rgb_t *v = &f[x][y][z];
    v->r = fmaxf(v->r, c.r);
    v->g = fmaxf(v->g, c.g);
    v->b = fmaxf(v->b, c.b);
}

/* ------------------------------------------------------------------------- */
/* rainbow: rainbow flowing diagonally through the cube                      */
/* ------------------------------------------------------------------------- */
static void rainbow_frame(float t, float dt, frame_t f) {
    (void)dt;
    for (int x = 0; x < N; x++)
        for (int y = 0; y < N; y++)
            for (int z = 0; z < N; z++)
                f[x][y][z] = hsv((x + y + z) / 21.0f - t * 0.25f, 1.0f, 1.0f);
}

/* ------------------------------------------------------------------------- */
/* plane: a coloured plane sweeping back and forth along each axis in turn   */
/* ------------------------------------------------------------------------- */
static void plane_frame(float t, float dt, frame_t f) {
    (void)dt;
    int axis = (int)(t / 3.0f) % 3;
    float phase = fmodf(t, 3.0f) / 3.0f;
    float pos = (N - 1) * (0.5f - 0.5f * cosf(TWO_PI * phase));
    rgb_t colour = hsv(t * 0.1f + axis / 3.0f, 1.0f, 1.0f);
    for (int x = 0; x < N; x++)
        for (int y = 0; y < N; y++)
            for (int z = 0; z < N; z++) {
                int coord = axis == 0 ? x : (axis == 1 ? y : z);
                f[x][y][z] = scale(colour, clamp01(1.0f - fabsf(coord - pos)));
            }
}

/* ------------------------------------------------------------------------- */
/* wave: a ripple spreading out from the centre, coloured by height          */
/* ------------------------------------------------------------------------- */
static void wave_frame(float t, float dt, frame_t f) {
    (void)dt;
    for (int x = 0; x < N; x++)
        for (int y = 0; y < N; y++) {
            float r = hypotf(x - C, y - C);
            float height = C + C * sinf(r * 1.1f - t * 3.0f);
            rgb_t colour = hsv(height / N * 0.7f + t * 0.05f, 1.0f, 1.0f);
            for (int z = 0; z < N; z++)
                f[x][y][z] = scale(colour, clamp01(1.0f - fabsf(z - height)));
        }
}

/* ------------------------------------------------------------------------- */
/* sphere: concentric shells pulsing out from the centre                     */
/* ------------------------------------------------------------------------- */
static void sphere_frame(float t, float dt, frame_t f) {
    (void)dt;
    for (int x = 0; x < N; x++)
        for (int y = 0; y < N; y++)
            for (int z = 0; z < N; z++) {
                float dx = x - C, dy = y - C, dz = z - C;
                float r = sqrtf(dx * dx + dy * dy + dz * dz);
                float shells = 0.5f + 0.5f * cosf(TWO_PI * (r / 2.5f - t * 0.8f));
                shells *= shells;
                f[x][y][z] = scale(hsv(r / 8.0f + t * 0.1f, 1.0f, 1.0f), shells * shells);
            }
}

/* ------------------------------------------------------------------------- */
/* helix: a double helix spinning around the vertical axis                   */
/* ------------------------------------------------------------------------- */
static void helix_frame(float t, float dt, frame_t f) {
    (void)dt;
    static const float strands[2][2] = {{0.0f, 0.0f}, {3.14159265f, 0.5f}}; /* angle, hue */
    blank(f);
    for (int s = 0; s < 2; s++)
        for (int z = 0; z < N; z++) {
            float a = t * 2.0f + z * 0.7f + strands[s][0];
            float px = C + 3.2f * cosf(a), py = C + 3.2f * sinf(a);
            rgb_t colour = hsv(strands[s][1] + z / 24.0f + t * 0.05f, 1.0f, 1.0f);
            for (int x = 0; x < N; x++)
                for (int y = 0; y < N; y++) {
                    float w = clamp01(1.2f - hypotf(x - px, y - py));
                    if (w <= 0.0f) continue;
                    rgb_t *v = &f[x][y][z];
                    v->r = fminf(v->r + colour.r * w, 1.0f);
                    v->g = fminf(v->g + colour.g * w, 1.0f);
                    v->b = fminf(v->b + colour.b * w, 1.0f);
                }
        }
}

/* ------------------------------------------------------------------------- */
/* Persistent buffer shared by the effects that leave trails (one runs at a  */
/* time, and init() clears it).                                              */
/* ------------------------------------------------------------------------- */
static frame_t trail;

/* ------------------------------------------------------------------------- */
/* rain: raindrops falling from the top layer, leaving fading trails         */
/* ------------------------------------------------------------------------- */
#define MAX_DROPS 128

static struct {
    int x, y;
    float z, speed;
} drops[MAX_DROPS];
static int num_drops;

static void rain_init(void) {
    blank(trail);
    num_drops = 0;
}

static void rain_frame(float t, float dt, frame_t f) {
    (void)t;
    fade(trail, powf(0.6f, dt * 15.0f));
    for (int n = poisson(dt * 25.0f); n > 0 && num_drops < MAX_DROPS; n--) {
        drops[num_drops].x = randrange(N);
        drops[num_drops].y = randrange(N);
        drops[num_drops].z = N - 0.01f;
        drops[num_drops].speed = uniform(6.0f, 10.0f);
        num_drops++;
    }
    int kept = 0;
    for (int i = 0; i < num_drops; i++) {
        drops[i].z -= drops[i].speed * dt;
        if (drops[i].z >= 0.0f) {
            trail[drops[i].x][drops[i].y][(int)drops[i].z] = (rgb_t){0.1f, 0.4f, 1.0f};
            drops[kept++] = drops[i];
        }
    }
    num_drops = kept;
    memcpy(f, trail, sizeof(frame_t));
}

/* ------------------------------------------------------------------------- */
/* fireworks: rockets rise and burst into falling sparks                     */
/* ------------------------------------------------------------------------- */
#define MAX_ROCKETS 8
#define MAX_SPARKS 320
#define SPARKS_PER_BURST 40

static struct {
    float x, y, z, vz, top, hue;
} rockets[MAX_ROCKETS];
static struct {
    float x, y, z, vx, vy, vz, life, hue;
} sparks[MAX_SPARKS];
static int num_rockets, num_sparks;
static float next_launch;

static void fireworks_init(void) {
    blank(trail);
    num_rockets = num_sparks = 0;
    next_launch = 0.0f;
}

static void burst(float x, float y, float z, float hue) {
    for (int i = 0; i < SPARKS_PER_BURST && num_sparks < MAX_SPARKS; i++) {
        /* Random direction, uniform on the sphere (as normalising a Gaussian
         * vector does in the Python version), with speed 3..6. */
        float cz = uniform(-1.0f, 1.0f), a = uniform(0.0f, TWO_PI);
        float rxy = sqrtf(1.0f - cz * cz), speed = uniform(3.0f, 6.0f);
        sparks[num_sparks].x = x;
        sparks[num_sparks].y = y;
        sparks[num_sparks].z = z;
        sparks[num_sparks].vx = rxy * cosf(a) * speed;
        sparks[num_sparks].vy = rxy * sinf(a) * speed;
        sparks[num_sparks].vz = cz * speed;
        sparks[num_sparks].life = 1.0f;
        sparks[num_sparks].hue = hue + uniform(-0.05f, 0.05f);
        num_sparks++;
    }
}

static void fireworks_frame(float t, float dt, frame_t f) {
    fade(trail, powf(0.5f, dt * 8.0f));

    if (t >= next_launch && num_rockets < MAX_ROCKETS) {
        rockets[num_rockets].x = uniform(1.5f, 5.5f);
        rockets[num_rockets].y = uniform(1.5f, 5.5f);
        rockets[num_rockets].z = 0.0f;
        rockets[num_rockets].vz = uniform(9.0f, 11.0f);
        rockets[num_rockets].top = uniform(4.5f, 6.5f);
        rockets[num_rockets].hue = frand();
        num_rockets++;
        next_launch = t + uniform(0.6f, 1.4f);
    }

    int kept = 0;
    for (int i = 0; i < num_rockets; i++) {
        rockets[i].z += rockets[i].vz * dt;
        if (rockets[i].z >= rockets[i].top) {
            burst(rockets[i].x, rockets[i].y, rockets[i].z, rockets[i].hue);
        } else {
            plot_max(trail, rockets[i].x, rockets[i].y, rockets[i].z, (rgb_t){1.0f, 0.8f, 0.5f});
            rockets[kept++] = rockets[i];
        }
    }
    num_rockets = kept;

    kept = 0;
    for (int i = 0; i < num_sparks; i++) {
        sparks[i].vz -= 6.0f * dt;
        sparks[i].vx *= 0.97f;
        sparks[i].vy *= 0.97f;
        sparks[i].vz *= 0.97f;
        sparks[i].x += sparks[i].vx * dt;
        sparks[i].y += sparks[i].vy * dt;
        sparks[i].z += sparks[i].vz * dt;
        sparks[i].life -= dt * 0.9f;
        if (sparks[i].life > 0.0f) {
            plot_max(trail, sparks[i].x, sparks[i].y, sparks[i].z,
                     hsv(sparks[i].hue, 0.8f, sparks[i].life));
            if (sparks[i].z >= 0.0f) sparks[kept++] = sparks[i];
        }
    }
    num_sparks = kept;

    memcpy(f, trail, sizeof(frame_t));
}

/* ------------------------------------------------------------------------- */
/* snake: a snake wandering the cube, its tail fading through the rainbow    */
/* ------------------------------------------------------------------------- */
#define SNAKE_LEN 24

typedef struct {
    int8_t x, y, z;
} voxel_t;

static const voxel_t moves[6] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0},
                                 {0, -1, 0}, {0, 0, 1}, {0, 0, -1}};
static voxel_t body[SNAKE_LEN]; /* body[len-1] is the head */
static int body_len, snake_dir;
static float step_acc;

static void snake_init(void) {
    body[0] = (voxel_t){3, 3, 3};
    body_len = 1;
    snake_dir = 0;
    step_acc = 0.0f;
}

static int in_body(voxel_t v) {
    for (int i = 0; i < body_len; i++)
        if (body[i].x == v.x && body[i].y == v.y && body[i].z == v.z) return 1;
    return 0;
}

static void snake_step(void) {
    voxel_t head = body[body_len - 1], nxt[6];
    int weight[6], total = 0;
    for (int d = 0; d < 6; d++) {
        nxt[d] = (voxel_t){head.x + moves[d].x, head.y + moves[d].y, head.z + moves[d].z};
        int ok = nxt[d].x >= 0 && nxt[d].x < N && nxt[d].y >= 0 && nxt[d].y < N &&
                 nxt[d].z >= 0 && nxt[d].z < N && !in_body(nxt[d]);
        /* Prefer carrying straight on, but turn now and then. */
        weight[d] = ok ? (d == snake_dir ? 6 : 1) : 0;
        total += weight[d];
    }
    if (total == 0) { /* boxed in: start again */
        body[0] = (voxel_t){randrange(N), randrange(N), randrange(N)};
        body_len = 1;
        return;
    }
    int pick = randrange(total), d = 0;
    while (pick >= weight[d]) pick -= weight[d++];
    snake_dir = d;
    if (body_len == SNAKE_LEN) {
        memmove(body, body + 1, (SNAKE_LEN - 1) * sizeof(voxel_t));
        body_len--;
    }
    body[body_len++] = nxt[d];
}

static void snake_frame(float t, float dt, frame_t f) {
    step_acc += dt * 12.0f;
    while (step_acc >= 1.0f) {
        step_acc -= 1.0f;
        snake_step();
    }
    blank(f);
    for (int i = 0; i < body_len; i++) { /* i = 0 is the head */
        voxel_t v = body[body_len - 1 - i];
        float k = 1.0f - (float)i / SNAKE_LEN;
        f[v.x][v.y][v.z] = hsv(t * 0.1f + (float)i / SNAKE_LEN * 0.6f, 1.0f, k * sqrtf(k));
    }
}

/* ------------------------------------------------------------------------- */
/* Playlist (same order as cube_demo.py)                                     */
/* ------------------------------------------------------------------------- */
const effect_t cube_effects[] = {
    {"rainbow", "Rainbow flowing diagonally through the cube", NULL, rainbow_frame},
    {"plane", "A coloured plane sweeping back and forth along each axis in turn", NULL, plane_frame},
    {"wave", "A ripple spreading out from the centre, coloured by height", NULL, wave_frame},
    {"sphere", "Concentric shells pulsing out from the centre", NULL, sphere_frame},
    {"helix", "A double helix spinning around the vertical axis", NULL, helix_frame},
    {"rain", "Raindrops falling from the top layer, leaving fading trails", rain_init, rain_frame},
    {"fireworks", "Rockets rise and burst into falling sparks", fireworks_init, fireworks_frame},
    {"snake", "A snake wandering the cube, its tail fading through the rainbow", snake_init, snake_frame},
};
const int cube_num_effects = sizeof(cube_effects) / sizeof(cube_effects[0]);

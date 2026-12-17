#!/usr/bin/env python3
"""Animated demo for the 8x8x8 LED cube FPGA firmware.

Streams frames to the cube over the firmware's serial protocol:

    0x02 + 512 x (R, G, B)   WRITE_FRAME, logical address z*64 + y*8 + x
    0x03                     SHOW

The firmware maps logical addresses onto the physical chain (including the
180-degree rotation of odd layers), so this script works purely in cube
coordinates: x, y, z in 0..7, z = 0 being the first layer on the chain.

Examples:
    cube_demo.py --port /dev/ttyUSB1                  # iCEBreaker (FTDI channel B)
    cube_demo.py --port /dev/ttyUSB0                  # A7-Lite (CH340)
    cube_demo.py --port /dev/ttyUSB1 --effect wave    # one effect until Ctrl-C
    cube_demo.py --port /dev/ttyUSB1 --effect axes    # check the cube orientation
    cube_demo.py --list
    cube_demo.py --dry-run --duration 2               # no hardware: render and time it

Power: 512 WS2812s at full white can draw around 30 A. Every frame is scaled
down so its estimated current stays under --max-current (default 10 A), and
--brightness scales everything on top of that.
"""

import argparse
import math
import random
import sys
import time

import numpy as np

N = 8                   # LEDs per edge
NUM_LEDS = N * N * N
CMD_WRITE_FRAME = 0x02
CMD_SHOW = 0x03
MA_PER_CHANNEL = 20.0   # WS2812 current per colour channel at full brightness

# Voxel coordinate grids, each shape (8, 8, 8), indexed [x, y, z].
X, Y, Z = np.meshgrid(np.arange(N), np.arange(N), np.arange(N), indexing="ij")
C = (N - 1) / 2.0       # cube centre


# ---------------------------------------------------------------------------
# Colour helpers
# ---------------------------------------------------------------------------
def hsv(h, s=1.0, v=1.0):
    """Vectorised HSV -> RGB. h in turns (0..1, wraps); returns (..., 3) in 0..1."""
    h = np.asarray(h, dtype=float) % 1.0
    s = np.broadcast_to(np.asarray(s, dtype=float), h.shape)
    v = np.broadcast_to(np.asarray(v, dtype=float), h.shape)
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    r = np.choose(i, [v, q, p, p, t, v])
    g = np.choose(i, [t, v, v, q, p, p])
    b = np.choose(i, [p, p, t, v, v, q])
    return np.stack([r, g, b], axis=-1)


def blank():
    return np.zeros((N, N, N, 3))


# ---------------------------------------------------------------------------
# Effects. Each is a class with frame(t, dt) -> float array (8, 8, 8, 3) in 0..1.
# ---------------------------------------------------------------------------
EFFECTS = {}


def effect(name, demo=True):
    def register(cls):
        cls.name, cls.in_demo = name, demo
        EFFECTS[name] = cls
        return cls
    return register


@effect("axes", demo=False)
class Axes:
    """Orientation check: origin white, +x red, +y green, +z blue, far corner yellow."""

    def frame(self, t, dt):
        f = blank()
        f[1:, 0, 0] = (1, 0, 0)
        f[0, 1:, 0] = (0, 1, 0)
        f[0, 0, 1:] = (0, 0, 1)
        f[0, 0, 0] = (1, 1, 1)
        f[N - 1, N - 1, N - 1] = (1, 1, 0)
        return f


@effect("layers", demo=False)
class Layers:
    """Lights one layer (z) at a time, colour-coded, one per second."""

    def frame(self, t, dt):
        f = blank()
        z = int(t) % N
        f[:, :, z] = hsv(z / N)
        return f


@effect("rainbow")
class Rainbow:
    """Rainbow flowing diagonally through the cube."""

    def frame(self, t, dt):
        return hsv((X + Y + Z) / 21.0 - t * 0.25)


@effect("plane")
class Plane:
    """A coloured plane sweeping back and forth along each axis in turn."""

    def frame(self, t, dt):
        axis = int(t / 3) % 3
        phase = (t % 3) / 3
        pos = (N - 1) * (0.5 - 0.5 * math.cos(2 * math.pi * phase))
        coord = (X, Y, Z)[axis]
        glow = np.clip(1 - np.abs(coord - pos), 0, 1)
        return hsv(np.full(X.shape, t * 0.1 + axis / 3)) * glow[..., None]


@effect("wave")
class Wave:
    """A ripple spreading out from the centre, coloured by height."""

    def frame(self, t, dt):
        r = np.hypot(X - C, Y - C)
        height = C + C * np.sin(r * 1.1 - t * 3.0)
        glow = np.clip(1 - np.abs(Z - height), 0, 1)
        return hsv(height / N * 0.7 + t * 0.05) * glow[..., None]


@effect("sphere")
class Sphere:
    """Concentric shells pulsing out from the centre."""

    def frame(self, t, dt):
        r = np.sqrt((X - C) ** 2 + (Y - C) ** 2 + (Z - C) ** 2)
        shells = 0.5 + 0.5 * np.cos(2 * math.pi * (r / 2.5 - t * 0.8))
        return hsv(r / 8 + t * 0.1) * (shells ** 4)[..., None]


@effect("helix")
class Helix:
    """A double helix spinning around the vertical axis."""

    def frame(self, t, dt):
        f = blank()
        for strand, colour in ((0.0, 0.0), (math.pi, 0.5)):
            for z in range(N):
                a = t * 2.0 + z * 0.7 + strand
                x, y = C + 3.2 * math.cos(a), C + 3.2 * math.sin(a)
                d = np.hypot(X[:, :, z] - x, Y[:, :, z] - y)
                f[:, :, z] += hsv(np.full((N, N), colour + z / 24 + t * 0.05)) * \
                    np.clip(1.2 - d, 0, 1)[..., None]
        return np.clip(f, 0, 1)


@effect("rain")
class Rain:
    """Raindrops falling from the top layer, leaving fading trails."""

    def __init__(self):
        self.drops = []
        self.buf = blank()

    def frame(self, t, dt):
        self.buf *= 0.6 ** (dt * 15)
        for _ in range(np.random.poisson(dt * 25)):
            self.drops.append([random.randrange(N), random.randrange(N), N - 0.01,
                               random.uniform(6, 10)])
        for d in self.drops:
            d[2] -= d[3] * dt
            if d[2] >= 0:
                self.buf[d[0], d[1], int(d[2])] = (0.1, 0.4, 1.0)
        self.drops = [d for d in self.drops if d[2] >= 0]
        return self.buf.copy()


@effect("fireworks")
class Fireworks:
    """Rockets rise and burst into falling sparks."""

    def __init__(self):
        self.rockets, self.sparks = [], []
        self.buf = blank()
        self.next_launch = 0.0

    def frame(self, t, dt):
        self.buf *= 0.5 ** (dt * 8)
        if t >= self.next_launch:
            self.rockets.append({"p": np.array([random.uniform(1.5, 5.5),
                                                random.uniform(1.5, 5.5), 0.0]),
                                 "vz": random.uniform(9, 11),
                                 "top": random.uniform(4.5, 6.5),
                                 "hue": random.random()})
            self.next_launch = t + random.uniform(0.6, 1.4)
        for r in self.rockets:
            r["p"][2] += r["vz"] * dt
            if r["p"][2] >= r["top"]:
                for _ in range(40):
                    v = np.random.normal(size=3)
                    v *= random.uniform(3, 6) / np.linalg.norm(v)
                    self.sparks.append({"p": r["p"].copy(), "v": v, "life": 1.0,
                                        "hue": r["hue"] + random.uniform(-0.05, 0.05)})
                r["done"] = True
            else:
                self._plot(r["p"], (1, 0.8, 0.5))
        self.rockets = [r for r in self.rockets if not r.get("done")]
        for s in self.sparks:
            s["v"][2] -= 6 * dt
            s["v"] *= 0.97
            s["p"] += s["v"] * dt
            s["life"] -= dt * 0.9
            if s["life"] > 0:
                self._plot(s["p"], hsv(s["hue"], 0.8, s["life"]))
        self.sparks = [s for s in self.sparks if s["life"] > 0 and s["p"][2] >= 0]
        return np.clip(self.buf, 0, 1)

    def _plot(self, p, colour):
        x, y, z = (int(round(c)) for c in p)
        if 0 <= x < N and 0 <= y < N and 0 <= z < N:
            self.buf[x, y, z] = np.maximum(self.buf[x, y, z], colour)


@effect("snake")
class Snake:
    """A snake wandering the cube, its tail fading through the rainbow."""

    MOVES = [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]

    def __init__(self):
        self.body = [(3, 3, 3)]
        self.dir = (1, 0, 0)
        self.length = 24
        self.step_acc = 0.0

    def frame(self, t, dt):
        self.step_acc += dt * 12
        while self.step_acc >= 1:
            self.step_acc -= 1
            self._step()
        f = blank()
        for i, (x, y, z) in enumerate(reversed(self.body)):
            fade = 1 - i / self.length
            f[x, y, z] = hsv(t * 0.1 + i / self.length * 0.6, 1, fade ** 1.5)
        return f

    def _step(self):
        head = self.body[-1]
        options = []
        for d in self.MOVES:
            nxt = tuple(h + s for h, s in zip(head, d))
            if all(0 <= c < N for c in nxt) and nxt not in self.body[-self.length:]:
                # Prefer carrying straight on, but turn now and then.
                options += [(d, nxt)] * (6 if d == self.dir else 1)
        if not options:                       # boxed in: start again
            self.body = [(random.randrange(N), random.randrange(N), random.randrange(N))]
            return
        self.dir, nxt = random.choice(options)
        self.body = (self.body + [nxt])[-self.length:]


# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------
class Encoder:
    """Float frame -> protocol bytes, with brightness, gamma and current limit."""

    def __init__(self, brightness, max_current_a, gamma, flip_z):
        self.brightness = brightness
        self.max_current_ma = max_current_a * 1000.0
        self.gamma = gamma
        self.flip_z = flip_z
        self.limited = 0

    def encode(self, frame):
        f = np.clip(frame, 0, 1) ** self.gamma * self.brightness
        if self.flip_z:
            f = f[:, :, ::-1]
        current = f.sum() * MA_PER_CHANNEL
        if current > self.max_current_ma:
            f *= self.max_current_ma / current
            self.limited += 1
        # Logical address z*64 + y*8 + x: order the array as [z][y][x].
        data = np.rint(f * 255).astype(np.uint8).transpose(2, 1, 0, 3).reshape(NUM_LEDS * 3)
        return bytes([CMD_WRITE_FRAME]) + data.tobytes() + bytes([CMD_SHOW])


class NullSink:
    def write(self, data):
        return len(data)

    def close(self):
        pass


def open_output(args):
    if args.dry_run:
        return NullSink()
    try:
        import serial
    except ImportError:
        sys.exit("pyserial is required: pip install pyserial")
    return serial.Serial(args.port, args.baud, write_timeout=2)


def run(args):
    if args.effect == "all":
        playlist = [n for n, cls in EFFECTS.items() if cls.in_demo]
    else:
        playlist = [args.effect]
    one_effect = len(playlist) == 1
    duration = args.duration if args.duration is not None else (None if one_effect else 12.0)

    enc = Encoder(args.brightness, args.max_current, args.gamma, args.flip_z)
    out = open_output(args)
    frame_period = 1.0 / args.fps
    frames = 0
    started = time.monotonic()
    print(f"Output: {'dry run' if args.dry_run else args.port + ' @ ' + str(args.baud)} baud, "
          f"{args.fps} fps, brightness {args.brightness}, limit {args.max_current} A")
    try:
        while True:
            for name in playlist:
                fx = EFFECTS[name]()
                print(f"  {name}: {EFFECTS[name].__doc__.strip()}")
                t0 = last = time.monotonic()
                next_frame = t0
                while duration is None or last - t0 < duration:
                    now = time.monotonic()
                    out.write(enc.encode(fx.frame(now - t0, now - last)))
                    last = now
                    frames += 1
                    next_frame += frame_period
                    delay = next_frame - time.monotonic()
                    if delay > 0:
                        time.sleep(delay)
                    else:
                        next_frame = time.monotonic()     # running behind: don't burst
            if one_effect or not args.loop:
                break
    except KeyboardInterrupt:
        pass
    finally:
        out.write(enc.encode(blank()))                    # leave the cube dark
        out.close()
        elapsed = time.monotonic() - started
        print(f"Sent {frames} frames in {elapsed:.1f} s ({frames / max(elapsed, 1e-9):.1f} fps)"
              + (f", current-limited {enc.limited} frames" if enc.limited else ""))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0],
                                 formatter_class=argparse.RawDescriptionHelpFormatter,
                                 epilog=__doc__.split("\n\n", 1)[1])
    ap.add_argument("--port", help="serial port, e.g. /dev/ttyUSB1")
    ap.add_argument("--baud", type=int, default=1_000_000,
                    help="must match the firmware BAUD (default 1000000)")
    ap.add_argument("--effect", default="all",
                    help="effect name, or 'all' for the demo playlist (default)")
    ap.add_argument("--duration", type=float,
                    help="seconds per effect (default 12 in the playlist, forever for one effect)")
    ap.add_argument("--loop", action="store_true", help="repeat the playlist until Ctrl-C")
    ap.add_argument("--fps", type=float, default=30.0,
                    help="frame rate (1 Mbaud allows up to ~60)")
    ap.add_argument("--brightness", type=float, default=0.3, help="0..1 (default 0.3)")
    ap.add_argument("--max-current", type=float, default=10.0,
                    help="estimated LED current limit in amps (default 10)")
    ap.add_argument("--gamma", type=float, default=2.2, help="gamma correction (default 2.2)")
    ap.add_argument("--flip-z", action="store_true",
                    help="treat z = 0 as the top layer instead of the bottom")
    ap.add_argument("--dry-run", action="store_true",
                    help="render without a serial port (for testing)")
    ap.add_argument("--list", action="store_true", help="list effects and exit")
    args = ap.parse_args()

    if args.list:
        for name, cls in EFFECTS.items():
            tag = "" if cls.in_demo else "  (not in playlist)"
            print(f"{name:10s} {cls.__doc__.strip()}{tag}")
        return
    if args.effect != "all" and args.effect not in EFFECTS:
        ap.error(f"unknown effect '{args.effect}' (see --list)")
    if not args.dry_run and not args.port:
        ap.error("--port is required (or use --dry-run)")
    if not 0 < args.brightness <= 1:
        ap.error("--brightness must be in (0, 1]")
    run(args)


if __name__ == "__main__":
    main()

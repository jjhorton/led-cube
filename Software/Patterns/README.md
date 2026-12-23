# Standalone cube patterns (Raspberry Pi Pico)

Runs the demo effects from `Firmware/tools/cube_demo.py` directly on the Pico —
no PC or serial link needed — switching to the next effect every 15 seconds:

rainbow → plane → wave → sphere → helix → rain → fireworks → snake → (repeat)

The WS2812 chain is driven from GPIO 21 (same as `Software/Test`) using PIO + DMA
at 30 fps. Brightness (0.3), gamma (2.2) and the 10 A current limit match the
Python script's defaults; change them at the top of `main.c`. The current
pattern name is printed over USB serial.

`ROTATE_ODD_LAYERS` maps cube coordinates onto the chain the same way as the
FPGA firmware (odd layers mounted rotated 180°). Set it to 0 if your patterns
look scrambled on odd layers, and `FLIP_Z` to 1 if the cube is upside down.

## Build

```bash
mkdir build && cd build
PICO_SDK_PATH=/path/to/pico-sdk cmake ..
make
```

Flash `build/cube_patterns.uf2` by holding BOOTSEL while plugging in the Pico
and copying the file onto the drive that appears.

The effects (`effects.c`) have no Pico SDK dependencies, so they can also be
compiled on a PC to check them against the Python versions.

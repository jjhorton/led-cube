# WS2812 smoke test (Raspberry Pi Pico)

A simple test program for checking that the full 512-LED chain is wired up and
working. It is based on the Pico SDK's `pio_ws2812` example, and drives the
chain from GPIO 21 at 800 kHz using PIO. Unlike
[`Software/Patterns`](../Patterns), it has no brightness or current limit.

It repeats this sequence forever:

1. **All on**: every LED is set to dim yellow for 1 second.
2. **Fill**: a bar grows along the chain from the first LED to the last, fading
   from green to red. This takes about 25 seconds and shows where the chain
   stops if a connection is broken.
3. **Random**: 50 frames of random colours, 0.2 s each.
4. **Layer sweep**: each of the 8 layers lights red in turn, from the first
   layer on the chain to the last, 0.5 s each.

"WS2812 Smoke Test" is printed over USB serial at startup.

## Build

```bash
mkdir build && cd build
PICO_SDK_PATH=/path/to/pico-sdk cmake ..
make
```

Flash `build/pio_ws2812.uf2` by holding BOOTSEL while plugging in the Pico,
then copying the file onto the drive that appears. CI also builds the file and
attaches it to each run of the **Build Software for RP2040** workflow as the
`RP_Pico_Files` artifact.

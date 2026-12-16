# LED Cube FPGA Firmware

Board-agnostic SystemVerilog for driving the 8x8x8 WS2812 RGB LED cube from an
FPGA. Pixel data arrives over a UART, is held in a triple-buffered framebuffer,
and is continuously refreshed onto one or more WS2812 chains.

Everything FPGA-related lives in this folder. It is built from the top-level
`Makefile` and tested with Verilator.

```
            uart_rx                                                led_dout[NUM_CHAINS-1:0]
               |                                                          ^
        +------v------+  wr_en/addr/data  +--------------+  rd_idx  +-----+---------+
        |  serial_rx  |------------------>| frame_memory |<---------| ws2812_driver |
        |  (uart_rx)  |------ show ------>|  (3 banks)   |--------->|  (ws2812_tx)  |
        +-------------+                   +--------------+  rd_data +---------------+
                                                 ^                          |
                                                 +------- frame_sync -------+
                                     led_cube_top
```

## Layout

| Path | Contents |
|------|----------|
| `rtl/led_cube_top.sv`  | Top level that connects the three subsystems |
| `rtl/serial_rx.sv`     | **Serial receiver** subsystem: UART + command parser |
| `rtl/uart_rx.sv`       | 8N1 UART receiver (used by `serial_rx`) |
| `rtl/frame_memory.sv`  | **Memory controller** subsystem: triple-buffered framebuffer |
| `rtl/ws2812_driver.sv` | **WS2812 driver** subsystem: frame sequencing for N parallel chains |
| `rtl/ws2812_tx.sv`     | Single-chain WS2812 serialiser (used by `ws2812_driver`) |
| `tb/`                  | Verilator C++ testbenches, one per subsystem plus end-to-end |
| `tb/common/tb_common.h`| Shared WS2812 waveform decoder/checker, UART model, sim helpers |
| `build/`               | Generated output (git-ignored) |

The RTL uses no vendor primitives. It needs a synchronous active-high reset,
and the block RAMs are inferred. Board-specific files (PLL, reset synchroniser,
pin constraints) are intended to go in `boards/<board>/`, with a wrapper that
instantiates `led_cube_top`.

## Building

Requirements: Verilator 5.x, a C++ compiler and GNU Make. Yosys is only needed for `make synth`.

```bash
make                 # lint + all testbenches
make lint
make test
make list            # testbench variants
make test-led_cube_top_8ch
make waves                       # serial + WS2812 testbenches with VCDs in build/waves/
make wave-serial_rx_1m           # one testbench with a VCD: build/waves/serial_rx_1m.vcd
make view-ws2812_tx_12mhz        # same, then open it in GTKWave
make synth                       # generic Yosys synthesis check
make synth SYNTH_ARCH=ice40      # resource estimate with synth_ice40 (also ecp5, gowin, xilinx...)
make synth NUM_CHAINS=8 CLK_HZ=48000000
make clean
```

## Parameters (`led_cube_top`)

| Parameter | Default | Meaning |
|-----------|---------|---------|
| `CLK_HZ`     | 12 000 000 | System clock. All timing is derived from this; keep it at least about 8 MHz |
| `BAUD`       | 1 000 000  | UART baud rate (needs `CLK_HZ >= 4*BAUD`; 8x or more recommended) |
| `NUM_LEDS`   | 512        | Total LEDs |
| `NUM_CHAINS` | 1          | Parallel WS2812 outputs. `NUM_LEDS/NUM_CHAINS` must be a power of two. The cube is wired as a single chain |
| `LAYER_LEDS` | 64         | LEDs per layer (one 8x8 panel) |
| `ROTATE_ODD_LAYERS` | 1   | Odd layers' panels are mounted rotated by 180° (see below) |
| `RESET_US`   | 300        | Latch (reset) low time after each frame; WS2812B parts need at least 280 µs |
| `TIMEOUT_US` | 1000       | Serial parser returns to idle after this long without a byte |

## Cube wiring and pixel addresses

The cube's data lines run through all 8 layers as **one chain of 512 LEDs**.
Each layer's panel is rotated by 180° relative to the one below it. So on every
odd layer (1, 3, 5, 7) the LEDs run in reverse order along the chain: the 1st
and 64th LEDs swap positions from one layer to the next.

Hosts don't need to know this. Pixel addresses sent over serial are
**logical cube coordinates**:

```
address = z * 64 + y * 8 + x        (z = layer, 0 = first layer on the chain)
```

`frame_memory` converts each address to its position along the chain:

| Layer | Chain position |
|-------|----------------|
| even (0, 2, 4, 6) | `z*64 + pos` |
| odd (1, 3, 5, 7)  | `z*64 + (63 - pos)` |

For example, logical 64 (layer 1, first LED) is the 128th LED along the chain
(position 127), and logical 127 is position 64.

Set `ROTATE_ODD_LAYERS=0` for a cube wired with every panel facing the same
way.

Refresh rate (from simulation): about 64 Hz with 1 chain, about 455 Hz with 8 chains.

## Serial protocol

8N1 UART. Multi-byte addresses are big-endian. Colours are sent as R, G, B; the
driver converts them to the WS2812's GRB order.

| Bytes | Command | Effect |
|-------|---------|--------|
| `01 AH AL R G B`    | SET_PIXEL   | Write one pixel at address `AH:AL` (addresses ≥ NUM_LEDS are ignored) |
| `02` + `R G B` × NUM_LEDS | WRITE_FRAME | Write every pixel, starting at address 0 |
| `03`                | SHOW        | Display what has been written. Takes effect at the next frame boundary |

Unknown command bytes are ignored. If the host pauses for longer than
`TIMEOUT_US`, the parser resynchronises.

A full frame is 1 538 bytes, which takes about 15 ms at 1 Mbaud.

## Memory controller behaviour

`frame_memory` rotates three banks between three roles: **front** (being
displayed), **ready** (shown but waiting for a frame boundary) and **write**
(receiving pixels).

- **SHOW** makes the write bank the ready bank.
- **At the start of each vertical blank** (`frame_sync` from the driver), a ready bank becomes the front bank.
- **Writes never touch the displayed frame**, so there is no tearing, and the UART never has to wait.
- **A second SHOW before the frame boundary replaces the pending frame.** That frame is dropped, not queued.
- **The bank handed back for writing holds an older frame, not the one on screen.** For animation, send a complete frame (WRITE_FRAME) before each SHOW.

## Testbenches

| Variant | What it checks |
|---------|----------------|
| `ws2812_tx_12mhz`, `ws2812_tx_100mhz` | Pixel data, WS2812B bit timing (T0H/T1H/T0L/T1L ±150 ns), latch at least 280 µs, back-to-back frames |
| `serial_rx_1m`, `serial_rx_115k` | SET_PIXEL / WRITE_FRAME / SHOW, garbage bytes, out-of-range addresses, timeout resync |
| `frame_memory_1ch`, `frame_memory_8ch` | Triple-buffer rotation, no writes to the front bank, logical-to-chain mapping with odd layers rotated, including a fixed table of known positions |
| `frame_memory_linear` | The same checks with `ROTATE_ODD_LAYERS=0` |
| `led_cube_top_1ch`, `led_cube_top_8ch` | End to end: UART frames in, every chain decoded in wiring order, no torn frames, ends on the last frame |

## Waveforms

`make wave-<test>` builds a traced copy of a testbench in `build/sim-trace/`,
runs it, and writes every signal in the design to `build/waves/<test>.vcd`.
`make waves` does this for the serial and WS2812 testbenches. The normal
`make test` runs are built without tracing, so they stay fast.

VCD timestamps are real time, based on `CLK_HZ`, with 1 ps resolution. This
means WS2812 pulse widths and UART bit times can be measured directly in a
waveform viewer. For example, at 12 MHz the WS2812 high times are 417 ns and
833 ns.

A traced testbench binary also accepts `+vcd=<path>` to write the dump
somewhere else.

Approximate VCD sizes:

| Test | VCD size |
|------|---------:|
| `ws2812_tx_12mhz`     |   2 MB |
| `ws2812_tx_100mhz`    |  21 MB |
| `serial_rx_1m`        |  11 MB |
| `serial_rx_115k`      |  96 MB |
| `frame_memory_*`      | < 1 MB each |
| `led_cube_top_1ch`    |  46 MB |
| `led_cube_top_8ch`    | 154 MB |

## Resource estimates (Yosys `synth_ice40`, 12 MHz, 1 Mbaud)

| NUM_CHAINS | LUT4 | SB_RAM40_4K |
|-----------:|-----:|------------:|
| 1 | 322  | 12 |
| 8 | 1386 | 16 |

The 8-chain build does not fit an iCE40 HX1K (1280 LUTs), because each chain
currently has its own timing counters.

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
| `boards/<board>/`      | Board wrapper, pin constraints and build script for each target board |
| `boards/common/`       | Power-on reset and LED pulse helpers shared by the board wrappers |
| `tb/`                  | Verilator C++ testbenches, one per subsystem plus end-to-end |
| `tools/cube_demo.py`   | Python demo that streams animated effects to the cube over serial |
| `tb/common/tb_common.h`| Shared WS2812 waveform decoder/checker, UART model, sim helpers |
| `build/`               | Generated output (git-ignored) |

The RTL in `rtl/` uses no vendor primitives. It needs a synchronous
active-high reset, and the block RAMs are inferred. Everything board-specific
(clock, reset, pins, status LEDs, toolchain) lives in `boards/<board>/`, in a
wrapper that instantiates `led_cube_top`.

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

## Boards

| | iCEBreaker | MicroPhase A7-Lite |
|---|---|---|
| FPGA | Lattice iCE40UP5K-SG48 | Xilinx Artix-7 XC7A35T-FGG484-1 |
| Clock | 12 MHz (pin 35) | 50 MHz (J19) |
| UART in (1 Mbaud 8N1) | on-board FTDI, pin 6 | on-board CH340E, U2 |
| **Cube data out** | **PMOD2 pin 1 (FPGA pin 27)** | **F13** (expansion header) |
| Reset | power-on, plus hold the user button | power-on |
| Heartbeat LED (toggles every 32 frames) | green LED | M18 |
| UART error LED (0.1 s per framing error) | red LED | N18 |
| Toolchain | Yosys + nextpnr-ice40 + icepack | Vivado (default) or openXC7 (`A7_FLOW=openxc7`) |
| Programmer | `iceprog` | `openFPGALoader -c ft232` |
| Resources | 542 of 5280 LCs, 12 of 30 BRAM, Fmax 44 MHz | Vivado: 200 LUTs, 231 FFs, 1.5 of 50 BRAM, +14.4 ns slack. openXC7: 464 LUTs, 257 FFs, 3 RAMB18, Fmax 197 MHz |

```bash
make board-icebreaker      # build/boards/icebreaker/icebreaker.bin
make prog-icebreaker       # build, then program with iceprog
make board-a7lite          # Vivado: build/boards/a7lite-vivado/a7lite.bit (+ reports)
make board-a7lite A7_FLOW=openxc7   # openXC7: build/boards/a7lite-openxc7/a7lite.bit
make prog-a7lite           # build, then program with openFPGALoader (also takes A7_FLOW)
make boards                # iCEBreaker + A7-Lite (with A7_FLOW)
make chipdb                # just the openXC7 chip database (one-off)
```

The iCEBreaker build uses `nextpnr-ice40` from `PATH`; override with
`NEXTPNR_ICE40=...`.

The A7-Lite has two toolchains, chosen with `A7_FLOW`. Each builds into its own
directory. Choose the programmer cable with `A7_CABLE=...`.

- **Vivado** (`A7_FLOW=vivado`, the default) uses `vivado` from `PATH`, or the
  newest `/tools/Xilinx/Vivado/*/bin/vivado` if it isn't on `PATH`. Override
  with `VIVADO=...`. The build fails if timing is not met.
- **openXC7** (`A7_FLOW=openxc7`) runs Yosys `synth_xilinx`, then
  nextpnr-xilinx, then `fasm2frames` and `xc7frames2bit`.
  - **Install:** openXC7 is not in the Snap Store. Download
    `openxc7_0.8.2_amd64.snap` from the
    [openXC7-snap releases](https://github.com/openXC7/openXC7-snap/releases),
    then run `sudo snap install --dangerous --classic openxc7_0.8.2_amd64.snap`.
    Tools are found by their plain names (for example `nextpnr-xilinx`, if
    you've added snap aliases), otherwise as `openxc7.<tool>`.
  - **Chip database:** generated from the Project X-Ray data into
    `build/chipdb/` the first time it's needed. That takes about 1.5 minutes
    and 2 GB of RAM, and gives a 92 MB file. After that, builds take seconds.
  - **Timing:** nextpnr-xilinx's timing analysis is less thorough than
    Vivado's, so treat the Vivado result as the reference.

Constraints: `boards/a7lite/a7lite.xdc` (pins and clock) is shared by both
flows, so it stays in the simple form nextpnr-xilinx can read.
Vivado-only settings (configuration voltage, compression, drive strength,
false paths) are in `a7lite_vivado.xdc`, which `build.tcl` loads.

### CI bitstreams

The **Build FPGA Bitstreams** GitHub workflow
(`.github/workflows/firmware-bitstreams.yml`) builds both open-source flows on
every pull request or `master` push that touches `Firmware/`. It uploads the
results as workflow artifacts:

- **`icebreaker-bitstream`**: `icebreaker.bin` and the build logs, built with
  the OSS CAD Suite.
- **`a7lite-openxc7-bitstream`**: `a7lite.bit` and the build logs, built with
  the openXC7 0.8.2 release snap. The chip database is cached between runs.

The Vivado flow is not run in CI.

`make lint` also lints both board wrappers. To change a board's UART speed,
set the `BAUD` parameter in its `*_top.sv`.

Note: on the iCEBreaker, PMOD2 pin 1 is shared with LED1 on the snap-off
button/LED board. If that board is attached, LED1 flickers with the cube data.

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

## Demo script

`tools/cube_demo.py` streams animations to the cube using the protocol above,
sending a full WRITE_FRAME then SHOW each frame. It needs Python 3 with
`numpy` and `pyserial`.

```bash
tools/cube_demo.py --port /dev/ttyUSB1              # iCEBreaker (FTDI channel B): demo playlist
tools/cube_demo.py --port /dev/ttyUSB0 --loop       # A7-Lite (CH340): playlist, repeating
tools/cube_demo.py --port /dev/ttyUSB1 --effect wave
tools/cube_demo.py --port /dev/ttyUSB1 --effect axes   # check orientation first
tools/cube_demo.py --list
tools/cube_demo.py --dry-run --duration 2           # no hardware
```

| Effect | |
|--------|---|
| `rainbow`   | Rainbow flowing diagonally through the cube |
| `plane`     | A plane sweeping back and forth along each axis in turn |
| `wave`      | A ripple spreading out from the centre, coloured by height |
| `sphere`    | Concentric shells pulsing out from the centre |
| `helix`     | A double helix spinning around the vertical axis |
| `rain`      | Raindrops falling with fading trails |
| `fireworks` | Rockets rise and burst into falling sparks |
| `snake`     | A snake wandering the cube with a rainbow tail |
| `axes`      | Orientation check: origin white, +x red, +y green, +z blue (not in the playlist) |
| `layers`    | One layer at a time, colour-coded (not in the playlist) |

**Check orientation first.** Run `axes` before the playlist, and look for:

- **Bottom layer:** the white origin and the red and green axes should be on
  the bottom layer, with the blue axis rising from the white corner. If
  they're on the top layer, add `--flip-z`.
- **Straight lines:** each axis should be a straight line on every layer. If
  a line zig-zags, the layer rotation setting (`ROTATE_ODD_LAYERS`) doesn't
  match the wiring.

**Power.** 512 WS2812s at full white can draw around 30 A. The script
estimates each frame's current at 20 mA per colour channel and scales the
frame down to stay under `--max-current`, which defaults to 10 A. Set it to
suit your power supply. `--brightness` (default 0.3) and gamma correction
(default 2.2) are applied first.

The playlist runs each effect for 12 s by default (`--duration`); a single
effect runs until Ctrl-C. Frames are sent at 30 fps by default (`--fps`).
1 Mbaud allows up to about 60 fps. On exit the script blanks the cube.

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

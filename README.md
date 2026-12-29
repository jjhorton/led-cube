# LED Cube

An 8×8×8 RGB LED cube: 512 individually addressable WS2812 LEDs on 8 stacked
layer boards, with a Raspberry Pi Pico controller board underneath.

![3D model of the assembled LED cube](Hardware/3D/led-cube-assembly.png)

## Overview

- **Cube layers**: each layer is a PCB with an 8×8 grid of 64 WS2812 LEDs. The
  8 layers stack on 20 mm standoffs, which also carry power and data between
  the boards. All 512 LEDs form one data chain, and every other layer is
  mounted rotated by 180°.
- **Controller board**: a base board built around a Raspberry Pi Pico, which
  drives the LED chain (from GPIO 21 in the Pico software).
- **Base case**: a 3D printed case for the controller board, the same size as
  a layer board, that forms the bottom of the cube. The first set of standoffs
  screws through the controller into the case, anchoring the whole stack. See
  [`Hardware/case`](Hardware/case/README.md) for printing and assembly.
- **Two ways to drive the cube**:
  - **Standalone Pico**: [`Software/Patterns`](Software/Patterns) runs a
    playlist of animated effects on the Pico itself, with no PC needed.
  - **FPGA over serial**: [`Firmware`](Firmware) is SystemVerilog for an
    iCEBreaker or MicroPhase A7-Lite FPGA board. It takes pixel data from a PC
    over a 1 Mbaud UART, and
    [`Firmware/tools/cube_demo.py`](Firmware/tools/cube_demo.py) streams the
    same effects to it.

> **Power:** 512 LEDs at full white can draw around 30 A. The pattern code
> limits brightness and current (10 A by default), so size your supply to match.

## Repository layout

| Folder | Contents |
| --- | --- |
| [`Hardware/cube`](Hardware/cube) | KiCad project for the LED layer board |
| [`Hardware/controller`](Hardware/controller) | KiCad project for the Pico controller board |
| [`Hardware/case`](Hardware/case) | OpenSCAD model and printable STLs for the base case ([README](Hardware/case/README.md)) |
| [`Hardware/3D`](Hardware/3D) | FreeCAD scripts that build the assembled 3D model, with or without the case, plus the rendered preview |
| [`Hardware/case`](Hardware/case) | 3D printed base case for the controller: OpenSCAD source and STLs ([README](Hardware/case/README.md)) |
| [`Software/Patterns`](Software/Patterns) | Standalone pattern player for the Pico ([README](Software/Patterns/README.md)) |
| [`Software/Test`](Software/Test) | WS2812 smoke test for the Pico ([README](Software/Test/README.md)) |
| [`Firmware`](Firmware) | FPGA driver, testbenches, board files and the Python demo script ([README](Firmware/README.md)) |
| [`kibot.yml`](kibot.yml) | KiBot configuration for the fabrication outputs |

## Continuous Integration

Every build runs in GitHub Actions, and its outputs are attached to each run
as workflow artifacts:

- **Boards**: [KiBot](https://github.com/INTI-CMNB/KiBot) generates the
  fabrication files (Gerbers, BOM, schematics) for both boards.
- **3D model**: FreeCAD stacks the boards into an assembled model (FreeCAD and
  STEP files). The render above is regenerated and committed whenever a board
  layout changes. A second version with the 3D printed base case is built
  alongside it (`Cube_3D_Model_With_Case`), but not committed, so the render
  above shows only the PCBs.
- **Pico software**: the test and pattern programs are built against the Pico
  SDK, giving `.uf2` files ready to flash.
- **FPGA firmware**: the testbenches run in Verilator, and bitstreams for both
  FPGA boards are built with the open-source toolchains.

| Area | Build | Status |
| --- | --- | --- |
| Hardware | LED cube layer fabrication files | [![Build Hardware Fabrication Files](https://github.com/jjhorton/led-cube/actions/workflows/hardware.yml/badge.svg?branch=master)](https://github.com/jjhorton/led-cube/actions/workflows/hardware.yml) |
| Hardware | Controller board fabrication files | [![Build Controller Fabrication Files](https://github.com/jjhorton/led-cube/actions/workflows/controller.yml/badge.svg?branch=master)](https://github.com/jjhorton/led-cube/actions/workflows/controller.yml) |
| Hardware | 3D model (FreeCAD) | [![Build Cube 3D Model](https://github.com/jjhorton/led-cube/actions/workflows/cube-3d.yml/badge.svg?branch=master)](https://github.com/jjhorton/led-cube/actions/workflows/cube-3d.yml) |
| Software | Pico test and pattern programs | [![Build Software for RP2040](https://github.com/jjhorton/led-cube/actions/workflows/software.yml/badge.svg?branch=master)](https://github.com/jjhorton/led-cube/actions/workflows/software.yml) |
| Firmware | FPGA lint and Verilator testbenches | [![Test FPGA Firmware](https://github.com/jjhorton/led-cube/actions/workflows/firmware.yml/badge.svg?branch=master)](https://github.com/jjhorton/led-cube/actions/workflows/firmware.yml) |
| Firmware | FPGA bitstreams (iCEBreaker, A7-Lite) | [![Build FPGA Bitstreams](https://github.com/jjhorton/led-cube/actions/workflows/firmware-bitstreams.yml/badge.svg?branch=master)](https://github.com/jjhorton/led-cube/actions/workflows/firmware-bitstreams.yml) |

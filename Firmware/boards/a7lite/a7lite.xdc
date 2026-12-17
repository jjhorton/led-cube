## MicroPhase A7-Lite (XC7A35T-FGG484) pins used by the LED cube controller.
##
## Shared by the Vivado and openXC7 (nextpnr-xilinx) flows, so keep to the
## compact form nextpnr-xilinx understands: set_property -dict {...} [get_ports {name}]
## and create_clock. Vivado-only settings live in a7lite_vivado.xdc.

## 50 MHz system clock
set_property -dict {PACKAGE_PIN J19 IOSTANDARD LVCMOS33} [get_ports {clk}]
create_clock -period 20.000 -name clk [get_ports {clk}]

## UART from the CH340E USB-serial converter (FPGA receive)
set_property -dict {PACKAGE_PIN U2 IOSTANDARD LVCMOS33} [get_ports {uart_rx}]

## LED cube data out (expansion header)
set_property -dict {PACKAGE_PIN F13 IOSTANDARD LVCMOS33} [get_ports {led_dout}]

## On-board LEDs
set_property -dict {PACKAGE_PIN M18 IOSTANDARD LVCMOS33} [get_ports {led1}]
set_property -dict {PACKAGE_PIN N18 IOSTANDARD LVCMOS33} [get_ports {led2}]

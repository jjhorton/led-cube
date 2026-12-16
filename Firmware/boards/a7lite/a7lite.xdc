## MicroPhase A7-Lite (XC7A35T-FGG484) pins used by the LED cube controller.

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]

## 50 MHz system clock
set_property -dict { PACKAGE_PIN J19 IOSTANDARD LVCMOS33 } [get_ports { clk }]
create_clock -name clk -period 20.000 [get_ports { clk }]

## UART from the CH340E USB-serial converter (FPGA receive)
set_property -dict { PACKAGE_PIN U2 IOSTANDARD LVCMOS33 } [get_ports { uart_rx }]

## LED cube data out (expansion header)
set_property -dict { PACKAGE_PIN F13 IOSTANDARD LVCMOS33 DRIVE 12 SLEW SLOW } [get_ports { led_dout }]

## On-board LEDs
set_property -dict { PACKAGE_PIN M18 IOSTANDARD LVCMOS33 } [get_ports { led1 }]
set_property -dict { PACKAGE_PIN N18 IOSTANDARD LVCMOS33 } [get_ports { led2 }]

## The UART input is synchronised in the design and the outputs are slow
## (WS2812 / LEDs), so none of these ports need I/O timing.
set_false_path -from [get_ports { uart_rx }]
set_false_path -to   [get_ports { led_dout led1 led2 }]

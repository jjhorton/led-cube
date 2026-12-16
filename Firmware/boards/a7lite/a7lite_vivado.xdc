## Vivado-only constraints for the MicroPhase A7-Lite, read by build.tcl in
## addition to the shared pin file a7lite.xdc.

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]

## Cube data output drive
set_property DRIVE 12 [get_ports {led_dout}]
set_property SLEW SLOW [get_ports {led_dout}]

## The UART input is synchronised in the design and the outputs are slow
## (WS2812 / LEDs), so none of these ports need I/O timing.
set_false_path -from [get_ports {uart_rx}]
set_false_path -to [get_ports {led_dout led1 led2}]

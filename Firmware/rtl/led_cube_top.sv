// led_cube_top.sv  --  board-agnostic top level for the 8x8x8 RGB LED cube
//
//   uart_rx --> [serial_rx] --writes/show--> [frame_memory] --pixels--> [ws2812_driver] --> led_dout
//                                                  ^                           |
//                                                  +-------- frame_sync -------+
//
// Board wrappers (clock generation, reset synchronisation, pin mapping) live
// outside this file and instantiate this module.
//
// Pixel addresses received over serial are logical cube coordinates:
//   address = layer * LAYER_LEDS + position in layer   (z*64 + y*8 + x)
// The hardware is a single 512-LED chain running through the layers in order,
// with every odd layer's panel rotated 180 degrees (ROTATE_ODD_LAYERS = 1), so
// LED 0 and LED 63 of a layer swap places from one layer to the next.
// frame_memory converts logical addresses to chain positions.

`default_nettype none

module led_cube_top #(
    parameter integer CLK_HZ     = 12_000_000,
    parameter integer BAUD       = 1_000_000,
    parameter integer NUM_LEDS   = 512,
    parameter integer NUM_CHAINS = 1,
    parameter integer LAYER_LEDS = 64,
    parameter integer ROTATE_ODD_LAYERS = 1,
    parameter integer RESET_US   = 300,
    parameter integer TIMEOUT_US = 1000
) (
    input  wire                  clk,
    input  wire                  rst,        // synchronous, active high

    input  wire                  uart_rx,
    output wire [NUM_CHAINS-1:0] led_dout,

    // Status, e.g. for debug LEDs
    output wire                  rx_error,   // pulse: UART framing error
    output wire                  frame_sync  // pulse: once per displayed frame
);

    localparam integer LEDS_PER_CHAIN = NUM_LEDS / NUM_CHAINS;
    localparam integer IDX_W          = $clog2(LEDS_PER_CHAIN);
    localparam integer ADDR_W         = $clog2(NUM_LEDS);

    wire                     wr_en;
    wire [ADDR_W-1:0]        wr_addr;
    wire [23:0]              wr_data;
    wire                     show;
    wire [IDX_W-1:0]         rd_idx;
    wire [NUM_CHAINS*24-1:0] rd_data;

    // ---------------------------------------------------------------------
    // Serial receiver
    // ---------------------------------------------------------------------
    serial_rx #(
        .CLK_HZ     (CLK_HZ),
        .BAUD       (BAUD),
        .NUM_LEDS   (NUM_LEDS),
        .TIMEOUT_US (TIMEOUT_US)
    ) u_serial_rx (
        .clk      (clk),
        .rst      (rst),
        .rx       (uart_rx),
        .wr_en    (wr_en),
        .wr_addr  (wr_addr),
        .wr_data  (wr_data),
        .show     (show),
        .rx_error (rx_error)
    );

    // ---------------------------------------------------------------------
    // Memory controller
    // ---------------------------------------------------------------------
    /* verilator lint_off PINCONNECTEMPTY */
    frame_memory #(
        .NUM_LEDS          (NUM_LEDS),
        .NUM_CHAINS        (NUM_CHAINS),
        .LAYER_LEDS        (LAYER_LEDS),
        .ROTATE_ODD_LAYERS (ROTATE_ODD_LAYERS)
    ) u_frame_memory (
        .clk          (clk),
        .rst          (rst),
        .wr_en        (wr_en),
        .wr_addr      (wr_addr),
        .wr_data      (wr_data),
        .show_req     (show),
        .frame_sync   (frame_sync),
        .rd_idx       (rd_idx),
        .rd_data      (rd_data),
        .show_pending ()
    );
    /* verilator lint_on PINCONNECTEMPTY */

    // ---------------------------------------------------------------------
    // WS2812 driver
    // ---------------------------------------------------------------------
    ws2812_driver #(
        .CLK_HZ     (CLK_HZ),
        .NUM_LEDS   (NUM_LEDS),
        .NUM_CHAINS (NUM_CHAINS),
        .RESET_US   (RESET_US)
    ) u_ws2812_driver (
        .clk        (clk),
        .rst        (rst),
        .rd_idx     (rd_idx),
        .rd_data    (rd_data),
        .frame_sync (frame_sync),
        .dout       (led_dout)
    );

endmodule

`default_nettype wire

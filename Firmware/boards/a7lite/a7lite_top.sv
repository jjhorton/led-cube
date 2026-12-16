// a7lite_top.sv - LED cube controller on the MicroPhase A7-Lite
// (Xilinx Artix-7 XC7A35T-FGG484).
//
//   clk        50 MHz oscillator, used directly as the system clock
//   uart_rx    UART from the on-board CH340E, 1 Mbaud 8N1
//   led_dout   F13 on the expansion header -> cube LED data input
//   led1       toggles every 32 displayed frames (~2 Hz blink)
//   led2       lights for ~0.1 s on a UART framing error
//
// Reset is power-on only.

`default_nettype none

module a7lite_top #(
    parameter integer BAUD = 1_000_000
) (
    input  wire clk,
    input  wire uart_rx,
    output wire led_dout,
    output wire led1,
    output wire led2
);

    localparam integer CLK_HZ = 50_000_000;

    wire rst;
    wire rx_error;
    wire frame_sync;

    board_reset #(
        .RESET_CYCLES (1024)
    ) u_reset (
        .clk   (clk),
        .btn_n (1'b1),
        .rst   (rst)
    );

    led_cube_top #(
        .CLK_HZ            (CLK_HZ),
        .BAUD              (BAUD),
        .NUM_LEDS          (512),
        .NUM_CHAINS        (1),
        .LAYER_LEDS        (64),
        .ROTATE_ODD_LAYERS (1)
    ) u_cube (
        .clk        (clk),
        .rst        (rst),
        .uart_rx    (uart_rx),
        .led_dout   (led_dout),
        .rx_error   (rx_error),
        .frame_sync (frame_sync)
    );

    // Status LEDs
    reg [4:0] frame_count = 5'd0;
    reg       heartbeat   = 1'b0;
    always @(posedge clk) begin
        if (frame_sync) begin
            frame_count <= frame_count + 1'b1;
            if (frame_count == 5'd31)
                heartbeat <= ~heartbeat;
        end
    end

    pulse_stretch #(
        .HOLD_CYCLES (CLK_HZ / 10)
    ) u_err (
        .clk (clk),
        .in  (rx_error),
        .out (led2)
    );

    assign led1 = heartbeat;

endmodule

`default_nettype wire

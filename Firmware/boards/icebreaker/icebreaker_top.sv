// icebreaker_top.sv - LED cube controller on the 1BitSquared iCEBreaker
// (Lattice iCE40UP5K-SG48).
//
//   CLK      12 MHz oscillator, used directly as the system clock
//   RX       UART from the on-board FTDI (FT2232H channel B), 1 Mbaud 8N1
//   BTN_N    user button: hold to reset
//   P2_1     PMOD2 pin 1 -> cube LED data input (WS2812 chain)
//   LEDG_N   green LED: toggles every 32 displayed frames (~2 Hz blink)
//   LEDR_N   red LED: lights for ~0.1 s on a UART framing error
//
// Note: PMOD2 pin 1 also drives LED1 on the snap-off button/LED board if it
// is still attached.

`default_nettype none

module icebreaker_top #(
    parameter integer BAUD = 1_000_000
) (
    input  wire CLK,
    input  wire RX,
    input  wire BTN_N,
    output wire P2_1,
    output wire LEDR_N,
    output wire LEDG_N
);

    localparam integer CLK_HZ = 12_000_000;

    wire rst;
    wire rx_error;
    wire frame_sync;

    board_reset #(
        .RESET_CYCLES (1024)
    ) u_reset (
        .clk   (CLK),
        .btn_n (BTN_N),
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
        .clk        (CLK),
        .rst        (rst),
        .uart_rx    (RX),
        .led_dout   (P2_1),
        .rx_error   (rx_error),
        .frame_sync (frame_sync)
    );

    // Status LEDs (active low)
    reg [4:0] frame_count = 5'd0;
    reg       heartbeat   = 1'b0;
    always @(posedge CLK) begin
        if (frame_sync) begin
            frame_count <= frame_count + 1'b1;
            if (frame_count == 5'd31)
                heartbeat <= ~heartbeat;
        end
    end

    wire error_led;
    pulse_stretch #(
        .HOLD_CYCLES (CLK_HZ / 10)
    ) u_err (
        .clk (CLK),
        .in  (rx_error),
        .out (error_led)
    );

    assign LEDG_N = ~heartbeat;
    assign LEDR_N = ~error_led;

endmodule

`default_nettype wire

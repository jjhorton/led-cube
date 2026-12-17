// ws2812_tx.sv
//
// Serialises 24-bit pixels onto a single WS2812/WS2812B data line.
//
// Pixels are accepted with a valid/ready handshake and sent MSB first, so
// pixel_data is in the LED's native GRB order: {G[7:0], R[7:0], B[7:0]}.
// When a pixel is flagged with pixel_last the line is held low for RESET_US
// after it, which latches the frame into the LEDs.
//
// pixel_ready is asserted in the final cycle of the last bit of a pixel, so
// a source that keeps pixel_valid high produces a gap-free bit stream. If the
// source falls behind mid-frame the line idles low, which stretches the low
// time of the last bit and can corrupt the frame; cube_driver never does so.
//
// All timing is derived from CLK_HZ at elaboration time. The clock should be
// at least ~8 MHz for the bit timing to fall within the WS2812B tolerances.
//
// Board agnostic: synchronous active-high reset, no vendor primitives.

`default_nettype none

module ws2812_tx #(
    parameter integer CLK_HZ   = 12_000_000,
    parameter integer T0H_NS   = 400,   // high time for a 0 bit
    parameter integer T1H_NS   = 800,   // high time for a 1 bit
    parameter integer BIT_NS   = 1250,  // total bit period
    parameter integer RESET_US = 300    // latch time (WS2812B rev. needs >= 280us)
) (
    input  wire        clk,
    input  wire        rst,

    input  wire        pixel_valid,
    output wire        pixel_ready,
    input  wire [23:0] pixel_data,
    input  wire        pixel_last,

    output reg         dout,
    output wire        busy
);

    // ---------------------------------------------------------------------
    // Timing in clock cycles (rounded to nearest, reset rounded up)
    // ---------------------------------------------------------------------
    localparam integer CLK_KHZ   = CLK_HZ / 1000;
    localparam integer T0H_CYC   = (CLK_KHZ * T0H_NS + 500_000) / 1_000_000;
    localparam integer T1H_CYC   = (CLK_KHZ * T1H_NS + 500_000) / 1_000_000;
    localparam integer BIT_CYC   = (CLK_KHZ * BIT_NS + 500_000) / 1_000_000;
    localparam integer RESET_CYC = (CLK_KHZ * RESET_US + 999) / 1000;
    localparam integer CW        = $clog2(RESET_CYC + 1);

    localparam [CW-1:0] T0H     = CW'(T0H_CYC);
    localparam [CW-1:0] T1H     = CW'(T1H_CYC);
    localparam [CW-1:0] BIT_END = CW'(BIT_CYC - 1);
    localparam [CW-1:0] RST_END = CW'(RESET_CYC - 1);

    generate
        if (T0H_CYC < 1 || T1H_CYC <= T0H_CYC || BIT_CYC <= T1H_CYC) begin : g_chk1
            $error("ws2812_tx: CLK_HZ too low to generate WS2812 bit timing");
        end
    endgenerate

    // ---------------------------------------------------------------------
    // State machine
    // ---------------------------------------------------------------------
    localparam [1:0] S_IDLE  = 2'd0,
                     S_BIT   = 2'd1,
                     S_LATCH = 2'd2;

    reg [1:0]    state;
    reg [23:0]   shreg;
    reg [4:0]    bitn;     // bits remaining after the current one
    reg [CW-1:0] cnt;
    reg          last_r;

    wire bit_end  = (cnt == BIT_END);
    wire last_bit = (bitn == 5'd0);
    wire high     = shreg[23] ? (cnt < T1H) : (cnt < T0H);

    assign pixel_ready = (state == S_IDLE) ||
                         (state == S_BIT && bit_end && last_bit && !last_r);
    assign busy        = (state != S_IDLE);

    always @(posedge clk) begin
        if (rst) begin
            state  <= S_IDLE;
            shreg  <= 24'd0;
            bitn   <= 5'd0;
            cnt    <= '0;
            last_r <= 1'b0;
            dout   <= 1'b0;
        end else begin
            // Registered output: glitch free, constant one-cycle latency.
            dout <= (state == S_BIT) && high;

            case (state)
                S_IDLE: begin
                    if (pixel_valid) begin
                        shreg  <= pixel_data;
                        bitn   <= 5'd23;
                        cnt    <= '0;
                        last_r <= pixel_last;
                        state  <= S_BIT;
                    end
                end

                S_BIT: begin
                    if (!bit_end) begin
                        cnt <= cnt + 1'b1;
                    end else begin
                        cnt <= '0;
                        if (!last_bit) begin
                            bitn  <= bitn - 1'b1;
                            shreg <= {shreg[22:0], 1'b0};
                        end else if (last_r) begin
                            state <= S_LATCH;
                        end else if (pixel_valid) begin
                            shreg  <= pixel_data;
                            bitn   <= 5'd23;
                            last_r <= pixel_last;
                        end else begin
                            state <= S_IDLE;
                        end
                    end
                end

                S_LATCH: begin
                    if (cnt == RST_END) begin
                        cnt   <= '0;
                        state <= S_IDLE;
                    end else begin
                        cnt <= cnt + 1'b1;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire

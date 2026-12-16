// ws2812_driver.sv  --  WS2812 driver subsystem
//
// Continuously refreshes NUM_CHAINS parallel WS2812 chains from the frame
// memory. Every chain carries LEDS_PER_CHAIN = NUM_LEDS / NUM_CHAINS pixels;
// all chains run in lock-step, so one read of the memory returns the pixel
// at the same index for every chain.
//
// Read interface (to frame_memory):
//   rd_idx  : pixel index within a chain
//   rd_data : {chain N-1, ..., chain 1, chain 0} 24-bit RGB pixels, valid one
//             clock after rd_idx (synchronous block-RAM read)
//
// frame_sync pulses once per frame when the last pixel has been handed to the
// serialisers, i.e. at the start of the vertical blank (last pixel + latch
// time). No pixel of the next frame is fetched until the blank is over, so
// the memory controller may swap buffers on this pulse.
//
// Pixels are stored as {R, G, B}; they are reordered to the WS2812's native
// GRB order here.

`default_nettype none

module ws2812_driver #(
    parameter integer CLK_HZ         = 12_000_000,
    parameter integer NUM_LEDS       = 512,
    parameter integer NUM_CHAINS     = 1,
    parameter integer RESET_US       = 300,
    // Derived - do not override
    parameter integer LEDS_PER_CHAIN = NUM_LEDS / NUM_CHAINS,
    parameter integer IDX_W          = $clog2(LEDS_PER_CHAIN)
) (
    input  wire                     clk,
    input  wire                     rst,

    output reg  [IDX_W-1:0]         rd_idx,
    input  wire [NUM_CHAINS*24-1:0] rd_data,

    output reg                      frame_sync,
    output wire [NUM_CHAINS-1:0]    dout
);

    generate
        if (LEDS_PER_CHAIN * NUM_CHAINS != NUM_LEDS) begin : g_chk1
            $error("ws2812_driver: NUM_LEDS must be a multiple of NUM_CHAINS");
        end
        if ((1 << IDX_W) != LEDS_PER_CHAIN) begin : g_chk2
            $error("ws2812_driver: NUM_LEDS / NUM_CHAINS must be a power of two");
        end
    endgenerate

    reg  [NUM_CHAINS*24-1:0] pix;        // GRB, one slot per chain
    reg                      pix_valid;
    reg                      pix_last;
    reg                      q_ok;       // rd_data reflects the current rd_idx
    reg                      in_blank;

    wire [NUM_CHAINS-1:0]    tx_ready;
    wire [NUM_CHAINS-1:0]    tx_busy;
    wire [NUM_CHAINS*24-1:0] rd_grb;

    // All serialisers see identical inputs, so chain 0 speaks for all of them.
    wire ready    = tx_ready[0];
    wire busy     = tx_busy[0];
    wire last_idx = (rd_idx == IDX_W'(LEDS_PER_CHAIN - 1));
    wire accept   = pix_valid && ready;

    always @(posedge clk) begin
        if (rst) begin
            rd_idx     <= '0;
            pix        <= '0;
            pix_valid  <= 1'b0;
            pix_last   <= 1'b0;
            q_ok       <= 1'b0;
            in_blank   <= 1'b0;
            frame_sync <= 1'b0;
        end else begin
            frame_sync <= 1'b0;
            q_ok       <= 1'b1;

            if (accept) begin
                pix_valid <= 1'b0;
                if (pix_last) begin
                    in_blank   <= 1'b1;
                    frame_sync <= 1'b1;
                end
            end

            if (in_blank) begin
                // Wait for the latch period to finish, then re-read pixel 0
                // (the memory may have swapped buffers during the blank).
                if (!busy) begin
                    in_blank <= 1'b0;
                    q_ok     <= 1'b0;
                end
            end else if (q_ok && (!pix_valid || (accept && !pix_last))) begin
                pix       <= rd_grb;
                pix_valid <= 1'b1;
                pix_last  <= last_idx;
                rd_idx    <= last_idx ? '0 : rd_idx + 1'b1;
                q_ok      <= 1'b0;
            end
        end
    end

    genvar c;
    generate
        for (c = 0; c < NUM_CHAINS; c = c + 1) begin : g_chain
            // {R,G,B} -> {G,R,B}
            assign rd_grb[c*24 +: 24] = {rd_data[c*24 + 8  +: 8],
                                         rd_data[c*24 + 16 +: 8],
                                         rd_data[c*24      +: 8]};

            ws2812_tx #(
                .CLK_HZ   (CLK_HZ),
                .RESET_US (RESET_US)
            ) u_tx (
                .clk         (clk),
                .rst         (rst),
                .pixel_valid (pix_valid),
                .pixel_ready (tx_ready[c]),
                .pixel_data  (pix[c*24 +: 24]),
                .pixel_last  (pix_last),
                .dout        (dout[c]),
                .busy        (tx_busy[c])
            );
        end
    endgenerate

    // Only chain 0's handshake is used; the others are identical.
    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_tx = &{1'b0, tx_ready, tx_busy};
    /* verilator lint_on UNUSEDSIGNAL */

endmodule

`default_nettype wire

// frame_memory.sv  --  memory controller subsystem
//
// Triple-buffered framebuffer between the serial receiver (writer) and the
// WS2812 driver (reader). Three banks rotate between three roles:
//
//   front : being displayed by the driver (never written)
//   ready : a completed frame waiting to be displayed
//   write : target of all pixel writes
//
//   show_req   : the write bank becomes the ready bank (and vice versa)
//   frame_sync : at the start of the driver's vertical blank, a pending ready
//                bank becomes the front bank
//
// Writes therefore never tear the displayed image, and the writer never has to
// wait for the display. Note that the bank handed back to the writer after a
// show is an older frame, so incremental updates should resend the full
// frame (or every pixel that differs from it).
//
// Storage is one RAM per chain ("lane"), each 4 x LEDS_PER_CHAIN x 24 bits with
// one write port and one synchronous read port, which infers block RAM on
// common FPGA families. Bank 3 is unused.
//
// Address mapping
// ---------------
// wr_addr is a logical address: layer * LAYER_LEDS + position in layer
// (for the 8x8x8 cube: z*64 + y*8 + x). It is mapped to the physical position
// in the WS2812 chain:
//
//   ROTATE_ODD_LAYERS = 1 : every odd layer's panel is mounted rotated by 180
//                           degrees, so its LEDs run in reverse order along the
//                           chain: physical = layer*LAYER_LEDS + (LAYER_LEDS-1-pos)
//   ROTATE_ODD_LAYERS = 0 : physical = logical
//
// The physical chain position is then split across lanes as
// chain * LEDS_PER_CHAIN + index.
//
// Pixel format: {R[7:0], G[7:0], B[7:0]}.

`default_nettype none

module frame_memory #(
    parameter integer NUM_LEDS       = 512,
    parameter integer NUM_CHAINS     = 1,
    parameter integer LAYER_LEDS     = 64,
    parameter integer ROTATE_ODD_LAYERS = 1,
    // Derived - do not override
    parameter integer LEDS_PER_CHAIN = NUM_LEDS / NUM_CHAINS,
    parameter integer IDX_W          = $clog2(LEDS_PER_CHAIN),
    parameter integer ADDR_W         = $clog2(NUM_LEDS)
) (
    input  wire                     clk,
    input  wire                     rst,

    // Write side (serial receiver)
    input  wire                     wr_en,
    input  wire [ADDR_W-1:0]        wr_addr,
    input  wire [23:0]              wr_data,
    input  wire                     show_req,

    // Read side (WS2812 driver)
    input  wire                     frame_sync,
    input  wire [IDX_W-1:0]         rd_idx,
    output wire [NUM_CHAINS*24-1:0] rd_data,

    // Status: a shown frame is waiting for the next frame boundary
    output wire                     show_pending
);

    generate
        if (LEDS_PER_CHAIN * NUM_CHAINS != NUM_LEDS) begin : g_chk1
            $error("frame_memory: NUM_LEDS must be a multiple of NUM_CHAINS");
        end
        if ((1 << IDX_W) != LEDS_PER_CHAIN) begin : g_chk2
            $error("frame_memory: NUM_LEDS / NUM_CHAINS must be a power of two");
        end
        if ((1 << $clog2(LAYER_LEDS)) != LAYER_LEDS || NUM_LEDS % LAYER_LEDS != 0) begin : g_chk3
            $error("frame_memory: LAYER_LEDS must be a power of two dividing NUM_LEDS");
        end
    endgenerate

    // ---------------------------------------------------------------------
    // Bank rotation
    // ---------------------------------------------------------------------
    reg [1:0] front_bank, ready_bank, write_bank;
    reg       ready_valid;

    assign show_pending = ready_valid;

    // Next-state logic: apply a pending frame_sync first, then show_req.
    reg [1:0] sync_front, sync_ready;
    reg       sync_valid;
    reg [1:0] next_front, next_ready, next_write;
    reg       next_valid;

    always @(*) begin
        if (frame_sync && ready_valid) begin    // present the ready frame
            sync_front = ready_bank;
            sync_ready = front_bank;
            sync_valid = 1'b0;
        end else begin
            sync_front = front_bank;
            sync_ready = ready_bank;
            sync_valid = ready_valid;
        end

        next_front = sync_front;
        if (show_req) begin                     // publish the write bank
            next_ready = write_bank;
            next_write = sync_ready;
            next_valid = 1'b1;
        end else begin
            next_ready = sync_ready;
            next_write = write_bank;
            next_valid = sync_valid;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            front_bank  <= 2'd0;
            ready_bank  <= 2'd1;
            write_bank  <= 2'd2;
            ready_valid <= 1'b0;
        end else begin
            front_bank  <= next_front;
            ready_bank  <= next_ready;
            write_bank  <= next_write;
            ready_valid <= next_valid;
        end
    end

    // ---------------------------------------------------------------------
    // Storage: one RAM per chain
    // ---------------------------------------------------------------------
    // Logical -> physical chain position (180 degree rotation of odd layers
    // reverses the position within the layer: invert its bits).
    localparam integer POS_W = $clog2(LAYER_LEDS);

    wire [ADDR_W-1:0] phys_addr;

    generate
        if (ROTATE_ODD_LAYERS != 0 && NUM_LEDS > LAYER_LEDS) begin : g_rotate
            wire odd_layer = wr_addr[POS_W];
            assign phys_addr = odd_layer ? (wr_addr ^ ADDR_W'(LAYER_LEDS - 1)) : wr_addr;
        end else begin : g_linear
            assign phys_addr = wr_addr;
        end
    endgenerate

    wire [ADDR_W-1:0] wr_lane = phys_addr >> IDX_W;
    wire [IDX_W-1:0]  wr_idx  = phys_addr[IDX_W-1:0];

    genvar c;
    generate
        for (c = 0; c < NUM_CHAINS; c = c + 1) begin : g_lane
            reg [23:0] mem [0:4*LEDS_PER_CHAIN-1];
            reg [23:0] q;

            always @(posedge clk) begin
                if (wr_en && wr_lane == ADDR_W'(c))
                    mem[{write_bank, wr_idx}] <= wr_data;
                q <= mem[{front_bank, rd_idx}];
            end

            assign rd_data[c*24 +: 24] = q;
        end
    endgenerate

endmodule

`default_nettype wire

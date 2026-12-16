// serial_rx.sv  --  serial receiver subsystem
//
// Receives pixel data over a UART (8N1) and turns it into frame-memory writes.
//
// Protocol (all values are bytes; multi-byte addresses are big-endian):
//
//   0x01 AH AL R G B   SET_PIXEL   write one pixel at address {AH, AL}
//   0x02 (R G B) x N   WRITE_FRAME write N = NUM_LEDS pixels from address 0
//   0x03               SHOW        display the frame written so far
//
// Any other byte where a command is expected is ignored. If a command stalls
// for TIMEOUT_US without a byte arriving the parser returns to waiting for a
// command, so a host can always resynchronise by pausing briefly.
// SET_PIXEL addresses >= NUM_LEDS are dropped.
//
// Outputs drive frame_memory: wr_data is {R, G, B}; show is a one-cycle pulse.

`default_nettype none

module serial_rx #(
    parameter integer CLK_HZ     = 12_000_000,
    parameter integer BAUD       = 1_000_000,
    parameter integer NUM_LEDS   = 512,
    parameter integer TIMEOUT_US = 1000,
    // Derived - do not override
    parameter integer ADDR_W     = $clog2(NUM_LEDS)
) (
    input  wire              clk,
    input  wire              rst,
    input  wire              rx,

    output reg               wr_en,
    output reg  [ADDR_W-1:0] wr_addr,
    output reg  [23:0]       wr_data,
    output reg               show,

    output wire              rx_error   // UART framing error pulse
);

    localparam [7:0] CMD_SET_PIXEL   = 8'h01,
                     CMD_WRITE_FRAME = 8'h02,
                     CMD_SHOW        = 8'h03;

    localparam integer TIMEOUT_CYC = (CLK_HZ / 1000) * TIMEOUT_US / 1000;
    localparam integer TW          = $clog2(TIMEOUT_CYC + 1);
    localparam [TW-1:0] TIMEOUT    = TW'(TIMEOUT_CYC);
    localparam [15:0]   LAST_ADDR  = 16'(NUM_LEDS - 1);

    // ---------------------------------------------------------------------
    // Byte receiver
    // ---------------------------------------------------------------------
    wire [7:0] byte_data;
    wire       byte_valid;

    uart_rx #(
        .CLK_HZ (CLK_HZ),
        .BAUD   (BAUD)
    ) u_uart (
        .clk        (clk),
        .rst        (rst),
        .rx         (rx),
        .data       (byte_data),
        .data_valid (byte_valid),
        .frame_err  (rx_error)
    );

    // ---------------------------------------------------------------------
    // Command parser
    // ---------------------------------------------------------------------
    localparam [1:0] S_CMD     = 2'd0,
                     S_ADDR_HI = 2'd1,
                     S_ADDR_LO = 2'd2,
                     S_PIXEL   = 2'd3;

    reg [1:0]    state;
    reg          frame_mode;   // 1: WRITE_FRAME, 0: SET_PIXEL
    reg [15:0]   addr;
    reg [1:0]    nbyte;        // colour byte index 0=R 1=G 2=B
    reg [7:0]    red, green;
    reg [TW-1:0] idle;

    always @(posedge clk) begin
        if (rst) begin
            state      <= S_CMD;
            frame_mode <= 1'b0;
            addr       <= 16'd0;
            nbyte      <= 2'd0;
            red        <= 8'd0;
            green      <= 8'd0;
            idle       <= '0;
            wr_en      <= 1'b0;
            wr_addr    <= '0;
            wr_data    <= 24'd0;
            show       <= 1'b0;
        end else begin
            wr_en <= 1'b0;
            show  <= 1'b0;

            if (byte_valid) begin
                idle <= '0;
                case (state)
                    S_CMD: begin
                        nbyte <= 2'd0;
                        case (byte_data)
                            CMD_SET_PIXEL: begin
                                frame_mode <= 1'b0;
                                state      <= S_ADDR_HI;
                            end
                            CMD_WRITE_FRAME: begin
                                frame_mode <= 1'b1;
                                addr       <= 16'd0;
                                state      <= S_PIXEL;
                            end
                            CMD_SHOW: show <= 1'b1;
                            default: ;
                        endcase
                    end

                    S_ADDR_HI: begin
                        addr[15:8] <= byte_data;
                        state      <= S_ADDR_LO;
                    end

                    S_ADDR_LO: begin
                        addr[7:0] <= byte_data;
                        state     <= S_PIXEL;
                    end

                    S_PIXEL: begin
                        case (nbyte)
                            2'd0:    begin red   <= byte_data; nbyte <= 2'd1; end
                            2'd1:    begin green <= byte_data; nbyte <= 2'd2; end
                            default: begin
                                nbyte   <= 2'd0;
                                wr_en   <= (addr <= LAST_ADDR);
                                wr_addr <= addr[ADDR_W-1:0];
                                wr_data <= {red, green, byte_data};
                                if (frame_mode && addr != LAST_ADDR)
                                    addr  <= addr + 16'd1;
                                else
                                    state <= S_CMD;
                            end
                        endcase
                    end
                endcase
            end else if (state != S_CMD) begin
                if (idle == TIMEOUT) begin
                    idle  <= '0;
                    state <= S_CMD;
                end else begin
                    idle <= idle + 1'b1;
                end
            end
        end
    end

endmodule

`default_nettype wire

// uart_rx.sv
//
// 8N1 UART receiver. The rx input is synchronised internally. Each bit is
// sampled once at its centre, so the clock should be at least ~8x BAUD.
//
// data_valid pulses for one clock with a received byte; frame_err pulses
// instead if the stop bit was not high.

`default_nettype none

module uart_rx #(
    parameter integer CLK_HZ = 12_000_000,
    parameter integer BAUD   = 1_000_000
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        data_valid,
    output reg        frame_err
);

    localparam integer DIV  = (CLK_HZ + BAUD / 2) / BAUD;
    localparam integer CW   = $clog2(DIV);

    localparam [CW-1:0] FULL = CW'(DIV - 1);
    localparam [CW-1:0] HALF = CW'(DIV / 2 - 1);

    generate
        if (DIV < 4) begin : g_chk1
            $error("uart_rx: CLK_HZ must be at least 4x BAUD");
        end
    endgenerate

    // Two-flop synchroniser; line idles high.
    reg [1:0] sync;
    always @(posedge clk) begin
        if (rst) sync <= 2'b11;
        else     sync <= {sync[0], rx};
    end
    wire rxs = sync[1];

    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    reg [1:0]    state;
    reg [CW-1:0] cnt;
    reg [2:0]    bitn;
    reg [7:0]    shreg;

    always @(posedge clk) begin
        if (rst) begin
            state      <= S_IDLE;
            cnt        <= '0;
            bitn       <= 3'd0;
            shreg      <= 8'd0;
            data       <= 8'd0;
            data_valid <= 1'b0;
            frame_err  <= 1'b0;
        end else begin
            data_valid <= 1'b0;
            frame_err  <= 1'b0;

            case (state)
                S_IDLE: begin
                    if (!rxs) begin
                        cnt   <= '0;
                        state <= S_START;
                    end
                end

                S_START: begin                  // wait to mid start bit
                    if (cnt == HALF) begin
                        cnt  <= '0;
                        bitn <= 3'd0;
                        state <= rxs ? S_IDLE : S_DATA;  // glitch -> ignore
                    end else begin
                        cnt <= cnt + 1'b1;
                    end
                end

                S_DATA: begin                   // LSB first
                    if (cnt == FULL) begin
                        cnt   <= '0;
                        shreg <= {rxs, shreg[7:1]};
                        bitn  <= bitn + 1'b1;
                        if (bitn == 3'd7)
                            state <= S_STOP;
                    end else begin
                        cnt <= cnt + 1'b1;
                    end
                end

                S_STOP: begin
                    if (cnt == FULL) begin
                        cnt   <= '0;
                        state <= S_IDLE;
                        if (rxs) begin
                            data       <= shreg;
                            data_valid <= 1'b1;
                        end else begin
                            frame_err  <= 1'b1;
                        end
                    end else begin
                        cnt <= cnt + 1'b1;
                    end
                end
            endcase
        end
    end

endmodule

`default_nettype wire

// board_reset.sv - power-on reset plus an optional active-low button for the
// board wrappers. The button is synchronised and reset is released
// synchronously RESET_CYCLES clocks after power-up or button release.
// Relies on flip-flop power-up values (supported on iCE40 and 7-series).

`default_nettype none

module board_reset #(
    parameter integer RESET_CYCLES = 1024
) (
    input  wire clk,
    input  wire btn_n,      // tie high if unused
    output reg  rst = 1'b1
);
    localparam integer CW = $clog2(RESET_CYCLES + 1);

    reg [1:0]    btn_sync = 2'b00;
    reg [CW-1:0] count    = '0;

    always @(posedge clk) begin
        btn_sync <= {btn_sync[0], btn_n};
        if (!btn_sync[1]) begin
            count <= '0;
            rst   <= 1'b1;
        end else if (count != CW'(RESET_CYCLES)) begin
            count <= count + 1'b1;
            rst   <= 1'b1;
        end else begin
            rst   <= 1'b0;
        end
    end
endmodule

`default_nettype wire

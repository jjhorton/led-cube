// pulse_stretch.sv - holds the output high for HOLD_CYCLES after any input
// pulse, to make single-cycle events visible on an LED.

`default_nettype none

module pulse_stretch #(
    parameter integer HOLD_CYCLES = 1_000_000
) (
    input  wire clk,
    input  wire in,
    output wire out
);
    localparam integer CW = $clog2(HOLD_CYCLES + 1);

    reg [CW-1:0] count = '0;

    always @(posedge clk) begin
        if (in)
            count <= CW'(HOLD_CYCLES);
        else if (count != '0)
            count <= count - 1'b1;
    end

    assign out = (count != '0);
endmodule

`default_nettype wire

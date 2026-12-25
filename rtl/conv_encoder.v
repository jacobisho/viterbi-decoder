// Rate 1/2, K=7 encoder. state holds the last six bits, newest at the top.
module conv_encoder (
    input  wire       clk,
    input  wire       rst,
    input  wire       en,
    input  wire       bit_in,
    output wire [1:0] code      // {171 output, 133 output}, combinational
);
    reg  [5:0] state;
    wire [6:0] window = {bit_in, state};

    assign code = {^(window & 7'o171), ^(window & 7'o133)};

    always @(posedge clk)
        if (rst)     state <= 6'd0;
        else if (en) state <= window[6:1];
endmodule

// Pseudo-random data, x^23 + x^18 + 1.
module prbs23 (
    input  wire clk,
    input  wire rst,
    input  wire en,
    output wire bit_out
);
    reg [22:0] state;
    assign bit_out = state[22] ^ state[17];
    always @(posedge clk)
        if (rst)     state <= {23{1'b1}};
        else if (en) state <= {state[21:0], bit_out};
endmodule

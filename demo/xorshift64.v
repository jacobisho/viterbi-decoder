// Marsaglia xorshift generator, one new 64-bit word per enabled clock.
module xorshift64 (
    input  wire        clk,
    input  wire        rst,
    input  wire        en,
    output reg  [63:0] x
);
    wire [63:0] a = x ^ (x << 13);
    wire [63:0] b = a ^ (a >> 7);
    wire [63:0] c = b ^ (b << 17);
    always @(posedge clk)
        if (rst)     x <= 64'h9E3779B97F4A7C15;
        else if (en) x <= c;
endmodule

// Six decimal digits, adds 0 to 3 per clock and stops at 999999.
module bcd_counter (
    input  wire        clk,
    input  wire        rst,
    input  wire [1:0]  add,
    output reg  [23:0] digits,
    output reg         overflow
);
    reg [23:0] next;
    reg [4:0]  sum;
    reg [1:0]  carry;
    integer i;

    always @* begin
        carry = add;
        next  = digits;
        sum   = 5'd0;
        for (i = 0; i < 6; i = i + 1) begin
            sum = {1'b0, digits[i*4 +: 4]} + {3'd0, carry};
            if (sum >= 5'd10) begin
                sum   = sum - 5'd10;
                carry = 2'd1;
            end else
                carry = 2'd0;
            next[i*4 +: 4] = sum[3:0];
        end
    end

    always @(posedge clk)
        if (rst) begin
            digits   <= 24'd0;
            overflow <= 1'b0;
        end else if (carry != 0 || overflow) begin
            digits   <= 24'h999999;
            overflow <= 1'b1;
        end else
            digits <= next;
endmodule

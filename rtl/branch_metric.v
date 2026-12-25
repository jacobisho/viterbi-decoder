// Cost of each possible code pair for one received pair of soft values.
// Soft value 0 means a sure 0, all ones means a sure 1.
module branch_metric #(
    parameter SOFT_BITS = 3
) (
    input  wire [SOFT_BITS-1:0]       soft1,   // for the 171 output
    input  wire [SOFT_BITS-1:0]       soft0,   // for the 133 output
    output wire [4*(SOFT_BITS+1)-1:0] bm       // cost of code c at slice c
);
    // ~x equals (2^SOFT_BITS - 1) - x
    wire [SOFT_BITS-1:0] inv1 = ~soft1;
    wire [SOFT_BITS-1:0] inv0 = ~soft0;

    assign bm = { {1'b0, inv1}  + {1'b0, inv0},
                  {1'b0, inv1}  + {1'b0, soft0},
                  {1'b0, soft1} + {1'b0, inv0},
                  {1'b0, soft1} + {1'b0, soft0} };
endmodule

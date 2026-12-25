// Add, compare, select for one state. Metrics wrap around, so the comparison
// uses the sign of the difference and not a plain "less than".
module acs_unit #(
    parameter PM_BITS = 8,
    parameter BM_BITS = 4
) (
    input  wire [PM_BITS-1:0] pm0,
    input  wire [PM_BITS-1:0] pm1,
    input  wire [BM_BITS-1:0] bm0,
    input  wire [BM_BITS-1:0] bm1,
    output wire [PM_BITS-1:0] pm_new,
    output wire               sel        // 1 when path 1 is strictly cheaper
);
    wire [PM_BITS-1:0] sum0 = pm0 + {{(PM_BITS-BM_BITS){1'b0}}, bm0};
    wire [PM_BITS-1:0] sum1 = pm1 + {{(PM_BITS-BM_BITS){1'b0}}, bm1};
    wire [PM_BITS-1:0] diff = sum1 - sum0;

    assign sel    = diff[PM_BITS-1];
    assign pm_new = sel ? sum1 : sum0;
endmodule

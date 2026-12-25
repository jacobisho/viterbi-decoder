// 64 add-compare-select units, one trellis step per clock.
module acs_parallel #(
    parameter PM_BITS = 8,
    parameter BM_BITS = 4,
    parameter BIAS    = 42
) (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 step,
    input  wire                 active,   // low until a real symbol is in bm
    input  wire [4*BM_BITS-1:0] bm,
    output wire                 busy,
    output reg  [63:0]          decisions
);
    reg  [64*PM_BITS-1:0] pm;
    wire [64*PM_BITS-1:0] pm_new;
    wire [63:0]           sel;

    assign busy = 1'b0;

    genvar s;
    generate
        for (s = 0; s < 64; s = s + 1) begin : state
            // The two states that can lead to s differ only in their oldest bit.
            localparam FROM0 = (s * 2) % 64;
            localparam FROM1 = FROM0 + 1;
            localparam [6:0] WIN0  = (s / 32) * 64 + FROM0;
            localparam [6:0] WIN1  = WIN0 + 1;
            localparam [1:0] CODE0 = {^(WIN0 & 7'o171), ^(WIN0 & 7'o133)};
            localparam [1:0] CODE1 = {^(WIN1 & 7'o171), ^(WIN1 & 7'o133)};

            acs_unit #(.PM_BITS(PM_BITS), .BM_BITS(BM_BITS)) acs (
                .pm0(pm[FROM0*PM_BITS +: PM_BITS]),
                .pm1(pm[FROM1*PM_BITS +: PM_BITS]),
                .bm0(bm[CODE0*BM_BITS +: BM_BITS]),
                .bm1(bm[CODE1*BM_BITS +: BM_BITS]),
                .pm_new(pm_new[s*PM_BITS +: PM_BITS]),
                .sel(sel[s])
            );

            always @(posedge clk)
                if (rst)                 pm[s*PM_BITS +: PM_BITS] <= (s == 0) ? 0 : BIAS;
                else if (step && active) pm[s*PM_BITS +: PM_BITS] <= pm_new[s*PM_BITS +: PM_BITS];
        end
    endgenerate

    always @(posedge clk)
        if (step) decisions <= sel;
endmodule

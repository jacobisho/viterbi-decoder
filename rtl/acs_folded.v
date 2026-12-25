// Same job as acs_parallel with 8 units used 8 times per symbol.
// Old metrics shift out eight states at a time. States 2j and 2j+1 lead to
// j and j+32, so results fill the two halves of the new metrics in order.
module acs_folded #(
    parameter PM_BITS = 8,
    parameter BM_BITS = 4,
    parameter BIAS    = 42
) (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 step,
    input  wire                 active,
    input  wire [4*BM_BITS-1:0] bm,
    output wire                 busy,
    output wire [63:0]          decisions
);
    reg [64*PM_BITS-1:0] pm_old;
    reg [32*PM_BITS-1:0] pm_lo, pm_hi;
    reg [31:0]           dec_lo, dec_hi;
    reg [4*BM_BITS-1:0]  bm_q;
    reg [2:0]            group;
    reg                  running;

    wire [4*PM_BITS-1:0] new_lo, new_hi;
    wire [3:0]           sel_lo, sel_hi;

    assign busy      = running;
    assign decisions = {dec_hi, dec_lo};

    genvar u;
    generate
        for (u = 0; u < 8; u = u + 1) begin : unit
            localparam IDX = u % 4;
            wire [6:0] win0  = {(u >= 4) ? 1'b1 : 1'b0, group, IDX[1:0], 1'b0};
            wire [1:0] code0 = {^(win0 & 7'o171), ^(win0 & 7'o133)};
            // Both generators tap the oldest bit, so the other path has the opposite code.
            wire [1:0] code1 = ~code0;
            wire [PM_BITS-1:0] result;
            wire               sel;

            acs_unit #(.PM_BITS(PM_BITS), .BM_BITS(BM_BITS)) acs (
                .pm0(pm_old[(2*IDX)*PM_BITS +: PM_BITS]),
                .pm1(pm_old[(2*IDX+1)*PM_BITS +: PM_BITS]),
                .bm0(bm_q[code0*BM_BITS +: BM_BITS]),
                .bm1(bm_q[code1*BM_BITS +: BM_BITS]),
                .pm_new(result),
                .sel(sel)
            );

            if (u < 4) begin : lo
                assign new_lo[IDX*PM_BITS +: PM_BITS] = result;
                assign sel_lo[IDX] = sel;
            end else begin : hi
                assign new_hi[IDX*PM_BITS +: PM_BITS] = result;
                assign sel_hi[IDX] = sel;
            end
        end
    endgenerate

    wire [32*PM_BITS-1:0] next_lo = {new_lo, pm_lo[32*PM_BITS-1:4*PM_BITS]};
    wire [32*PM_BITS-1:0] next_hi = {new_hi, pm_hi[32*PM_BITS-1:4*PM_BITS]};

    always @(posedge clk)
        if (rst) begin
            pm_old  <= {{63{BIAS[PM_BITS-1:0]}}, {PM_BITS{1'b0}}};
            running <= 1'b0;
            group   <= 3'd0;
        end else if (running) begin
            group  <= group + 3'd1;
            pm_lo  <= next_lo;
            pm_hi  <= next_hi;
            dec_lo <= {sel_lo, dec_lo[31:4]};
            dec_hi <= {sel_hi, dec_hi[31:4]};
            if (group == 3'd7) begin
                running <= 1'b0;
                pm_old  <= {next_hi, next_lo};
            end else
                pm_old  <= pm_old >> (8*PM_BITS);
        end else if (step && active) begin
            bm_q    <= bm;
            running <= 1'b1;
        end
endmodule

// Soft-decision Viterbi decoder, rate 1/2, K=7, generators 171/133 octal.
// The encoder must start in state 0 after reset. Every accepted symbol moves the
// whole pipeline by one step, so bit n leaves with symbol n + 4*TB_LEN + 3.
module viterbi_decoder #(
    parameter SOFT_BITS = 3,
    parameter TB_LEN    = 64,
    parameter FOLDED    = 0      // 1: 8 ACS units and 9 clocks per symbol
) (
    input  wire                   clk,
    input  wire                   rst,
    input  wire                   s_valid,
    output wire                   s_ready,
    input  wire [2*SOFT_BITS-1:0] s_data,    // {soft for 171, soft for 133}
    output reg                    m_valid,
    input  wire                   m_ready,
    output reg                    m_data
);
    localparam BM_BITS = SOFT_BITS + 1;
    localparam BM_MAX  = 2 * ((1 << SOFT_BITS) - 1);
    // Start penalty for states other than 0. Metrics being compared never differ
    // by more than BIAS + 6*BM_MAX, which must fit in a signed PM_BITS number.
    localparam BIAS    = 3 * BM_MAX;
    localparam PM_BITS = $clog2(BIAS + 6*BM_MAX + 1) + 1;
    localparam LATENCY = 4*TB_LEN + 3;
    localparam CNT_BITS = $clog2(LATENCY + 1);

    wire acs_busy;
    wire step;
    assign s_ready = (!m_valid || m_ready) && !acs_busy;
    assign step    = s_valid && s_ready;

    wire [4*BM_BITS-1:0] bm;
    reg  [4*BM_BITS-1:0] bm_q;
    branch_metric #(.SOFT_BITS(SOFT_BITS)) u_bm (
        .soft1(s_data[2*SOFT_BITS-1:SOFT_BITS]),
        .soft0(s_data[SOFT_BITS-1:0]),
        .bm(bm));

    // Counts accepted symbols and stops at LATENCY.
    reg  [CNT_BITS-1:0] count;
    wire acs_active = (count >= 1);
    wire tb_active  = (count >= 2);
    wire full       = (count == LATENCY[CNT_BITS-1:0]);

    always @(posedge clk)
        if (rst)                count <= {CNT_BITS{1'b0}};
        else if (step && !full) count <= count + 1'b1;

    always @(posedge clk)
        if (step) bm_q <= bm;

    wire [63:0] decisions;
    generate
        if (FOLDED) begin : g_folded
            acs_folded #(.PM_BITS(PM_BITS), .BM_BITS(BM_BITS), .BIAS(BIAS)) u_acs (
                .clk(clk), .rst(rst), .step(step), .active(acs_active),
                .bm(bm_q), .busy(acs_busy), .decisions(decisions));
        end else begin : g_parallel
            acs_parallel #(.PM_BITS(PM_BITS), .BM_BITS(BM_BITS), .BIAS(BIAS)) u_acs (
                .clk(clk), .rst(rst), .step(step), .active(acs_active),
                .bm(bm_q), .busy(acs_busy), .decisions(decisions));
        end
    endgenerate

    wire tb_bit;
    traceback #(.TB_LEN(TB_LEN)) u_tb (
        .clk(clk), .rst(rst), .step(step && tb_active),
        .decisions(decisions), .bit_out(tb_bit));

    always @(posedge clk)
        if (rst) begin
            m_valid <= 1'b0;
            m_data  <= 1'b0;
        end else if (step) begin
            m_valid <= full;
            m_data  <= tb_bit;
        end else if (m_ready)
            m_valid <= 1'b0;
endmodule

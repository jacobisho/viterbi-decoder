// Survivor memory and traceback. Decisions go into four blocks of TB_LEN rows,
// used in turn. While block n fills:
//   block n-1 is traced back from state 0 to find where block n-2 ended
//   block n-3 is traced back from a known state and gives the output bits
// Bits come out newest first, so a TB_LEN bit buffer turns them around.
module traceback #(
    parameter TB_LEN = 64
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        step,
    input  wire [63:0] decisions,
    output wire        bit_out     // valid on step number 4*TB_LEN+1 and later
);
    localparam OFS_BITS = $clog2(TB_LEN);
    localparam LAST_INT = TB_LEN - 1;
    localparam [OFS_BITS-1:0] LAST = LAST_INT[OFS_BITS-1:0];

    reg  [1:0]          block;
    reg  [OFS_BITS-1:0] ofs;
    wire [OFS_BITS-1:0] back = LAST - ofs;
    wire [1:0]          trace_block  = block - 2'd1;
    wire [1:0]          decode_block = block + 2'd1;   // same as n-3
    wire [63:0]         trace_row, decode_row;

    // Two copies of the same data because two rows are read per symbol.
    survivor_ram #(.ADDR_BITS(OFS_BITS+2), .DEPTH(1 << (OFS_BITS+2))) ram_trace (
        .clk(clk), .we(step), .waddr({block, ofs}), .wdata(decisions),
        .re(step), .raddr({trace_block, back}), .rdata(trace_row));
    survivor_ram #(.ADDR_BITS(OFS_BITS+2), .DEPTH(1 << (OFS_BITS+2))) ram_decode (
        .clk(clk), .we(step), .waddr({block, ofs}), .wdata(decisions),
        .re(step), .raddr({decode_block, back}), .rdata(decode_row));

    // first is high when the rows just read are the newest of their blocks.
    reg        first;
    reg  [5:0] trace_state, decode_state;
    wire [5:0] trace_cur  = first ? 6'd0        : trace_state;
    wire [5:0] decode_cur = first ? trace_state : decode_state;

    reg  [TB_LEN-1:0]   flip;
    reg  [OFS_BITS-1:0] flip_ofs;
    reg                 flip_up;
    wire [OFS_BITS-1:0] flip_addr = flip_up ? flip_ofs : LAST - flip_ofs;

    assign bit_out = flip[flip_addr];

    always @(posedge clk)
        if (rst) begin
            block        <= 2'd0;
            ofs          <= {OFS_BITS{1'b0}};
            first        <= 1'b0;
            trace_state  <= 6'd0;
            decode_state <= 6'd0;
            flip_ofs     <= {OFS_BITS{1'b0}};
            flip_up      <= 1'b0;
        end else if (step) begin
            ofs   <= (ofs == LAST) ? {OFS_BITS{1'b0}} : ofs + 1'b1;
            if (ofs == LAST) block <= block + 2'd1;
            first    <= (ofs == 0);
            flip_ofs <= ofs;
            if (ofs == 0) flip_up <= ~flip_up;

            trace_state  <= {trace_cur[4:0],  trace_row[trace_cur]};
            decode_state <= {decode_cur[4:0], decode_row[decode_cur]};
        end

    // Read the old bit and write the new one at the same place, then reverse
    // direction for the next block.
    always @(posedge clk)
        if (step) flip[flip_addr] <= decode_cur[5];
endmodule

// One write port, one registered read port. Written so it maps to block RAM.
module survivor_ram #(
    parameter ADDR_BITS = 8,
    parameter DEPTH     = 256
) (
    input  wire                 clk,
    input  wire                 we,
    input  wire [ADDR_BITS-1:0] waddr,
    input  wire [63:0]          wdata,
    input  wire                 re,
    input  wire [ADDR_BITS-1:0] raddr,
    output reg  [63:0]          rdata
);
    (* ramstyle = "M10K, no_rw_check" *) reg [63:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
        if (re) rdata <= mem[raddr];
    end
endmodule

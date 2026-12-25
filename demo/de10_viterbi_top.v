// DE10-Standard demo.
//   KEY0 reset, KEY1 start a measurement
//   SW3-SW0 noise level (0 none, 1 is 7.0 dB, each step 0.5 dB worse, 15 is 0.0 dB)
//   SW5-SW4 run length: 10^6, 10^7, 10^8 or 10^9 bits
//   SW9 display: 0 decoded bit errors, 1 channel errors before decoding
module de10_viterbi_top #(
    parameter RUN_BASE = 1000000,
    parameter FOLDED   = 0
) (
    input  wire       CLOCK_50,
    input  wire [3:0] KEY,
    input  wire [9:0] SW,
    output wire [9:0] LEDR,
    output wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);
    reg [1:0] rst_sync;
    always @(posedge CLOCK_50 or negedge KEY[0])
        if (!KEY[0]) rst_sync <= 2'b11;
        else         rst_sync <= {rst_sync[0], 1'b0};
    wire rst = rst_sync[1];

    reg [2:0] key1;
    reg [9:0] sw_meta, sw_sync;
    reg       start;
    reg [3:0] level;
    reg [29:0] run_len;

    always @(posedge CLOCK_50) begin
        key1    <= {key1[1:0], KEY[1]};
        sw_meta <= SW;
        sw_sync <= sw_meta;
    end

    // A bouncing button only restarts the run.
    always @(posedge CLOCK_50)
        if (rst) begin
            start   <= 1'b0;
            level   <= 4'd0;
            run_len <= RUN_BASE;
        end else begin
            start <= key1[2] && !key1[1];
            if (key1[2] && !key1[1]) begin
                level <= sw_sync[3:0];
                case (sw_sync[5:4])
                    2'd0: run_len <= RUN_BASE;
                    2'd1: run_len <= RUN_BASE * 10;
                    2'd2: run_len <= RUN_BASE * 100;
                    2'd3: run_len <= RUN_BASE * 1000;
                endcase
            end
        end

    wire        running, done, overflow;
    wire [23:0] bit_errors, channel_errors;
    link_test #(.FOLDED(FOLDED)) u_link (
        .clk(CLOCK_50), .rst(rst), .start(start), .level(level), .run_len(run_len),
        .running(running), .done(done), .bit_errors(bit_errors),
        .channel_errors(channel_errors), .overflow(overflow));

    wire [23:0] shown = sw_sync[9] ? channel_errors : bit_errors;
    hex7seg h0 (.digit(shown[3:0]),   .seg(HEX0));
    hex7seg h1 (.digit(shown[7:4]),   .seg(HEX1));
    hex7seg h2 (.digit(shown[11:8]),  .seg(HEX2));
    hex7seg h3 (.digit(shown[15:12]), .seg(HEX3));
    hex7seg h4 (.digit(shown[19:16]), .seg(HEX4));
    hex7seg h5 (.digit(shown[23:20]), .seg(HEX5));

    assign LEDR = {running, done, overflow, 3'b000, level};
endmodule

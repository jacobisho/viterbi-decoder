// One measurement: PRBS data, encoder, noisy channel, decoder, error counters.
// Sends just enough symbols to get run_len decoded bits, then stops.
module link_test #(
    parameter TB_LEN = 64,
    parameter FOLDED = 0
) (
    input  wire        clk,
    input  wire        rst,        // also reseeds the noise
    input  wire        start,
    input  wire [3:0]  level,
    input  wire [29:0] run_len,
    output reg         running,
    output reg         done,
    output wire [23:0] bit_errors,
    output wire [23:0] channel_errors,
    output wire        overflow
);
    localparam [29:0] LATENCY = 4*TB_LEN + 3;

    wire clear = rst || start;

    wire [174:0] th_now;
    reg  [174:0] th;
    channel_table u_table (.level(level), .th(th_now));
    always @(posedge clk)
        if (start) th <= th_now;

    reg         sym_valid;
    reg  [5:0]  sym;
    wire        sym_ready;
    reg  [29:0] sent, got, last_sent, last_got;
    reg         sending;

    wire make = sending && (!sym_valid || sym_ready);

    wire        data_bit;
    wire [1:0]  code;
    wire [63:0] rnd;
    wire [2:0]  soft1, soft0;
    prbs23       u_data  (.clk(clk), .rst(clear), .en(make), .bit_out(data_bit));
    conv_encoder u_enc   (.clk(clk), .rst(clear), .en(make), .bit_in(data_bit), .code(code));
    xorshift64   u_rnd   (.clk(clk), .rst(rst), .en(make), .x(rnd));
    soft_channel u_ch1   (.code_bit(code[1]), .rnd(rnd[63:40]), .th(th), .level(soft1));
    soft_channel u_ch0   (.code_bit(code[0]), .rnd(rnd[31:8]),  .th(th), .level(soft0));

    wire hit1 = soft1[2] ^ code[1];
    wire hit0 = soft0[2] ^ code[0];
    reg  [1:0] channel_add;

    wire out_valid, out_bit, ref_bit;
    viterbi_decoder #(.SOFT_BITS(3), .TB_LEN(TB_LEN), .FOLDED(FOLDED)) u_dec (
        .clk(clk), .rst(clear),
        .s_valid(sym_valid), .s_ready(sym_ready), .s_data(sym),
        .m_valid(out_valid), .m_ready(1'b1), .m_data(out_bit));

    // The first decoded bit is the first data bit, so a second copy of the data
    // source stays lined up without a delay line.
    prbs23 u_ref (.clk(clk), .rst(clear), .en(out_valid), .bit_out(ref_bit));

    always @(posedge clk)
        if (clear) begin
            running     <= start && !rst;
            sending     <= start && !rst;
            done        <= 1'b0;
            sym_valid   <= 1'b0;
            sent        <= 30'd0;
            got         <= 30'd0;
            last_sent   <= run_len + LATENCY - 30'd1;
            last_got    <= run_len - 30'd1;
            channel_add <= 2'd0;
        end else begin
            channel_add <= 2'd0;
            if (make) begin
                sym       <= {soft1, soft0};
                sym_valid <= 1'b1;
                sent      <= sent + 30'd1;
                if (sent == last_sent) sending <= 1'b0;
                if (sent <= last_got)  channel_add <= {1'b0, hit1} + {1'b0, hit0};
            end else if (sym_ready)
                sym_valid <= 1'b0;

            if (out_valid) begin
                got <= got + 30'd1;
                if (got == last_got) begin
                    running <= 1'b0;
                    done    <= 1'b1;
                end
            end
        end

    wire over_bits, over_channel;
    assign overflow = over_bits || over_channel;
    bcd_counter u_bits (.clk(clk), .rst(clear), .add({1'b0, out_valid && (out_bit ^ ref_bit)}),
                        .digits(bit_errors), .overflow(over_bits));
    bcd_counter u_chan (.clk(clk), .rst(clear), .add(channel_add),
                        .digits(channel_errors), .overflow(over_channel));
endmodule

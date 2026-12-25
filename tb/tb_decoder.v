// Feeds a vector file to the decoder and compares every output bit with the
// Python model, with and without random stalls and with a reset mid-stream.
`timescale 1ns/1ps
module tb_decoder;
    parameter SOFT_BITS = 3;
    parameter TB_LEN    = 64;
    parameter FOLDED    = 0;
    localparam MAX = 1 << 20;

    reg clk = 0;
    always #10 clk = ~clk;

    reg                    rst = 1;
    reg                    s_valid = 0;
    wire                   s_ready;
    reg  [2*SOFT_BITS-1:0] s_data = 0;
    wire                   m_valid;
    reg                    m_ready = 0;
    wire                   m_data;

    viterbi_decoder #(.SOFT_BITS(SOFT_BITS), .TB_LEN(TB_LEN), .FOLDED(FOLDED)) dut (
        .clk(clk), .rst(rst),
        .s_valid(s_valid), .s_ready(s_ready), .s_data(s_data),
        .m_valid(m_valid), .m_ready(m_ready), .m_data(m_data));

    reg [2*SOFT_BITS-1:0] sym [0:MAX-1];
    reg                   expect_bit [0:MAX-1];
    integer n_sym, n_exp, fd, code, i;
    integer sent, got, errors, cycles, seed;
    reg [8*256-1:0] file;

    // Presents symbols until `limit` are taken. in_pct and out_pct are the
    // chances of valid and ready being high in a clock.
    task run(input integer limit, input integer in_pct, input integer out_pct);
        integer idle;
        reg     took, gave, hold, held_bit;
        begin
            sent = 0; got = 0; cycles = 0; idle = 0; hold = 0; held_bit = 0;
            while (idle < 40) begin
                @(negedge clk);
                if (!s_valid && sent < limit && ($unsigned($random(seed)) % 100) < in_pct) begin
                    s_valid = 1;
                    s_data  = sym[sent];
                end
                m_ready = ($unsigned($random(seed)) % 100) < out_pct;
                #1;
                took = s_valid && s_ready;
                gave = m_valid && m_ready;
                if (hold && (!m_valid || m_data !== held_bit)) begin
                    $display("FAIL output changed while stalled at bit %0d", got);
                    errors = errors + 1;
                end
                hold = m_valid && !m_ready;
                held_bit = m_data;
                if (gave) begin
                    if (got >= n_exp || m_data !== expect_bit[got]) begin
                        if (errors < 5) $display("FAIL bit %0d: got %b", got, m_data);
                        errors = errors + 1;
                    end
                    got = got + 1;
                end
                @(posedge clk);
                #1;
                if (took) begin s_valid = 0; sent = sent + 1; end
                cycles = cycles + 1;
                idle = (sent == limit && !m_valid) ? idle + 1 : 0;
            end
        end
    endtask

    task reset_dut;
        begin
            @(negedge clk) rst = 1; s_valid = 0; m_ready = 0;
            repeat (3) @(negedge clk);
            if (m_valid) begin $display("FAIL valid after reset"); errors = errors + 1; end
            rst = 0;
        end
    endtask

    task check_count(input integer want);
        if (got != want) begin
            $display("FAIL expected %0d bits, got %0d", want, got);
            errors = errors + 1;
        end
    endtask

    initial begin
        if (!$value$plusargs("vec=%s", file)) begin $display("FAIL no +vec"); $fatal; end
        errors = 0; seed = 7;
        fd = $fopen(file, "r");
        if (fd == 0) begin $display("FAIL cannot open vector file"); $fatal; end
        code = $fscanf(fd, "%d %d", n_sym, n_exp);
        for (i = 0; i < n_sym; i = i + 1) code = $fscanf(fd, "%h", sym[i]);
        for (i = 0; i < n_exp; i = i + 1) code = $fscanf(fd, "%b", expect_bit[i]);
        $fclose(fd);
        if (code != 1 || n_exp < 100) begin $display("FAIL bad vector file"); $fatal; end

        reset_dut;
        run(n_sym, 100, 100);
        check_count(n_exp);
        if (cycles > n_sym * (FOLDED ? 9 : 1) + 60) begin
            $display("FAIL too slow: %0d clocks for %0d symbols", cycles, n_sym);
            errors = errors + 1;
        end

        // Stop part way through a block, reset, then the whole stream again.
        reset_dut;
        run(TB_LEN*5 + 17, 100, 100);
        reset_dut;
        run(n_sym, 60, 60);
        check_count(n_exp);

        // Slow sink, then slow source.
        reset_dut;
        run(n_sym / 2, 100, 20);
        reset_dut;
        run(n_sym / 2, 20, 100);

        if (errors != 0) begin $display("FAIL %0d errors", errors); $fatal; end
        $display("PASS SOFT_BITS=%0d TB_LEN=%0d FOLDED=%0d %0d bits", SOFT_BITS, TB_LEN, FOLDED, n_exp);
        $finish;
    end
endmodule

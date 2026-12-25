// Works the keys and switches of the board demo, reads the seven segment displays
// back into numbers and compares them with the counts predicted in Python.
`timescale 1ns/1ps
module tb_demo;
    parameter RUN_BASE = 2000;
    parameter FOLDED   = 0;

    reg        clk = 0;
    reg  [3:0] key = 4'b1110;
    reg  [9:0] sw  = 0;
    wire [9:0] led;
    wire [6:0] h0, h1, h2, h3, h4, h5;
    always #10 clk = ~clk;

    de10_viterbi_top #(.RUN_BASE(RUN_BASE), .FOLDED(FOLDED)) dut (
        .CLOCK_50(clk), .KEY(key), .SW(sw), .LEDR(led),
        .HEX0(h0), .HEX1(h1), .HEX2(h2), .HEX3(h3), .HEX4(h4), .HEX5(h5));

    integer errors = 0, runs = 0, fd, code, level, want_bits, want_chan;
    reg [8*256-1:0] file;

    function integer digit(input [6:0] seg);
        case (~seg)
            7'h3f: digit = 0;
            7'h06: digit = 1;
            7'h5b: digit = 2;
            7'h4f: digit = 3;
            7'h66: digit = 4;
            7'h6d: digit = 5;
            7'h7d: digit = 6;
            7'h07: digit = 7;
            7'h7f: digit = 8;
            7'h6f: digit = 9;
            default: digit = -1000000;
        endcase
    endfunction

    function integer shown(input integer unused);
        shown = digit(h0) + 10*digit(h1) + 100*digit(h2) + 1000*digit(h3)
              + 10000*digit(h4) + 100000*digit(h5);
    endfunction

    task check(input integer got, input integer want, input [8*16-1:0] what);
        if (got != want) begin
            $display("FAIL level %0d %0s: display %0d, model %0d", level, what, got, want);
            errors = errors + 1;
        end
    endtask

    task press_start;
        begin
            key[1] = 0;
            repeat (10) @(negedge clk);
            key[1] = 1;
        end
    endtask

    initial begin
        if (!$value$plusargs("expect=%s", file)) begin $display("FAIL no +expect"); $fatal; end
        fd = $fopen(file, "r");
        if (fd == 0) begin $display("FAIL cannot open expected counts"); $fatal; end
        repeat (5) @(negedge clk);
        key[0] = 1;
        repeat (5) @(negedge clk);
        check(shown(0), 0, "after reset");

        code = $fscanf(fd, "%d %d %d", level, want_bits, want_chan);
        while (code == 3) begin
            sw = 0;
            sw[3:0] = level;
            repeat (5) @(negedge clk);
            press_start;
            sw[3:0] = ~sw[3:0];    // must have no effect during a run
            check(led[9], 1, "running led");
            while (!led[8]) @(negedge clk);
            repeat (5) @(negedge clk);
            check(led[3:0], level, "level leds");
            check(shown(0), want_bits, "bit errors");
            sw[9] = 1;
            repeat (5) @(negedge clk);
            check(shown(0), want_chan, "channel errors");
            check(led[9], 0, "running led");
            runs = runs + 1;
            code = $fscanf(fd, "%d %d %d", level, want_bits, want_chan);
        end
        $fclose(fd);

        press_start;
        repeat (500) @(negedge clk);
        key[0] = 0;
        repeat (3) @(negedge clk);
        check(led[9:8], 0, "leds in reset");
        check(shown(0), 0, "count in reset");

        if (errors != 0 || runs == 0) begin $display("FAIL %0d errors, %0d runs", errors, runs); $fatal; end
        $display("PASS demo top FOLDED=%0d, %0d runs", FOLDED, runs);
        $finish;
    end
endmodule

// BPSK, Gaussian noise and a 3-bit quantizer for one code bit.
module soft_channel (
    input  wire         code_bit,
    input  wire [23:0]  rnd,
    input  wire [174:0] th,
    output wire [2:0]   level
);
    wire [6:0] above;
    genvar k;
    generate
        for (k = 0; k < 7; k = k + 1) begin : cmp
            assign above[k] = ({1'b0, rnd} >= th[k*25 +: 25]);
        end
    endgenerate

    // The thresholds are sorted, so the number of ones is the soft value.
    wire [2:0] count = {2'b0, above[0]} + {2'b0, above[1]} + {2'b0, above[2]} + {2'b0, above[3]}
                     + {2'b0, above[4]} + {2'b0, above[5]} + {2'b0, above[6]};

    // The channel is symmetric, so a sent 1 is the mirror image.
    assign level = count ^ {3{code_bit}};
endmodule

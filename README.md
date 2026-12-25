# Viterbi decoder in Verilog

A decoder that corrects bit errors on a noisy radio link. It handles the rate 1/2, K=7 convolutional code (generators 171 and 133 octal) used on many space links, and takes 3-bit soft inputs, meaning each received bit comes with how sure the receiver is about it. The target is the Terasic DE10-Standard board (Cyclone V 5CSXFC6D6F31C6).

It has been simulated only. It has not been compiled in Quartus or run on the board.

![Bit error rate](results/ber.png)

## How it works

The encoder is a 6-bit shift register, so it has 64 states. The decoder tracks the cheapest path into each state.

1. `branch_metric.v` works out how badly the received pair fits each of the codes 00, 01, 10 and 11.
2. `acs_parallel.v` has 64 add-compare-select units. Each one adds the new cost to the two paths entering its state, keeps the cheaper one and stores a decision bit. The 8-bit costs are allowed to wrap, and are compared by the sign of their difference. Compared costs are never more than 126 apart, so this is safe.
3. `traceback.v` writes the decisions to block RAM and follows them backwards, 64 steps to find a reliable state and then 64 more to read out the bits.

The input and output use valid/ready handshakes. It takes one symbol (two coded bits) per clock and gives one data bit, 259 symbols later. `SOFT_BITS` and `TB_LEN` (traceback length) are parameters. `FOLDED=1` uses 8 units instead of 64 and takes 9 clocks per symbol.

## Running it

Needs Icarus Verilog, Verilator and Python. Yosys is only for `synth.sh`.

```
pip install -r requirements.txt
./run_tests.sh                               # all checks
./check_tests.sh                             # plants 9 bugs, each must make a test fail
python python/ber_rtl.py build/ber/ber       # BER curve, slow, run the tests first
python python/study.py                       # width and traceback study, slow
./synth.sh                                   # resource estimate
```

Set `PYTHON` to use a certain Python with the scripts.

## Results

The Verilog matches a Python model bit for bit on clean, noisy, random and full-scale input, with random stalls and with a reset in the middle. The configurations tested cover 1 to 4 soft bits, traceback 32 to 64, and both versions, but not every combination. The model itself is checked against a brute force search on short messages.

The bit error rate (BER) comes from the Verilog itself running in Verilator with simulated Gaussian noise.

| Eb/N0 (dB) | Uncoded (theory) | Verilog, 3-bit | Floating point model | Union bound |
| ---: | ---: | ---: | ---: | ---: |
| 2.0 | 3.8e-02 | 7.5e-03 | 5.1e-03 | not useful |
| 3.0 | 2.3e-02 | 6.4e-04 | 4.0e-04 | 7.8e-04 |
| 4.0 | 1.3e-02 | 3.4e-05 | 1.5e-05 | 1.9e-05 |
| 4.5 | 8.8e-03 | 6.3e-06 | 3.2e-06 | 3.0e-06 |
| 5.0 | 6.0e-03 | 9.3e-07 | 3.4e-07 | 4.4e-07 |

The 5.0 dB row rests on only 186 errors for the Verilog and 70 for the model.

At a BER of 1e-5 uncoded BPSK needs 9.59 dB and the Verilog needs 4.36 dB, a coding gain of 5.2 dB. The floating point model needs 4.13 dB, so 3-bit inputs cost 0.23 dB. The CCSDS report 130.1-G-3 gives about 5.5 dB of gain for this code at the same error rate.

From the Python model at 4 dB, the BER is 5.1e-3 with 1-bit inputs, 1.1e-4 with 2 bits, 2.6e-5 with 3 bits and 1.9e-5 with 4 bits. Those come from 20 million bits each, so the small ones are good to about 15%. The traceback starts from state 0 to avoid searching 64 costs for the best one. That needs a longer traceback: at 3 dB and length 32 the BER is 2.7 times higher than starting from the best state, and at length 64 the two are within 1%.

Yosys estimates for Cyclone V, which are not Quartus results:

| Version | Look-up tables | Flip-flops | M10K RAM blocks | Clocks per symbol |
| --- | ---: | ---: | ---: | ---: |
| 64 units | 2398 | 695 | 4 | 1 |
| 8 units | 1079 | 1163 | 4 | 9 |

The small version saves less than you might expect because it has to hold the old and new costs at the same time.

## Board demo

`demo/` puts a data source, encoder, noise generator, decoder and error counters on the chip. The noise generator compares random numbers with stored thresholds, which gives the same statistics as Gaussian noise after a 3-bit quantizer. Its testbench reads the seven segment outputs and compares the counts with the exact values predicted in Python.

| Control | Function |
| --- | --- |
| KEY0, KEY1 | reset, start a run |
| SW3-SW0 | noise: 0 is none, 1 is 7.0 dB Eb/N0, each step is 0.5 dB worse |
| SW5-SW4 | run length: 10^6, 10^7, 10^8 or 10^9 bits |
| SW9 | show decoded errors (0) or channel errors before decoding (1) |
| LEDR9, LEDR8, LEDR7 | running, done, counter full |

Open `quartus/viterbi.qpf` to build it. The pins are assigned.

## Limits

- Timing at 50 MHz and the real resource use are unknown until it goes through Quartus.
- There is no end of frame. The last bits come out only when more symbols are pushed in.
- It does not work out which received bit is the first of a pair.
- CCSDS inverts the second coded bit. This design does not, so invert that input for a CCSDS stream.
- No punctured (higher rate) codes.
- The channel is ideal Gaussian noise, with no carrier or timing errors.

"""Predicts the exact counts the board demo should show, from the golden model.

usage: demo_model.py out_file run_len level [level ...]
Runs are done back to back, so the noise generator carries on between them.
"""
import sys
import numpy as np
import viterbi_model as vm
from make_channel_table import thresholds

MASK = (1 << 64) - 1
LATENCY = 4 * 64 + 3


def xorshift(x):
    x ^= (x << 13) & MASK
    x ^= x >> 7
    return x ^ ((x << 17) & MASK)


def prbs23(n):
    state, out = (1 << 23) - 1, np.empty(n, dtype=np.uint8)
    for i in range(n):
        b = ((state >> 22) ^ (state >> 17)) & 1
        state = ((state << 1) | b) & ((1 << 23) - 1)
        out[i] = b
    return out


def run(x, level, run_len):
    n = run_len + LATENCY
    bits = prbs23(n)
    code = vm.encode(bits)
    rnd = np.empty((n, 2), dtype=np.int64)
    for i in range(n):
        rnd[i] = x >> 40, (x >> 8) & 0xFFFFFF
        x = xorshift(x)
    q = (rnd[:, :, None] >= np.array(thresholds(level))).sum(axis=2)
    soft = np.where(code == 1, 7 - q, q)
    channel_errors = int(((soft >= 4) != code)[:run_len].sum())
    # Rows past the end only complete the last block and never reach the output.
    out, _ = vm.decode_soft(np.vstack([soft, np.zeros((64, 2), dtype=np.int64)]))
    return x, int((out[:run_len] != bits[:run_len]).sum()), channel_errors


if __name__ == "__main__":
    run_len, x = int(sys.argv[2]), 0x9E3779B97F4A7C15
    with open(sys.argv[1], "w") as f:
        for level in map(int, sys.argv[3:]):
            x, errors, channel_errors = run(x, level, run_len)
            f.write(f"{level} {errors} {channel_errors}\n")
            print(f"level {level}: {errors} bit errors, {channel_errors} channel errors in {run_len} bits")

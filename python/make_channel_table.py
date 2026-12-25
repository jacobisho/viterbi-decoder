"""Writes demo/channel_table.v (or the file named on the command line), the noise thresholds for each switch setting.

After the 3-bit quantizer a received 0 can only take eight values, so white Gaussian
noise can be produced exactly by comparing one uniform random number with seven
cumulative probabilities.
"""
import sys
from pathlib import Path
import numpy as np
from scipy.stats import norm
from viterbi_model import sigma

STEP = 0.4
RND_BITS = 24


def level_to_db(level):
    return None if level == 0 else 7.5 - 0.5 * level


def thresholds(level):
    if level == 0:
        return [1 << RND_BITS] * 7
    edges = (np.arange(1, 8) - 4) * STEP
    p = norm.cdf((edges + 1.0) / sigma(level_to_db(level)))
    return [int(round(x * (1 << RND_BITS))) for x in p]


def main():
    width = RND_BITS + 1
    lines = [
        "// Written by python/make_channel_table.py. Do not edit.",
        "// Slice k is 2^24 times the chance that a sent 0 gives a soft value of k or less.",
        "module channel_table (",
        "    input  wire [3:0] level,",
        f"    output reg  [{7 * width - 1}:0] th",
        ");",
        "    always @*",
        "        case (level)",
    ]
    for level in range(16):
        db = level_to_db(level)
        label = "4'd%d" % level if level < 15 else "default"
        words = ", ".join(f"{width}'d{t}" for t in reversed(thresholds(level)))
        lines.append(f"            // {'no noise' if db is None else f'Eb/N0 = {db:.1f} dB'}")
        lines.append(f"            {label}: th = {{{words}}};")
    lines += ["        endcase", "endmodule", ""]
    default = Path(__file__).resolve().parent.parent / "demo" / "channel_table.v"
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else default
    path.write_text("\n".join(lines))


if __name__ == "__main__":
    main()

"""Writes test vectors for the Verilog testbench.

Line 1: number of symbols, number of expected output bits. Then one hex value per
symbol {soft171, soft133} and one line per expected output bit.
"""
import sys
from pathlib import Path
import numpy as np
import viterbi_model as vm


def soft_pattern(kind, n, soft_bits, rng):
    top = (1 << soft_bits) - 1
    if kind == "garbage":                 # no code structure, pushes metrics apart
        return None, rng.integers(0, top + 1, (n, 2))
    if kind == "extreme":                 # full-scale runs, long enough to saturate the spread
        runs = np.repeat(rng.integers(0, 2, (n // 9 + 1, 2)), 9, axis=0)[:n]
        return None, runs * top
    bits = rng.integers(0, 2, n, dtype=np.uint8)
    code = vm.encode(bits)
    if kind == "clean":
        return bits, code.astype(np.int64) * top
    step = {1: 1.0, 2: 0.8, 3: 0.4, 4: 0.2}[soft_bits]
    return bits, vm.quantize(vm.channel(code, 2.0, rng), soft_bits, step)


def write(path, kind, n, soft_bits, tb_len, seed):
    rng = np.random.default_rng(seed)
    bits, soft = soft_pattern(kind, n, soft_bits, rng)
    out, spread = vm.decode_soft(soft, soft_bits, tb_len)
    # The hardware gives bit n when symbol n + 4*tb_len + 3 arrives.
    out = out[: max(0, n - (4 * tb_len + 3))]
    with open(path, "w") as f:
        f.write(f"{n} {len(out)}\n")
        words = (soft[:, 0] << soft_bits) | soft[:, 1]
        f.write("\n".join(f"{w:02x}" for w in words) + "\n")
        f.write("\n".join(map(str, out)) + "\n")
    errors = "" if bits is None else f", {int((out != bits[:len(out)]).sum())} bit errors left"
    if kind == "clean":
        assert np.array_equal(out, bits[: len(out)])
    print(f"{path.name}: {n} symbols, largest compare difference {spread:.0f}{errors}")


if __name__ == "__main__":
    out_dir = Path(sys.argv[1])
    soft_bits, tb_len, n = map(int, sys.argv[2:5])
    out_dir.mkdir(parents=True, exist_ok=True)
    for i, kind in enumerate(["clean", "noisy", "garbage", "extreme"]):
        write(out_dir / f"{kind}.txt", kind, n, soft_bits, tb_len, 100 + i)

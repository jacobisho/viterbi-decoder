"""Quick statistical checks on the Verilog decoder. usage: check_ber.py ber_program"""
import subprocess
import sys
import numpy as np
import viterbi_model as vm


def rtl(db, bits, seed):
    line = subprocess.run([sys.argv[1], str(db), "0.4", str(bits), str(bits), str(seed)],
                          capture_output=True, text=True, check=True).stdout
    _, n, errors, ber, channel = line.split(",")
    return int(n), int(errors), float(ber), float(channel)


def model(db, bits, seed):
    rng = np.random.default_rng(seed)
    b = rng.integers(0, 2, bits, dtype=np.uint8)
    y = vm.channel(vm.encode(b), db, rng)
    q = vm.decode_soft(vm.quantize(y, 3, 0.4))[0]
    f = vm.decode_float(y)
    return np.mean(q != b[: len(q)]), np.mean(f != b[: len(f)])


# Long run: 10 million bits at an Eb/N0 where errors should be extremely rare.
n, errors, _, _ = rtl(8.0, 10_000_000, 1)
print(f"8 dB: {errors} errors in {n} bits, union bound {vm.union_bound(8.0)[0]:.1e}")
assert errors == 0

for db, bits in ((2.0, 2_000_000), (3.0, 4_000_000)):
    _, errors, ber, channel = rtl(db, bits, 2)
    q, f = model(db, bits, 3)
    theory = vm.uncoded_ber(db - 10 * np.log10(2))
    print(f"{db} dB: RTL {ber:.2e}, 3-bit model {q:.2e}, float model {f:.2e}, "
          f"before decoding {channel:.4f} (theory {theory:.4f})")
    # Errors come in bursts, so 15% is a wide but useful window at these counts.
    assert abs(ber / q - 1) < 0.15
    assert f < ber
    assert abs(channel / theory - 1) < 0.01

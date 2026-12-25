"""BER curve of the actual Verilog (through Verilator) next to the float model,
the union bound and uncoded BPSK. Takes a few minutes.

usage: ber_rtl.py path/to/ber_program     writes results/ber.csv and results/ber.png
       ber_rtl.py --plot                  redraws the plot from ber.csv
"""
import subprocess
import sys
from pathlib import Path
import numpy as np
import viterbi_model as vm

OUT = Path(__file__).resolve().parent.parent / "results"
STEP = 0.4
MAX_BITS, MIN_ERRORS = 200_000_000, 2000


def float_ber(db, seed):
    rng = np.random.default_rng(seed)
    errors = total = 0
    while errors < MIN_ERRORS and total < MAX_BITS:
        bits = rng.integers(0, 2, 4_000_000, dtype=np.uint8)
        out = vm.decode_float(vm.channel(vm.encode(bits), db, rng))
        errors += int((out != bits[: len(out)]).sum())
        total += len(out)
    return total, errors


def measure(program):
    rows = []
    for i, db in enumerate(np.arange(0, 5.01, 0.5)):
        line = subprocess.run([program, str(db), str(STEP), str(MAX_BITS), str(MIN_ERRORS), str(10 + i)],
                              capture_output=True, text=True, check=True).stdout.strip()
        _, bits, errors, ber, channel = line.split(",")
        f_bits, f_errors = float_ber(db, 50 + i)
        rows.append([float(db), int(bits), int(errors), float(ber), float(channel), f_bits, f_errors, f_errors / f_bits])
        print(rows[-1], flush=True)
    with open(OUT / "ber.csv", "w") as f:
        f.write("ebn0_db,rtl_bits,rtl_errors,rtl_ber,rtl_channel_ber,float_bits,float_errors,float_ber\n")
        for r in rows:
            f.write("%.1f,%d,%d,%.3e,%.3e,%d,%d,%.3e\n" % tuple(r))


def needed(db, ber, target):
    """Eb/N0 where the curve crosses target, straight line in log BER."""
    y = np.log10(ber)
    return float(np.interp(-np.log10(target), -y, db))


def report():
    d = np.genfromtxt(OUT / "ber.csv", delimiter=",", names=True)
    db = d["ebn0_db"]
    x = np.arange(0, 11, 0.01)
    for target in (1e-3, 1e-4, 1e-5):
        u, r, f = (needed(x, vm.uncoded_ber(x), target), needed(db, d["rtl_ber"], target),
                   needed(db, d["float_ber"], target))
        print(f"BER {target:.0e}: uncoded {u:.2f} dB, RTL {r:.2f} dB, float {f:.2f} dB, "
              f"RTL coding gain {u - r:.2f} dB, loss to float {r - f:.2f} dB")

    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, ax = plt.subplots(figsize=(7, 5))
    ax.semilogy(x, vm.uncoded_ber(x), color="0.45", ls="--", label="Uncoded BPSK (theory)")
    b = np.arange(3, 5.6, 0.05)
    ax.semilogy(b, vm.union_bound(b), color="tab:green", ls=":", lw=2, label="Union bound, ideal soft decisions")
    ax.semilogy(db, d["float_ber"], color="tab:blue", marker="s", ms=5, label="Floating point model")
    ax.semilogy(db, d["rtl_ber"], color="tab:red", marker="o", ms=5, label="Verilog, 3-bit input, simulated")
    ax.set(xlim=(0, 10), ylim=(1e-7, 1), xlabel="Eb/N0 (dB)", ylabel="Bit error rate",
           title="K=7 rate 1/2 Viterbi decoder, traceback 64")
    ax.grid(True, which="major", color="0.88")
    ax.legend(frameon=False)
    fig.tight_layout()
    fig.savefig(OUT / "ber.png", dpi=150)


if __name__ == "__main__":
    if sys.argv[1] != "--plot":
        measure(sys.argv[1])
    report()

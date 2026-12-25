"""Model study: quantizer step, soft bits, traceback length. Writes results/study_*.csv"""
from pathlib import Path
import numpy as np
import viterbi_model as vm

OUT = Path(__file__).resolve().parent.parent / "results"


def ber(decode, bits, y):
    out = decode(y)
    # Leave out the first bits, which benefit from the known start state.
    return np.mean(out[1000:] != bits[1000:len(out)])


def make(n, db, seed):
    rng = np.random.default_rng(seed)
    bits = rng.integers(0, 2, n, dtype=np.uint8)
    return bits, vm.channel(vm.encode(bits), db, rng)


def save(name, header, rows):
    text = "\n".join([header] + [",".join(f"{v:.4g}" if isinstance(v, float) else str(v) for v in r) for r in rows])
    (OUT / name).write_text(text + "\n")
    print(f"\n{name}\n{text}", flush=True)


def soft_bits_study():
    """Best step for each width at 3 dB, then BER over a range of Eb/N0."""
    bits, y = make(4_000_000, 3.0, 1)
    rows, best = [], {1: 1.0}
    for q, steps in {2: (0.4, 0.5, 0.6, 0.7, 0.8), 3: (0.3, 0.35, 0.4, 0.45, 0.5, 0.6),
                     4: (0.15, 0.2, 0.25, 0.3, 0.35, 0.4)}.items():
        res = [(ber(lambda v: vm.decode_soft(vm.quantize(v, q, st), q)[0], bits, y), st) for st in steps]
        rows += [(q, st, float(b)) for b, st in res]
        best[q] = min(res)[1]
    save("study_step.csv", "soft_bits,step,ber_at_3dB", rows)

    rows = []
    for db in (2.0, 2.5, 3.0, 3.5, 4.0):
        bits, y = make(20_000_000 if db >= 3.5 else 4_000_000, db, 2)
        row = [db] + [float(ber(lambda v: vm.decode_soft(vm.quantize(v, q, best[q]), q)[0], bits, y)) for q in (1, 2, 3, 4)]
        rows.append(row + [float(ber(vm.decode_float, bits, y))])
    save("study_bits.csv", "ebn0_db,1bit,2bit,3bit,4bit,float", rows)


def traceback_study():
    rows = []
    for db in (3.0, 4.0):
        bits, y = make(4_000_000 if db < 3.5 else 20_000_000, db, 3)
        soft = vm.quantize(y, 3, 0.4)
        for tb in (16, 24, 32, 40, 48, 64, 96, 128):
            rows.append((db, tb,
                         float(ber(lambda v: vm.decode_soft(v, 3, tb)[0], bits, soft)),
                         float(ber(lambda v: vm.decode_soft(v, 3, tb, best_start=True)[0], bits, soft))))
    save("study_traceback.csv", "ebn0_db,tb_len,ber_start_state0,ber_start_best_state", rows)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    soft_bits_study()
    traceback_study()

"""Golden model of the decoder, channel helpers and code distance spectrum.

The path metrics here are plain integers that never wrap. The Verilog uses 8-bit
metrics that do wrap, so matching this model also checks the wrap-around compare.
"""
import numpy as np
from numba import njit
from scipy.stats import norm

G1, G0 = 0o171, 0o133


def _parity(x):
    return bin(x).count("1") & 1


# CODE[w] is the 2-bit encoder output for the 7-bit window {new bit, state}
CODE = np.array([_parity(w & G1) * 2 + _parity(w & G0) for w in range(128)], dtype=np.int64)


@njit(cache=True)
def _encode(bits, code):
    state = 0
    out = np.empty((len(bits), 2), dtype=np.uint8)
    for t in range(len(bits)):
        w = (int(bits[t]) << 6) | state
        out[t, 0] = code[w] >> 1
        out[t, 1] = code[w] & 1
        state = w >> 1
    return out


def encode(bits):
    return _encode(np.asarray(bits, dtype=np.uint8), CODE)


@njit(cache=True)
def _decode(cost, code, tb_len, bias, best_start):
    """cost[t, i, b] is the cost of saying code bit i at time t was b."""
    n = cost.shape[0]
    blocks = n // tb_len
    pm = np.full(64, bias, dtype=cost.dtype)
    pm[0] = 0
    new = np.empty_like(pm)
    dec = np.empty((n, 64), dtype=np.uint8)
    starts = np.zeros(blocks, dtype=np.int64)
    out = np.empty(max(blocks - 1, 0) * tb_len, dtype=np.uint8)
    spread = 0.0
    for t in range(n):
        for s in range(64):
            p = (s << 1) & 63
            w = ((s >> 5) << 6) | p
            c0, c1 = code[w], code[w + 1]
            a0 = pm[p] + cost[t, 0, c0 >> 1] + cost[t, 1, c0 & 1]
            a1 = pm[p + 1] + cost[t, 0, c1 >> 1] + cost[t, 1, c1 & 1]
            spread = max(spread, abs(a1 - a0))
            if a1 < a0:
                new[s] = a1
                dec[t, s] = 1
            else:
                new[s] = a0
                dec[t, s] = 0
        low = new.min()
        for s in range(64):
            pm[s] = new[s] - low
        if best_start and (t + 1) % tb_len == 0:
            starts[(t + 1) // tb_len - 1] = np.argmin(pm)
    # Block b is decoded after tracing block b+1 from its last row.
    for b in range(blocks - 1):
        s = starts[b + 1]
        for t in range((b + 2) * tb_len - 1, (b + 1) * tb_len - 1, -1):
            s = ((s << 1) & 63) | dec[t, s]
        for t in range((b + 1) * tb_len - 1, b * tb_len - 1, -1):
            out[t] = s >> 5
            s = ((s << 1) & 63) | dec[t, s]
    return out, spread


def decode_soft(soft, soft_bits=3, tb_len=64, best_start=False):
    """soft is (n, 2) integers. Returns the decoded bits and the largest metric
    difference that any compare saw."""
    top = (1 << soft_bits) - 1
    soft = np.asarray(soft, dtype=np.int64)
    cost = np.stack([soft, top - soft], axis=2)
    return _decode(cost, CODE, tb_len, 6 * top, best_start)


def decode_float(y, tb_len=64, best_start=False):
    """y is (n, 2) channel samples, where bit 1 was sent as +1 and bit 0 as -1."""
    cost = np.stack([y, -y], axis=2).astype(np.float64)
    return _decode(cost, CODE, tb_len, 6.0, best_start)[0]


def sigma(ebn0_db):
    """Noise standard deviation for unit amplitude BPSK at rate 1/2."""
    return np.sqrt(1.0 / 10 ** (ebn0_db / 10))


def channel(code_bits, ebn0_db, rng):
    return 2.0 * code_bits - 1.0 + sigma(ebn0_db) * rng.standard_normal(code_bits.shape)


def quantize(y, soft_bits=3, step=0.5):
    half = 1 << (soft_bits - 1)
    return np.clip(np.floor(y / step) + half, 0, 2 * half - 1).astype(np.int64)


def uncoded_ber(ebn0_db):
    return norm.sf(np.sqrt(2 * 10 ** (np.asarray(ebn0_db) / 10)))


def bit_weight_spectrum(max_d=30):
    """B[d]: total number of wrong data bits over all error paths of weight d."""
    paths = np.zeros((64, max_d + 1))
    bits = np.zeros((64, max_d + 1))
    total = np.zeros(max_d + 1)
    w0 = bin(int(CODE[64])).count("1")
    paths[32, w0] = bits[32, w0] = 1
    while paths.any():
        p2, b2 = np.zeros_like(paths), np.zeros_like(bits)
        for s in range(1, 64):
            for u in (0, 1):
                w = (u << 6) | s
                k = bin(int(CODE[w])).count("1")
                ns = w >> 1
                p = np.r_[np.zeros(k), paths[s, : max_d + 1 - k]]
                b = np.r_[np.zeros(k), bits[s, : max_d + 1 - k]] + u * p
                p2[ns] += p
                b2[ns] += b
        total += b2[0]
        p2[0] = b2[0] = 0
        paths, bits = p2, b2
    return total


def union_bound(ebn0_db, max_d=30):
    """Upper bound on BER for ideal soft decisions and unlimited traceback."""
    b = bit_weight_spectrum(max_d)
    d = np.arange(max_d + 1)
    snr = 10 ** (np.atleast_1d(ebn0_db) / 10)
    return np.array([np.sum(b * norm.sf(np.sqrt(d * x))) for x in snr])

"""Checks the golden model against things worked out separately from it."""
import itertools
import numpy as np
import viterbi_model as vm


def test_encoder_impulse_response():
    # A single 1 reads the generator taps out, newest first: 171 and 133 octal.
    out = vm.encode([1, 0, 0, 0, 0, 0, 0])
    assert out[:, 0].tolist() == [1, 1, 1, 1, 0, 0, 1]
    assert out[:, 1].tolist() == [1, 0, 1, 1, 0, 1, 1]


def test_weight_spectrum_matches_published():
    # First terms as listed in the scikit-dsp-comm convolutional code tables.
    b = vm.bit_weight_spectrum(17)
    assert not b[:10].any()
    assert b[10:18].tolist() == [36, 0, 211, 0, 1404, 0, 11633, 0]


def test_matches_brute_force_maximum_likelihood():
    # Try all 2^10 messages and take the nearest one. The zeros after the message
    # bring the encoder back to state 0 and fill the traceback.
    rng = np.random.default_rng(5)
    k, tb = 10, 16
    messages = np.array(list(itertools.product((0, 1), repeat=k)), dtype=np.uint8)
    words = np.array([vm.encode(np.r_[m, np.zeros(6, np.uint8)]) for m in messages])
    compared = nontrivial = 0
    for _ in range(1000):
        m = rng.integers(0, 2, k, dtype=np.uint8)
        y = vm.channel(vm.encode(np.r_[m, np.zeros(2 * tb - k, np.uint8)]), 0.0, rng)
        soft = vm.quantize(y, 3, 0.4)
        # A known tail: no noise after the 16 real symbols.
        soft[16:] = 0
        r = soft[:16]
        dist = np.where(words == 1, 7 - r, r).sum(axis=(1, 2))
        if (dist == dist.min()).sum() > 1:
            continue
        best = messages[dist.argmin()]
        # The decoder is not told that the tail is zero. Skip the few cases where it
        # picked a message outside the brute force list.
        got = vm.decode_soft(soft, 3, tb)[0][:16]
        if got[10:].any():
            continue
        assert np.array_equal(got[:10], best)
        compared += 1
        nontrivial += not np.array_equal(best, m)
    # nontrivial counts cases where the nearest message is not the one that was sent
    assert compared > 700 and nontrivial > 20


def test_metric_difference_bound():
    # Worst difference seen by any compare must stay under the 126 used to size PM_BITS.
    rng = np.random.default_rng(6)
    worst = 0
    for run in (1, 3, 7, 14, 40):
        soft = 7 * np.repeat(rng.integers(0, 2, (20000 // run, 2)), run, axis=0)
        worst = max(worst, vm.decode_soft(soft)[1])
    assert 64 <= worst <= 126


def test_quantizer_corners():
    y = np.array([-9.0, -1.21, -1.19, -0.01, 0.01, 1.19, 1.21, 9.0])
    assert vm.quantize(y, 3, 0.4).tolist() == [0, 0, 1, 3, 4, 6, 7, 7]

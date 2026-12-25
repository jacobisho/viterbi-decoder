// Runs the Verilated decoder over a simulated BPSK link and counts bit errors.
// usage: ber EbN0_dB step max_bits min_errors seed
// Stops at max_bits, or once it has min_errors and at least 4 million bits.
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <random>
#include "Vviterbi_decoder.h"
#include "verilated.h"

int main(int argc, char** argv) {
    if (argc != 6) return 2;
    const double ebn0 = atof(argv[1]), step = atof(argv[2]);
    const uint64_t max_bits = strtoull(argv[3], nullptr, 10);
    const uint64_t min_errors = strtoull(argv[4], nullptr, 10);
    std::mt19937_64 rng(strtoull(argv[5], nullptr, 10));
    std::normal_distribution<double> gauss(0.0, std::sqrt(1.0 / std::pow(10.0, ebn0 / 10.0)));
    const int half = 1 << (SOFT_BITS - 1);

    auto soft = [&](int bit) {
        int q = int(std::floor(((bit ? 1.0 : -1.0) + gauss(rng)) / step)) + half;
        return q < 0 ? 0 : (q > 2 * half - 1 ? 2 * half - 1 : q);
    };

    Vviterbi_decoder dut;
    auto tick = [&] { dut.clk = 0; dut.eval(); dut.clk = 1; dut.eval(); };
    dut.rst = 1; dut.s_valid = 0; dut.m_ready = 1;
    tick(); tick();
    dut.rst = 0;

    std::deque<uint8_t> sent;
    unsigned state = 0;
    uint64_t bits = 0, errors = 0, channel_errors = 0, symbols = 0;
    while (bits < max_bits && (errors < min_errors || bits < 4000000)) {
        const int b = rng() >> 63;
        const unsigned window = (b << 6) | state;
        const int c1 = __builtin_parity(window & 0171), c0 = __builtin_parity(window & 0133);
        state = window >> 1;
        const int s1 = soft(c1), s0 = soft(c0);
        channel_errors += ((s1 >= half) != c1) + ((s0 >= half) != c0);
        sent.push_back(b);
        symbols++;
        dut.s_valid = 1;
        dut.s_data = (s1 << SOFT_BITS) | s0;
        tick();
        if (dut.m_valid) {
            errors += dut.m_data != sent.front();
            sent.pop_front();
            bits++;
        }
    }
    printf("%.2f,%llu,%llu,%.4e,%.4e\n", ebn0, (unsigned long long)bits, (unsigned long long)errors,
           double(errors) / bits, double(channel_errors) / (2 * symbols));
}

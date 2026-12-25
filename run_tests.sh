#!/usr/bin/env bash
# Runs every check and stops at the first failure. Needs iverilog, verilator and Python.
set -euo pipefail
cd "$(dirname "$0")"
export PYTHONDONTWRITEBYTECODE=1
PY=${PYTHON:-python3}
B=${BUILD:-build}
mkdir -p "$B"

echo "== model"
"$PY" -m pytest -q -p no:cacheprovider python/test_model.py

echo "== lint"
verilator --quiet --lint-only -Wall rtl/*.v --top-module viterbi_decoder
verilator --quiet --lint-only -Wall -Wno-UNUSEDSIGNAL -Wno-SYNCASYNCNET rtl/*.v demo/*.v --top-module de10_viterbi_top

echo "== decoder against the model"
# soft bits, traceback length, folded, simulator
while read -r q tb folded sim; do
    vec="$B/vec_${q}_${tb}"
    [ -f "$vec/extreme.txt" ] || "$PY" python/make_vectors.py "$vec" "$q" "$tb" 3000 > /dev/null
    exe="$B/tb_${q}_${tb}_${folded}_${sim}"
    if [ "$sim" = iverilog ]; then
        iverilog -g2005 -Ptb_decoder.SOFT_BITS="$q" -Ptb_decoder.TB_LEN="$tb" \
            -Ptb_decoder.FOLDED="$folded" -o "$exe" tb/tb_decoder.v rtl/*.v
        run=(vvp -n "$exe")
    else
        verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -GSOFT_BITS="$q" -GTB_LEN="$tb" \
            -GFOLDED="$folded" --Mdir "$exe" --top-module tb_decoder tb/tb_decoder.v rtl/*.v \
            -o sim > "$exe.log" 2>&1 || { tail "$exe.log"; exit 1; }
        run=("$exe/sim")
    fi
    for kind in clean noisy garbage extreme; do
        "${run[@]}" "+vec=$vec/$kind.txt" > "$exe.out" 2>&1 || { cat "$exe.out"; exit 1; }
        grep -q PASS "$exe.out" || { cat "$exe.out"; exit 1; }
    done
    echo "pass: $q soft bits, traceback $tb, folded $folded, $sim"
done <<CONFIGS
3 64 0 iverilog
3 64 0 verilator
3 64 1 iverilog
3 64 1 verilator
3 48 0 verilator
1 32 0 verilator
2 40 1 verilator
4 64 0 verilator
CONFIGS

echo "== long run and BER"
verilator --cc --exe --build -O3 -Wall -CFLAGS "-O3 -DSOFT_BITS=3" --Mdir "$B/ber" \
    --top-module viterbi_decoder rtl/*.v tb/ber.cpp -o ber > "$B/ber.log" 2>&1 || { tail "$B/ber.log"; exit 1; }
"$PY" python/check_ber.py "$B/ber/ber"

echo "== board demo"
"$PY" python/make_channel_table.py "$B/channel_table.v"
cmp "$B/channel_table.v" demo/channel_table.v
"$PY" python/demo_model.py "$B/demo_short.txt" 2000 0 15 10 13 8
for folded in 0 1; do
    iverilog -g2005 -Ptb_demo.FOLDED=$folded -o "$B/demo_$folded" tb/tb_demo.v demo/*.v rtl/*.v
    vvp -n "$B/demo_$folded" "+expect=$B/demo_short.txt" | grep -E 'PASS|FAIL' | tee "$B/demo.out"
    grep -q PASS "$B/demo.out"
done
# The 10^6 bit run length that the board uses by default.
"$PY" python/demo_model.py "$B/demo_full.txt" 1000000 11 9
verilator --binary --timing -O3 -Wno-fatal -Wno-lint -Wno-style -GRUN_BASE=1000000 --Mdir "$B/demo_v" \
    --top-module tb_demo tb/tb_demo.v demo/*.v rtl/*.v -o sim > "$B/demo_v.log" 2>&1 || { tail "$B/demo_v.log"; exit 1; }
"$B/demo_v/sim" "+expect=$B/demo_full.txt" | grep -E 'PASS|FAIL' | tee "$B/demo.out"
grep -q PASS "$B/demo.out"

echo "ALL CHECKS PASSED"

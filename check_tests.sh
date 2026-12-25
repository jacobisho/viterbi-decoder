#!/usr/bin/env bash
# Breaks the design on purpose, one bug at a time, and makes sure a test fails.
set -euo pipefail
cd "$(dirname "$0")"
export PYTHONDONTWRITEBYTECODE=1
PY=${PYTHON:-python3}
B=${BUILD:-build}
W="$B/broken"
mkdir -p "$B"
"$PY" python/make_vectors.py "$B/vec_break" 3 64 2000 > /dev/null
"$PY" python/demo_model.py "$B/demo_break.txt" 2000 0 15 > /dev/null
missed=0

try() {  # name, test (tb_decoder or tb_demo), folded, file, sed expression
    rm -rf "$W"; mkdir -p "$W"
    cp -r rtl demo tb "$W/"
    if [ -n "$4" ]; then
        sed "$5" "$4" > "$W/$4"
        if cmp -s "$4" "$W/$4"; then echo "edit did not apply: $1"; exit 1; fi
    fi
    iverilog -g2005 -P"$2".FOLDED="$3" -s "$2" -o "$W/sim" "$W/tb/$2.v" "$W"/rtl/*.v "$W"/demo/*.v
    local result=passed kind
    if [ "$2" = tb_demo ]; then
        vvp -n "$W/sim" "+expect=$B/demo_break.txt" > "$W/out" 2>&1 || result=caught
    else
        for kind in noisy extreme; do
            vvp -n "$W/sim" "+vec=$B/vec_break/$kind.txt" > "$W/out" 2>&1 || { result=caught; break; }
        done
    fi
    echo "$result: $1"
    if [ -n "$4" ]; then [ $result = caught ] || missed=1; else [ $result = passed ] || missed=1; fi
}

try "no change, decoder (should pass)"        tb_decoder 0 "" ""
try "no change, demo (should pass)"           tb_demo    0 "" ""
try "path metrics one bit too narrow"         tb_decoder 0 rtl/viterbi_decoder.v 's/6\*BM_MAX + 1) + 1/6*BM_MAX + 1)/'
try "plain less-than on wrapped metrics"      tb_decoder 0 rtl/acs_unit.v 's/= diff\[PM_BITS-1\]/= (sum1 < sum0)/'
try "wrong generator in one path"             tb_decoder 0 rtl/acs_parallel.v "s/WIN1 & 7'o133/WIN1 \& 7'o135/"
try "decode starts from state 0, not traced"  tb_decoder 0 rtl/traceback.v "s/first ? trace_state/first ? 6'd0/"
try "output stall ignored"                    tb_decoder 0 rtl/viterbi_decoder.v 's/(!m_valid || m_ready) \&\& //'
try "metrics not cleared by reset"            tb_decoder 0 rtl/acs_parallel.v 's/if (rst)  /if (1'"'"'b0)/'
try "folded: second path has wrong code"      tb_decoder 1 rtl/acs_folded.v 's/= ~code0/= code0/'
try "demo: noise not mirrored for a 1"        tb_demo    0 demo/soft_channel.v 's/count ^ {3{code_bit}}/count/'
try "demo: carry lost in decimal counter"     tb_demo    0 demo/bcd_counter.v "s/carry = 2'd1/carry = 2'd0/"
rm -rf "$W"
[ $missed = 0 ] && echo "every planted bug was caught"

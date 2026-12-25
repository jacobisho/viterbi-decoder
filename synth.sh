#!/usr/bin/env bash
# Yosys resource estimate for Cyclone V. Not a Quartus result and no timing.
set -euo pipefail
cd "$(dirname "$0")"
out=results/yosys.txt
echo "$(yosys -V | cut -d' ' -f1,2), synth_intel_alm -family cyclonev" > "$out"
report() {  # title, top, parameter overrides, extra files
    local tmp; tmp=$(mktemp)
    yosys -q -p "read_verilog rtl/*.v $4; hierarchy -check -top $2 $3; synth_intel_alm -family cyclonev -top $2 -noiopad -noclkbuf; tee -q -o $tmp stat"
    awk -v title="$1" '/MISTRAL_ALUT/ {lut+=$1} /MISTRAL_FF/ {ff=$1} /MISTRAL_M10K/ {ram=$1} /MISTRAL_MLAB/ {mlab=$1}
        END {printf "%-34s ALUTs %5d  flip-flops %5d  M10K %d  MLAB cells %d\n", title, lut, ff, ram, mlab}' "$tmp" | tee -a "$out"
    rm -f "$tmp"
}
report "decoder, 64 ACS, traceback 64" viterbi_decoder "" ""
report "decoder, 8 ACS, traceback 64" viterbi_decoder "-chparam FOLDED 1" ""
report "decoder, 64 ACS, traceback 32" viterbi_decoder "-chparam TB_LEN 32" ""
report "decoder, 64 ACS, 1 soft bit" viterbi_decoder "-chparam SOFT_BITS 1" ""
report "decoder, 64 ACS, 4 soft bits" viterbi_decoder "-chparam SOFT_BITS 4" ""
report "board demo, 64 ACS" de10_viterbi_top "" "demo/*.v"

#!/bin/bash
# 从ORCA .out文件提取每步优化能量到CSV
# Usage: ./extract_energy.sh YP2CB_final_r2scan_opt.out
#        ./extract_energy.sh *.out

if [ $# -eq 0 ]; then
    echo "Usage: $0 <orca_output.out> [more .out files...]"
    exit 1
fi

for outfile in "$@"; do
    [ ! -f "$outfile" ] && echo "Skip: $outfile not found" && continue
    csv="${outfile%.out}_energy.csv"

    echo "Step,Energy_Eh,Delta_E_Eh" > "$csv"

    cat "$outfile" | tr -cd '\11\12\15\40-\176' | \
    grep "FINAL SINGLE POINT ENERGY" | awk '{print $5}' | \
    awk 'NR==1 { printf "1,%s,0.0\n",$1; prev=$1; next }
         { printf "%d,%s,%.10f\n", NR, $1, $1-prev; prev=$1 }' >> "$csv"

    nsteps=$(tail -n +2 "$csv" | wc -l)
    last_e=$(tail -1 "$csv" | cut -d',' -f2)
    last_de=$(tail -1 "$csv" | cut -d',' -f3)
    echo "$outfile -> $csv ($nsteps steps, last E=$last_e, ΔE=$last_de)"
done

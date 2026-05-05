#!/bin/bash
# ============================================================
# Collect all output/result files into a subfolder for archiving
#
# Usage:
#   ./collect_results.sh                # auto-detect from *.mol2
#   ./collect_results.sh YP             # specify compound name
#   ./collect_results.sh YP my_output   # specify output folder name
#
# Creates:  <name>_results/  (or custom folder name)
# ============================================================

# ---------- parse arguments ----------
if [ -n "$1" ]; then
    base="$1"
else
    # auto-detect from the first .mol2 file
    mol2=$(ls *.mol2 2>/dev/null | head -1)
    if [ -z "$mol2" ]; then
        echo "ERROR: No .mol2 file found and no compound name given."
        echo "Usage: $0 [compound_name] [output_folder]"
        exit 1
    fi
    base="${mol2%.mol2}"
    echo "Auto-detected compound: $base (from $mol2)"
fi

outdir="${2:-${base}_results}"

if [ -d "$outdir" ]; then
    echo "WARNING: $outdir/ already exists, files will be overwritten."
fi
mkdir -p "$outdir"

copied=0

copy_if_exists() {
    for f in "$@"; do
        if [ -f "$f" ]; then
            cp -a "$f" "$outdir/"
            echo "  + $f"
            copied=$((copied + 1))
        fi
    done
}

copy_glob() {
    for f in $1; do
        if [ -f "$f" ]; then
            cp -a "$f" "$outdir/"
            echo "  + $f"
            copied=$((copied + 1))
        fi
    done
}

echo ""
echo "=== Collecting results for '$base' -> $outdir/ ==="

# --- Input ---
echo ""
echo "[Input]"
copy_if_exists "${base}.mol2"

# --- Conformer search (quick_conf.sh) ---
echo ""
echo "[Conformer Search]"
copy_if_exists \
    "${base}.xyz" \
    "${base}_crest_cluster.xyz" \
    "${base}_final.xyz" \
    "${base}_final_all.xyz" \
    "${base}_ranking.txt"

# --- CREST intermediates ---
echo ""
echo "[CREST]"
copy_if_exists \
    crest_best.xyz \
    crest_conformers.xyz \
    crest.energies \
    ensemble_energies.log

# --- ORCA opt + SOC (run_soc.sh) ---
echo ""
echo "[ORCA Opt + SOC]"
copy_if_exists \
    "${base}_1st.xyz" \
    "${base}_opt.inp" \
    "${base}_opt.out" \
    "${base}_opt.xyz" \
    "${base}_soc.inp" \
    "${base}_soc.out"
copy_glob "${base}_opt.property.txt"
copy_glob "${base}_soc.property.txt"
copy_glob "${base}_opt.bibtex"
copy_glob "${base}_soc.bibtex"
copy_glob "${base}_opt.densitiesinfo"
copy_glob "${base}_soc.densitiesinfo"
copy_glob "${base}_soc.*.gbw"

# --- NMR / ECD calculation outputs (11cal_nmr_ecd.sh) ---
echo ""
echo "[NMR / ECD Calc]"
copy_glob "${base}_nmr*.out"
copy_glob "${base}_nmr*.log"
copy_glob "${base}_ecd*.out"
copy_glob "${base}_ecd*.log"
copy_glob "${base}_nmr*.chk"
copy_glob "${base}_ecd*.chk"

# --- Analysis outputs (12ana_nmr.sh, 13ana_ecd.sh, 14ana_svm.sh) ---
echo ""
echo "[Analysis]"
copy_glob "${base}*_dp4*.csv"
copy_glob "${base}*_dp4*.txt"
copy_glob "${base}*_nmr*.csv"
copy_glob "${base}*_ecd*.csv"
copy_glob "${base}*_svm*.txt"
copy_glob "${base}*_svm*.csv"
copy_glob "${base}*.png"
copy_glob "${base}*.pdf"
copy_glob "${base}*.pptx"
copy_glob "${base}*.xlsx"
copy_glob "${base}*.docx"

# --- Catch any remaining compound-specific files ---
echo ""
echo "[Other ${base}_* files]"
for f in ${base}_*; do
    if [ -f "$f" ] && [ ! -f "$outdir/$(basename "$f")" ]; then
        cp -a "$f" "$outdir/"
        echo "  + $f"
        copied=$((copied + 1))
    fi
done

# --- Summary ---
echo ""
echo "============================================"
echo "  Collected $copied files -> $outdir/"
echo "============================================"
ls -lh "$outdir/" | tail -n +2 | awk '{print "  " $NF "  (" $5 ")"}'

# --- Clean up source files ---
echo ""
echo "Cleaning up source files..."

removed=0

remove_if_exists() {
    for f in "$@"; do
        if [ -f "$f" ] && [ -f "$outdir/$(basename "$f")" ]; then
            rm -f "$f"
            echo "  - $f"
            removed=$((removed + 1))
        fi
    done
}

# Only remove files that were successfully copied to outdir
for f in "$outdir"/*; do
    src="./$(basename "$f")"
    if [ -f "$src" ] && [ "$src" != "./$0" ]; then
        rm -f "$src"
        echo "  - $(basename "$f")"
        removed=$((removed + 1))
    fi
done

# Also remove CREST intermediates that are not worth keeping
for f in crest_best.xyz crest_conformers.xyz crest_rotamers.xyz \
         crest_dynamics.trj crest_input_copy.xyz crest_0.mdrestart \
         crest.energies confcross.xyz crestopt.log ensemble_energies.log \
         gfnff_adjacency coord wbo struc.xyz .CHRG .UHF .xtboptok \
         xtbtopo.mol cre_members crest.restart; do
    if [ -f "$f" ]; then
        rm -f "$f"
        echo "  - $f (intermediate)"
        removed=$((removed + 1))
    fi
done

echo ""
echo "============================================"
echo "  Removed $removed source/intermediate files"
echo "  Results in: $outdir/"
echo "============================================"
echo ""
echo "Tip: To archive, run:  tar czf ${outdir}.tar.gz ${outdir}/"

#!/bin/bash
# ============================================================
# Quick conformer search to find the most populated isomer
# ------------------------------------------------------------
# Pipeline:  MOL2 -> XYZ -> CREST (GFN2, quick) -> isostat ->
#            Gaussian light opt (top N) -> isostat -> ranking
#
# Usage:
#   ./quick_conf.sh mol.mol2                # default charge=1, mult=1
#   ./quick_conf.sh mol.mol2 1 1            # explicit charge, mult
#   ./quick_conf.sh mol.mol2 0 1            # neutral singlet
#   ./quick_conf.sh mol.mol2 -1 1           # anion singlet
#
# Requires: Multiwfn, crest, isostat, molclus, Gaussian (g16)
# ============================================================

start_time=$(date +%s)

# ---------- parse arguments ----------
input_file=$1
if [ -z "$input_file" ]; then
    echo "Usage: $0 <file.mol2> [charge] [multiplicity]"
    exit 1
fi
if [ ! -f "$input_file" ]; then
    echo "ERROR: $input_file not found"
    exit 1
fi

base_name="${input_file%.*}"
chg=${2:-1}      # default +1 (cation)
mult=${3:-1}     # default singlet
uhf=$((mult - 1))

echo "============================================"
echo "  Input       : $input_file"
echo "  Charge      : $chg"
echo "  Multiplicity: $mult  (uhf=$uhf)"
echo "============================================"

NCORE=16
NTHREAD=16

# ---------- 1. MOL2 -> XYZ via Multiwfn ----------
echo ""
echo ">>> Step 1: Converting $input_file to xyz via Multiwfn..."
Multiwfn "$input_file" > /dev/null << EOF
100
2
2
${base_name}.xyz
0
q
EOF

if [ ! -f "${base_name}.xyz" ]; then
    echo "ERROR: Multiwfn failed to create ${base_name}.xyz"
    exit 1
fi

# ---------- 2. CREST conformer search ----------
echo ""
echo ">>> Step 2: Running CREST conformer search (GFN2-xTB, --quick)..."
# Speed knobs (from most thorough to fastest):
#   (none)    : default MTD+GC search
#   --quick   : ~1/2 time, still robust       <-- using this
#   --mquick  : medium quick
#   --squick  : super quick (~1/5 time)
rm -f crest_best.xyz crest_conformers.xyz crest_ensemble.xyz crest.restart
rm -f cre_members wbo coord xtbtopo.mol .xtboptok .CHRG .UHF struc.xyz

crest "${base_name}.xyz" \
      --gfn2 \
      --chrg $chg --uhf $uhf \
      --quick \
      -T $NTHREAD
wait

# CREST writes the ensemble to crest_conformers.xyz (or crest_ensemble.xyz on newer versions)
if [ -f "crest_conformers.xyz" ]; then
    ensemble_file="crest_conformers.xyz"
elif [ -f "crest_ensemble.xyz" ]; then
    ensemble_file="crest_ensemble.xyz"
else
    echo "ERROR: CREST did not produce a conformer ensemble"
    exit 1
fi
echo "    CREST ensemble: $ensemble_file"

# ---------- 3. isostat clustering on CREST ensemble ----------
echo ""
echo ">>> Step 3: Clustering CREST ensemble with isostat..."
./isostat "$ensemble_file" -Nout 20 -Eout 5.0 -Edis 0.5 -Gdis 0.2 -T 298.15 -nt $NTHREAD
wait

if [ ! -f "cluster.xyz" ]; then
    echo "ERROR: isostat did not produce cluster.xyz"
    exit 1
fi
mv -f cluster.xyz "${base_name}_crest_cluster.xyz"
echo "    Top clusters saved to ${base_name}_crest_cluster.xyz"

# ---------- 4. Light DFT optimization via Molclus + Gaussian ----------
echo ""
echo ">>> Step 4: Light Gaussian optimization of top conformers..."

# Dynamically build template with the correct charge/mult
# (avoids editing the original 03_tem1.gjf which is hardcoded to 0 1)
cat > template.gjf << EOF
%mem=60GB
%nprocshared=${NCORE}
#p B3LYP/6-31G* em=GD3BJ opt=(loose,maxcyc=30) int=fine

Quick opt for ${base_name}

$chg $mult
[GEOMETRY]

EOF

# 2nd / 3rd templates for molclus continuation (only used if opt doesn't converge)
cat > template2.gjf << EOF
%mem=60GB
%nprocshared=${NCORE}
#p B3LYP/6-31G* em=GD3BJ opt=(loose,maxcyc=30,cartesian) int=fine geom=allcheck guess=read


EOF

cat > template3.gjf << EOF
%mem=60GB
%nprocshared=${NCORE}
#p B3LYP/6-31G* em=GD3BJ opt=(loose,maxcyc=50) int=fine geom=allcheck guess=read


EOF

# Run molclus (uses 03_set.ini, which has ngeom=3 -> only top 3 clusters optimized)
./molclus 03_set.ini "${base_name}_crest_cluster.xyz"
wait

# clean up our temporary templates
rm -f template.gjf template2.gjf template3.gjf

if [ ! -f "isomers.xyz" ]; then
    echo "ERROR: molclus did not produce isomers.xyz"
    exit 1
fi

# ---------- 5. Final ranking with isostat ----------
echo ""
echo ">>> Step 5: Final ranking after DFT opt..."
./isostat isomers.xyz -Edis 0.5 -Gdis 0.2 -T 298.15 -nt $NTHREAD \
    | tee "${base_name}_ranking.txt"
wait

if [ -f "cluster.xyz" ]; then
    mv -f cluster.xyz "${base_name}_final.xyz"
fi
mv -f isomers.xyz "${base_name}_final_all.xyz"

# ---------- 6. Cleanup ----------
echo ""
echo ">>> Cleaning up intermediate files..."
rm -f gau00*.out gau00*.chk gau00*.gjf gau00*.fchk
rm -f wbo coord xtbtopo.mol .xtboptok .CHRG .UHF struc.xyz
rm -f crest.restart cre_members
rm -f gau.chk gau.out gau.gjf gau.fchk

# ---------- summary ----------
end_time=$(date +%s)
runtime=$((end_time - start_time))
mm=$((runtime / 60))
ss=$((runtime % 60))

echo ""
echo "============================================"
echo "  DONE in ${mm}m ${ss}s"
echo "  - Most populated conformer(s): ${base_name}_final.xyz"
echo "  - All DFT-optimized conformers: ${base_name}_final_all.xyz"
echo "  - Boltzmann ranking text:       ${base_name}_ranking.txt"
echo "  - Pre-DFT CREST clusters:       ${base_name}_crest_cluster.xyz"
echo "============================================"

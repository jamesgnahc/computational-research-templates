#!/bin/bash
# ============================================================
# Extract 1st structure from *_final.xyz, then run ORCA:
#   Step 1: Extract geometry
#   Step 2: Geometry optimization (B3LYP/def2-SVP, RIJCOSX, fast)
#   Step 3: TDDFT + SOC matrix element calculation
#
# Usage:
#   ./run_soc.sh YP_final.xyz              # default charge=1, mult=1
#   ./run_soc.sh YP_final.xyz 1 1          # explicit charge, mult
#   ./run_soc.sh YP_final.xyz 0 1 10       # neutral, singlet, 10 roots
#
# Requires: ORCA 6.x (at /home/james/orca611)
# ============================================================

start_time=$(date +%s)

# ---------- ORCA environment ----------
export PATH=$PATH:/home/james/orca611
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/home/james/orca611
ORCA=/home/james/orca611/orca

NPROCS=16
MAXCORE=3000  # MB per core

# ---------- parse arguments ----------
input_xyz=$1
if [ -z "$input_xyz" ]; then
    echo "Usage: $0 <final.xyz> [charge] [multiplicity] [nroots]"
    exit 1
fi
if [ ! -f "$input_xyz" ]; then
    echo "ERROR: $input_xyz not found"
    exit 1
fi

base_name="${input_xyz%_final.xyz}"
if [ "$base_name" = "$input_xyz" ]; then
    base_name="${input_xyz%.*}"
fi

chg=${2:-1}
mult=${3:-1}
nroots=${4:-10}

echo "============================================"
echo "  Input       : $input_xyz"
echo "  Base name   : $base_name"
echo "  Charge      : $chg"
echo "  Multiplicity: $mult"
echo "  TDDFT roots : $nroots"
echo "  ORCA procs  : $NPROCS"
echo "============================================"

# =============================================
# Step 1: Extract first structure
# =============================================
echo ""
echo ">>> [Step 1/3] Extracting 1st structure from $input_xyz ..."

natoms=$(head -1 "$input_xyz" | tr -d '[:space:]')
# xyz format: line 1 = natoms, line 2 = comment, lines 3..(natoms+2) = coords
head -n $((natoms + 2)) "$input_xyz" > "${base_name}_1st.xyz"

# Extract just the coordinate block (no header) for ORCA input
tail -n +3 "${base_name}_1st.xyz" | head -n $natoms > "${base_name}_coords.tmp"

echo "    Extracted $natoms atoms -> ${base_name}_1st.xyz"

step1_time=$(date +%s)

# =============================================
# Step 2: Geometry optimization
# =============================================
echo ""
echo ">>> [Step 2/3] ORCA geometry optimization (B3LYP/def2-SVP RIJCOSX D3BJ opt) ..."

cat > "${base_name}_opt.inp" << EOF
! B3LYP def2-SVP def2/J RIJCOSX D3BJ opt TightSCF noautostart
%maxcore $MAXCORE
%pal nprocs $NPROCS end
%geom
  MaxIter 50
end
%scf
  MaxIter 300
end
* xyz $chg $mult
$(cat "${base_name}_coords.tmp")
*
EOF

echo "    Running ORCA opt ... (this may take a while)"
$ORCA "${base_name}_opt.inp" > "${base_name}_opt.out" 2>&1

if grep -q "HURRAY" "${base_name}_opt.out"; then
    echo "    Optimization converged!"
elif grep -q "THE OPTIMIZATION HAS CONVERGED" "${base_name}_opt.out"; then
    echo "    Optimization converged!"
else
    echo "    WARNING: Optimization may not have fully converged."
    echo "    Check ${base_name}_opt.out for details."
    echo "    Proceeding with last geometry anyway..."
fi

# Extract optimized geometry (ORCA writes *_opt.xyz)
if [ -f "${base_name}_opt.xyz" ]; then
    opt_xyz="${base_name}_opt.xyz"
    echo "    Optimized geometry: $opt_xyz"
else
    echo "    WARNING: ${base_name}_opt.xyz not found, using input geometry"
    opt_xyz="${base_name}_1st.xyz"
fi

step2_time=$(date +%s)
echo "    Opt took $((step2_time - step1_time))s"

# =============================================
# Step 3: TDDFT + SOC
# =============================================
echo ""
echo ">>> [Step 3/3] TDDFT + SOC calculation ($nroots roots) ..."

cat > "${base_name}_soc.inp" << EOF
! B3LYP def2-SVP def2/J RIJCOSX TightSCF noautostart
%maxcore $MAXCORE
%pal nprocs $NPROCS end
%scf
  MaxIter 300
end
%tddft
  NRoots $nroots
  DoSOC true
  PrintLevel 3
end
* xyzfile $chg $mult $opt_xyz
EOF

echo "    Running ORCA TDDFT+SOC ..."
$ORCA "${base_name}_soc.inp" > "${base_name}_soc.out" 2>&1

if grep -q "ORCA TERMINATED NORMALLY" "${base_name}_soc.out"; then
    echo "    TDDFT+SOC completed successfully!"
else
    echo "    ERROR: TDDFT+SOC may have failed. Check ${base_name}_soc.out"
fi

step3_time=$(date +%s)
echo "    SOC took $((step3_time - step2_time))s"

# =============================================
# Extract key results
# =============================================
echo ""
echo ">>> Extracting SOC results ..."

# Print SOC matrix elements summary
if grep -q "SOC MATRIX" "${base_name}_soc.out" || grep -q "SPIN-ORBIT COUPLING" "${base_name}_soc.out"; then
    echo ""
    echo "===== SOC Matrix Elements (cm-1) ====="
    grep -A 200 "SPIN-ORBIT COUPLING" "${base_name}_soc.out" | head -80
    echo "..."
    echo "(Full output in ${base_name}_soc.out)"
fi

# Print excited state energies
if grep -q "ABSORPTION SPECTRUM" "${base_name}_soc.out"; then
    echo ""
    echo "===== Absorption Spectrum (singlets) ====="
    grep -A $((nroots + 5)) "ABSORPTION SPECTRUM VIA TRANSITION ELECTRIC DIPOLE MOMENTS" "${base_name}_soc.out" | head -$((nroots + 8))
fi

# =============================================
# Cleanup intermediate files
# =============================================
echo ""
echo ">>> Cleaning up intermediate files ..."
rm -f "${base_name}_coords.tmp"
rm -f "${base_name}_opt.gbw" "${base_name}_soc.gbw"
rm -f "${base_name}_opt.densities" "${base_name}_soc.densities"
rm -f "${base_name}_opt_property.txt" "${base_name}_soc_property.txt"
rm -f "${base_name}_opt.engrad" "${base_name}_soc.engrad"
rm -f "${base_name}_opt.cis" "${base_name}_soc.cis"
rm -f "${base_name}"_opt_trj.xyz
rm -f *.tmp

echo "    Kept:"
echo "      ${base_name}_1st.xyz          <- extracted 1st structure"
echo "      ${base_name}_opt.xyz          <- optimized geometry"
echo "      ${base_name}_opt.inp/.out     <- opt input/output"
echo "      ${base_name}_soc.inp/.out     <- SOC input/output"

# =============================================
# Summary
# =============================================
end_time=$(date +%s)
total=$((end_time - start_time))
mm=$((total / 60))
ss=$((total % 60))

echo ""
echo "============================================"
echo "  DONE in ${mm}m ${ss}s"
echo "  Opt:  $((step2_time - step1_time))s"
echo "  SOC:  $((step3_time - step2_time))s"
echo ""
echo "  Key output files:"
echo "    ${base_name}_soc.out   <- SOC matrix elements in here"
echo "    ${base_name}_opt.xyz   <- optimized geometry"
echo "============================================"

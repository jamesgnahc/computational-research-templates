#!/bin/bash
# ============================================================
# Host-guest complex: staged optimization + SOC calculation
#
# Pipeline:
#   Step 1a: r²SCAN-3c LooseOpt (coarse, easy convergence)
#   Step 1b: r²SCAN-3c Opt TightSCF (refine from 1a result)
#   Step 2:  Extract guest molecules (remove CB[n] host)
#   Step 3:  TDDFT + SOC on guest only
#
# Usage:
#   ./run_opt_complex.sh input.xyz                    # default: charge=2, mult=1
#   ./run_opt_complex.sh input.xyz 2 1                # explicit charge, mult
#   ./run_opt_complex.sh input.xyz 2 1 10 2 1         # + nroots, guest_chg, guest_mult
#
# Requires: ORCA 6.x
# ============================================================

start_time=$(date +%s)

# ---------- ORCA environment ----------
export PATH=$PATH:/home/james/orca611
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/home/james/orca611
ORCA=/home/james/orca611/orca

NPROCS=16
MAXCORE=4000  # MB per core

# ---------- parse arguments ----------
input_xyz=$1
if [ -z "$input_xyz" ]; then
    echo "Usage: $0 <input.xyz> [charge] [multiplicity] [nroots] [guest_charge] [guest_mult]"
    exit 1
fi
if [ ! -f "$input_xyz" ]; then
    echo "ERROR: $input_xyz not found"
    exit 1
fi

base_name="${input_xyz%.*}"

chg=${2:-2}           # total complex charge (2×YP(+1) + CB(0) = +2)
mult=${3:-1}          # complex multiplicity
nroots=${4:-10}       # TDDFT roots for SOC
guest_chg=${5:-2}     # guest charge after extraction (both YPs together)
guest_mult=${6:-1}    # guest multiplicity

echo "============================================"
echo "  Host-Guest Complex: Staged Opt + SOC"
echo "============================================"
echo "  Input         : $input_xyz"
echo "  Base name     : $base_name"
echo "  Complex charge: $chg  mult: $mult"
echo "  Guest charge  : $guest_chg  mult: $guest_mult"
echo "  TDDFT roots   : $nroots"
echo "  ORCA procs    : $NPROCS"
echo "  MaxCore       : ${MAXCORE} MB"
echo "============================================"

# Helper: clean ORCA temp files for a given job prefix
cleanup_orca_tmp() {
    local prefix=$1
    rm -f "${prefix}".*.tmp "${prefix}".*.tmp.*
    rm -f "${prefix}".gbw "${prefix}".densities "${prefix}".densitiesinfo
    rm -f "${prefix}".property.txt "${prefix}".engrad "${prefix}".cis
    rm -f "${prefix}".carthess "${prefix}".inthess.tmp
    rm -f "${prefix}".hostnames "${prefix}".ginp.tmp
    rm -f "${prefix}".bas[0-9] "${prefix}".bas[0-9][0-9]
    rm -f "${prefix}".opt "${prefix}".refgeohess.tmp
    rm -f "${prefix}".citations.tmp
}

# Extract coordinates from xyz (skip first 2 lines)
natoms=$(head -1 "$input_xyz" | tr -d '[:space:]')
tail -n +3 "$input_xyz" | head -n $natoms > "${base_name}_coords.tmp"

# =============================================
# Step 1a: Coarse optimization (LooseOpt + NormalSCF + SlowConv)
# =============================================
echo ""
echo ">>> [Step 1a/4] r²SCAN-3c LooseOpt (coarse, relaxed convergence) ..."

cat > "${base_name}_loose.inp" << EOF
! r2SCAN-3c LooseOpt NormalSCF SlowConv noautostart
%maxcore $MAXCORE
%pal nprocs $NPROCS end
%geom
  MaxIter 200
end
%scf
  MaxIter 500
end
* xyz $chg $mult
$(cat "${base_name}_coords.tmp")
*
EOF

echo "    Running ORCA LooseOpt ..."
echo "    Log: ${base_name}_loose.out"
$ORCA "${base_name}_loose.inp" > "${base_name}_loose.out" 2>&1

if grep -q "HURRAY" "${base_name}_loose.out" || \
   grep -q "THE OPTIMIZATION HAS CONVERGED" "${base_name}_loose.out"; then
    echo "    LooseOpt converged!"
else
    echo "    WARNING: LooseOpt may not have fully converged."
    echo "    Proceeding with last geometry anyway..."
fi

# Get the coarse-optimized geometry
if [ -f "${base_name}_loose.xyz" ]; then
    loose_xyz="${base_name}_loose.xyz"
    echo "    Coarse geometry: $loose_xyz"
else
    echo "    WARNING: ${base_name}_loose.xyz not found, using input"
    loose_xyz="$input_xyz"
fi

step1a_time=$(date +%s)
echo "    LooseOpt took $(( (step1a_time - start_time) / 60 ))m $(( (step1a_time - start_time) % 60 ))s"

# Clean up Step 1a temp files (keep .out, .xyz, _trj.xyz)
echo "    Cleaning Step 1a temp files ..."
cleanup_orca_tmp "${base_name}_loose"
rm -f "${base_name}_loose_trj.xyz"
rm -f "${base_name}_coords.tmp"

# =============================================
# Step 1b: Tight optimization (from coarse result)
# =============================================
echo ""
echo ">>> [Step 1b/4] r²SCAN-3c Opt TightSCF (refine from LooseOpt) ..."

# Extract coordinates from loose-optimized xyz
tail -n +3 "$loose_xyz" | head -n $natoms > "${base_name}_tight_coords.tmp"

cat > "${base_name}_tight.inp" << EOF
! r2SCAN-3c Opt TightSCF noautostart
%maxcore $MAXCORE
%pal nprocs $NPROCS end
%geom
  MaxIter 200
end
%scf
  MaxIter 500
end
* xyz $chg $mult
$(cat "${base_name}_tight_coords.tmp")
*
EOF

echo "    Running ORCA TightOpt ..."
echo "    Log: ${base_name}_tight.out"
$ORCA "${base_name}_tight.inp" > "${base_name}_tight.out" 2>&1

if grep -q "HURRAY" "${base_name}_tight.out" || \
   grep -q "THE OPTIMIZATION HAS CONVERGED" "${base_name}_tight.out"; then
    echo "    TightOpt converged!"
else
    echo "    WARNING: TightOpt may not have fully converged."
    echo "    Check ${base_name}_tight.out"
    echo "    Proceeding with last geometry..."
fi

# Get the tight-optimized geometry
if [ -f "${base_name}_tight.xyz" ]; then
    opt_xyz="${base_name}_tight.xyz"
else
    echo "    WARNING: ${base_name}_tight.xyz not found, using loose result"
    opt_xyz="$loose_xyz"
fi

step1b_time=$(date +%s)
echo "    TightOpt took $(( (step1b_time - step1a_time) / 60 ))m $(( (step1b_time - step1a_time) % 60 ))s"

# Clean up Step 1b temp files (keep .out, .xyz)
echo "    Cleaning Step 1b temp files ..."
cleanup_orca_tmp "${base_name}_tight"
rm -f "${base_name}_tight_trj.xyz"
rm -f "${base_name}_tight_coords.tmp"

# =============================================
# Step 2: Extract guest molecules (remove CB host)
# =============================================
echo ""
echo ">>> [Step 2/4] Extracting guest molecules from optimized complex ..."

# Convention: guest atoms come first, CB[n] host atoms last in xyz
# CB[8] = 144 atoms, so guest = first (n - 144) atoms
cb_natoms=144
guest_natoms_calc=$((natoms - cb_natoms))

echo "    Total atoms: $natoms, CB host: $cb_natoms, Guest: $guest_natoms_calc"

{
    echo "$guest_natoms_calc"
    echo "Guest extracted from $opt_xyz"
    tail -n +3 "$opt_xyz" | head -n $guest_natoms_calc
} > "${base_name}_guest.xyz"

guest_xyz="${base_name}_guest.xyz"
if [ ! -f "$guest_xyz" ]; then
    echo "    ERROR: Guest extraction failed!"
    exit 1
fi

guest_natoms=$(head -1 "$guest_xyz" | tr -d '[:space:]')
echo "    Guest: $guest_natoms atoms"

step2_time=$(date +%s)

# =============================================
# Step 3: TDDFT + SOC on guest
# =============================================
echo ""
echo ">>> [Step 3/4] TDDFT + SOC on guest ($guest_natoms atoms, $nroots roots) ..."

tail -n +3 "$guest_xyz" | head -n $guest_natoms > "${base_name}_guest_coords.tmp"

cat > "${base_name}_soc.inp" << EOF
! B3LYP def2-SVP def2/J RIJCOSX D3BJ TightSCF noautostart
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
* xyz $guest_chg $guest_mult
$(cat "${base_name}_guest_coords.tmp")
*
EOF

echo "    Running ORCA TDDFT+SOC on guest ..."
echo "    Log: ${base_name}_soc.out"
$ORCA "${base_name}_soc.inp" > "${base_name}_soc.out" 2>&1

if grep -q "ORCA TERMINATED NORMALLY" "${base_name}_soc.out"; then
    echo "    TDDFT+SOC completed successfully!"
else
    echo "    ERROR: TDDFT+SOC may have failed. Check ${base_name}_soc.out"
fi

step3_time=$(date +%s)
echo "    SOC took $(( (step3_time - step2_time) / 60 ))m $(( (step3_time - step2_time) % 60 ))s"

# =============================================
# Step 4: Extract results + final cleanup
# =============================================
echo ""
echo ">>> [Step 4/4] Extracting results & cleanup ..."

if grep -q "SPIN-ORBIT COUPLING" "${base_name}_soc.out"; then
    echo ""
    echo "===== SOC Matrix Elements (cm-1) ====="
    grep -A 200 "SPIN-ORBIT COUPLING" "${base_name}_soc.out" | head -80
    echo "..."
fi

if grep -q "ABSORPTION SPECTRUM" "${base_name}_soc.out"; then
    echo ""
    echo "===== Absorption Spectrum ====="
    grep -A $((nroots + 5)) "ABSORPTION SPECTRUM VIA TRANSITION ELECTRIC DIPOLE MOMENTS" "${base_name}_soc.out" | head -$((nroots + 8))
fi

# Final cleanup of SOC temp files (keep .gbw)
rm -f "${base_name}_soc".*.tmp "${base_name}_soc".*.tmp.*
rm -f "${base_name}_soc.TDDFTGuess.gbw"
rm -f "${base_name}_soc".bas[0-9]* "${base_name}_soc.bibtex"
rm -f "${base_name}_soc.citations.tmp" "${base_name}_soc.property.txt"
rm -f "${base_name}_guest_coords.tmp"

# =============================================
# Collect results into results/ directory
# =============================================
echo ""
echo ">>> Collecting results ..."
mkdir -p results

# Move key output files into results/
mv -f "$input_xyz"                    results/ 2>/dev/null
mv -f "${base_name}_loose.inp"        results/ 2>/dev/null
mv -f "${base_name}_loose.out"        results/ 2>/dev/null
mv -f "${base_name}_loose.xyz"        results/ 2>/dev/null
mv -f "${base_name}_tight.inp"        results/ 2>/dev/null
mv -f "${base_name}_tight.out"        results/ 2>/dev/null
mv -f "${base_name}_tight.xyz"        results/ 2>/dev/null
mv -f "${base_name}_guest.xyz"        results/ 2>/dev/null
mv -f "${base_name}_soc.inp"          results/ 2>/dev/null
mv -f "${base_name}_soc.out"          results/ 2>/dev/null
mv -f "${base_name}_soc.gbw"          results/ 2>/dev/null

echo "    All results moved to results/"
ls -lh results/

# =============================================
# Summary
# =============================================
end_time=$(date +%s)
total=$((end_time - start_time))
hh=$((total / 3600))
mm=$(( (total % 3600) / 60 ))
ss=$((total % 60))

echo ""
echo "============================================"
echo "  DONE in ${hh}h ${mm}m ${ss}s"
echo "  LooseOpt  : $(( (step1a_time - start_time) / 60 ))m"
echo "  TightOpt  : $(( (step1b_time - step1a_time) / 60 ))m"
echo "  TDDFT+SOC : $(( (step3_time - step2_time) / 60 ))m"
echo ""
echo "  Results in results/:"
echo "    ${base_name}_tight.xyz   <- optimized complex geometry"
echo "    ${base_name}_guest.xyz   <- extracted guest geometry"
echo "    ${base_name}_soc.out     <- SOC matrix elements"
echo "    ${base_name}_soc.gbw     <- SOC wavefunction"
echo "============================================"

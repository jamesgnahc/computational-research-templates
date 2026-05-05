#!/bin/bash
# ============================================================
# GROMACS-based conformer search for large systems
# (host-guest complexes, multi-molecular assemblies, etc.)
# ------------------------------------------------------------
# Pipeline:
#   MOL2 -> sobtop (GAFF topology) -> GROMACS energy min ->
#   3x simulated annealing MD -> extract snapshots ->
#   isostat clustering -> (optional) xtb re-optimization
#
# Usage:
#   ./quick_conf_gromacs.sh complex.mol2                  # default charge=0, mult=1
#   ./quick_conf_gromacs.sh complex.mol2 2 1              # charge=+2, singlet
#   ./quick_conf_gromacs.sh complex.mol2 2 1 50           # keep top 50 clusters
#
# Requires: sobtop, Multiwfn, GROMACS, isostat
# Optional: xtb (for semi-empirical re-opt of top clusters)
# ============================================================

start_time=$(date +%s)

# ============ User-tunable parameters ============
NTHREAD=16
export OMP_NUM_THREADS=$NTHREAD
GMX=/home/james/gromacs2026/bin/gmx      # GROMACS path
SOBTOP=./sobtop                           # sobtop path (Linux binary)
MULTIWFN=Multiwfn                         # Multiwfn command

# MD settings
MD_STEPS=200000     # steps per round (0.001 ps/step = 200 ps)
SNAP_INTERVAL=200   # save snapshot every N steps
BOX_PADDING=1.5     # nm, vacuum box padding around solute

# isostat clustering
NCLUSTER=30         # max clusters to keep
EWINDOW=10.0        # energy window (kcal/mol)

# xtb re-opt (set to 0 to skip)
XTB_REOPT=1
XTB_NKEEP=20        # how many top clusters to re-optimize with xtb
# ==================================================

# ---------- parse arguments ----------
input_file=$1
if [ -z "$input_file" ]; then
    echo "Usage: $0 <complex.mol2> [charge] [multiplicity] [n_clusters]"
    exit 1
fi
if [ ! -f "$input_file" ]; then
    echo "ERROR: $input_file not found"
    exit 1
fi

base="${input_file%.*}"
chg=${2:-0}
mult=${3:-1}
NCLUSTER=${4:-$NCLUSTER}
uhf=$((mult - 1))

echo "============================================"
echo "  GROMACS Conformer Search"
echo "  Input       : $input_file"
echo "  Charge      : $chg"
echo "  Multiplicity: $mult"
echo "  Threads     : $NTHREAD"
echo "  MD steps/run: $MD_STEPS (x3 rounds)"
echo "  Clusters    : max $NCLUSTER"
echo "============================================"

# ---------- 1. MOL2 -> XYZ (for later use) ----------
echo ""
echo ">>> Step 1: Converting $input_file to xyz..."
$MULTIWFN "$input_file" > /dev/null << EOF
100
2
2
${base}.xyz
0
q
EOF

if [ ! -f "${base}.xyz" ]; then
    echo "ERROR: Multiwfn failed to create ${base}.xyz"
    exit 1
fi
natoms=$(head -1 "${base}.xyz" | tr -d '[:space:]')
echo "    $natoms atoms, charge=$chg"

# ---------- 2. Generate GAFF topology with sobtop ----------
echo ""
echo ">>> Step 2: Generating GAFF topology with sobtop..."

# sobtop interaction flow:
#   Main menu     -> 1 (Generate GROMACS .top)
#   Atom types    -> 2 (GAFF + UFF, auto-proceed to next step)
#   Bonded params -> 4 (prebuilt + guess missing)
#   .top path     -> ENTER (default: <base>.top)
#   .itp path     -> ENTER (default: <base>.itp)
#   Back to main  -> 2 (Generate GROMACS .gro)
#   .gro path     -> ENTER (default: <base>.gro)
#   Back to main  -> 0 (Exit)
#
# If .top/.gro already exist, skip this step
topfile="${base}.top"
grofile="${base}.gro"

if [ -f "$topfile" ] && [ -f "$grofile" ]; then
    echo "    Found existing $topfile and $grofile, skipping sobtop."
else
    $SOBTOP "$input_file" -chg $chg << EOF
1
2
4


2

0
EOF
    wait

    # sobtop may name files differently, try common patterns
    for f in "${base}.top" "YP2CB.top" "output.top" "gromacs.top"; do
        [ -f "$f" ] && topfile="$f" && break
    done
    for f in "${base}.gro" "YP2CB.gro" "output.gro" "gromacs.gro"; do
        [ -f "$f" ] && grofile="$f" && break
    done

    if [ ! -f "$topfile" ] || [ ! -f "$grofile" ]; then
        echo ""
        echo "ERROR: sobtop did not produce .top/.gro files."
        echo "Please run sobtop manually and generate the files:"
        echo ""
        echo "  ./sobtop $input_file"
        echo "  Main menu:      1 (Generate GROMACS .top)"
        echo "  Atom types:     2 (GAFF + UFF)"
        echo "  Bonded params:  4 (prebuilt + guess)"
        echo "  Main menu:      2 (Generate .gro)"
        echo "  Main menu:      0 (Exit)"
        echo ""
        echo "Then re-run: $0 $@"
        exit 1
    fi
fi

echo "    Topology: $topfile"
echo "    Coordinates: $grofile"

step2_time=$(date +%s)

# ---------- 3. Set up simulation box ----------
echo ""
echo ">>> Step 3: Setting up vacuum simulation box..."

# Molclus-style: compact box with periodic-molecules, short cutoffs for speed
$GMX editconf -f "$grofile" -o "${base}_box.gro" \
    -c -d $BOX_PADDING -bt cubic 2>&1 | tail -3

# ---------- 4. Energy minimization ----------
echo ""
echo ">>> Step 4: Energy minimization..."

# Match settings to md01-md03.mdp (periodic-molecules, PME, 0.5nm cutoffs)
cat > em.mdp << 'EMEOF'
integrator = steep
nsteps     = 10000
emtol      = 500.0
emstep     = 0.005
cutoff-scheme = verlet
periodic-molecules = yes
pbc        = xyz
rlist      = 0.5
coulombtype = PME
rcoulomb    = 0.5
vdwtype     = cut-off
rvdw        = 0.5
DispCorr    = no
EMEOF

$GMX grompp -f em.mdp -c "${base}_box.gro" -p "$topfile" -o em.tpr -maxwarn 10 2>&1 | tail -5
$GMX mdrun -deffnm em -ntmpi 1 -ntomp $NTHREAD 2>&1 | tail -8

if [ ! -f "em.gro" ]; then
    echo "    WARNING: Steepest descent EM failed, trying L-BFGS..."
    cat > em2.mdp << 'EM2EOF'
integrator = l-bfgs
nsteps     = 5000
emtol      = 500.0
emstep     = 0.001
cutoff-scheme = verlet
periodic-molecules = yes
pbc        = xyz
rlist      = 0.5
coulombtype = PME
rcoulomb    = 0.5
vdwtype     = cut-off
rvdw        = 0.5
DispCorr    = no
EM2EOF
    $GMX grompp -f em2.mdp -c "${base}_box.gro" -p "$topfile" -o em.tpr -maxwarn 10 2>&1 | tail -3
    $GMX mdrun -deffnm em -ntmpi 1 -ntomp 1 2>&1 | tail -8
fi

if [ ! -f "em.gro" ]; then
    echo "    WARNING: EM failed, proceeding with unminimized structure..."
    cp "${base}_box.gro" em.gro
fi
echo "    EM done."

step4_time=$(date +%s)

# ---------- 5. Simulated annealing MD (3 rounds) ----------
echo ""
echo ">>> Step 5: Running 3 rounds of simulated annealing MD..."

all_trajs=""

for round in 1 2 3; do
    mdp_file="md0${round}.mdp"
    if [ ! -f "$mdp_file" ]; then
        echo "WARNING: $mdp_file not found, skipping round $round"
        continue
    fi

    echo ""
    echo "  --- Round $round ($mdp_file) ---"

    # Override nsteps and snapshot interval in a temp mdp
    sed -e "s/^nsteps.*/nsteps     = $MD_STEPS/" \
        -e "s/^nstxout-compressed.*/nstxout-compressed = $SNAP_INTERVAL/" \
        "$mdp_file" > "md_r${round}.mdp"

    $GMX grompp -f "md_r${round}.mdp" -c em.gro -p "$topfile" \
        -o "md_r${round}.tpr" -maxwarn 10 2>&1 | tail -2

    $GMX mdrun -deffnm "md_r${round}" -ntmpi 1 -ntomp $NTHREAD 2>&1 | tail -3

    if [ -f "md_r${round}.xtc" ]; then
        echo "    Round $round done: md_r${round}.xtc"
        all_trajs="$all_trajs md_r${round}.xtc"
    else
        echo "    WARNING: Round $round produced no trajectory"
    fi
done

step5_time=$(date +%s)
echo ""
echo "    3 rounds took $((step5_time - step4_time))s"

# ---------- 6. Extract snapshots to XYZ ----------
echo ""
echo ">>> Step 6: Extracting snapshots from trajectories..."

combined_xyz="${base}_md_all.xyz"
rm -f "$combined_xyz"

for xtc in $all_trajs; do
    tag="${xtc%.xtc}"

    # 1) Extract potential energies from .edr (kJ/mol -> Hartree for isostat)
    echo "Potential" | $GMX energy -f "${tag}.edr" -o "${tag}_pe.xvg" 2>/dev/null
    awk '!/^[#@]/ && NF>=2 { printf "%.10f\n", $2/2625.5 }' "${tag}_pe.xvg" > "${tag}_energies.txt"
    n_energies=$(wc -l < "${tag}_energies.txt" | tr -d ' ')

    # 2) Convert xtc -> multi-frame PDB (GROMACS doesn't support .xyz output)
    echo "System" | $GMX trjconv -f "$xtc" -s "${tag}.tpr" -o "${tag}_frames.pdb" \
        -pbc nojump 2>&1 | tail -3

    if [ -f "${tag}_frames.pdb" ]; then
        n_frames=$(grep -c "^MODEL" "${tag}_frames.pdb" 2>/dev/null || echo 0)

        # 3) Subsample energies to match frame count (nstenergy may differ from nstxout-compressed)
        if [ "$n_frames" -gt 0 ] && [ "$n_energies" -gt 0 ]; then
            ratio=$((n_energies / n_frames))
            [ "$ratio" -lt 1 ] && ratio=1
        else
            ratio=1
        fi
        awk -v r="$ratio" '(NR-1) % r == 0' "${tag}_energies.txt" > "${tag}_frame_energies.txt"

        # 4) Convert multi-model PDB to multi-frame XYZ with energy comment lines
        awk -v efile="${tag}_frame_energies.txt" '
        BEGIN {
            i = 0
            while ((getline line < efile) > 0) { energies[i++] = line }
            close(efile)
            fidx = 0
        }
        /^MODEL/ { n=0; frame="" }
        /^ATOM|^HETATM/ {
            elem = substr($0, 77, 2)
            gsub(/[ ]/, "", elem)
            if (elem == "" || elem ~ /^[0-9]/) {
                aname = substr($0, 13, 4)
                gsub(/[ 0-9]/, "", aname)
                elem = substr(aname, 1, 1)
            }
            x = substr($0, 31, 8) + 0
            y = substr($0, 39, 8) + 0
            z = substr($0, 47, 8) + 0
            frame = frame sprintf("%-2s %14.8f %14.8f %14.8f\n", elem, x, y, z)
            n++
        }
        /^ENDMDL/ {
            if (n > 0) {
                printf "%d\n", n
                if (fidx in energies)
                    printf "Energy = %s\n", energies[fidx]
                else
                    printf "Energy = 0.0\n"
                printf "%s", frame
                fidx++
            }
            n=0; frame=""
        }
        ' "${tag}_frames.pdb" >> "$combined_xyz"

        rm -f "${tag}_frames.pdb" "${tag}_pe.xvg" "${tag}_energies.txt" "${tag}_frame_energies.txt"
        echo "    Converted ${tag}: $n_frames frames, $n_energies energies (ratio=$ratio)"
    else
        echo "    WARNING: trjconv failed for ${tag}"
    fi
done

if [ ! -f "$combined_xyz" ]; then
    echo "ERROR: No snapshots extracted"
    exit 1
fi

nframes=$(grep -c "^${natoms}$" "$combined_xyz" 2>/dev/null || echo 0)
echo "    Extracted $nframes frames -> $combined_xyz"

# ---------- 7. Clustering with isostat ----------
echo ""
echo ">>> Step 7: Clustering $nframes snapshots with isostat..."

./isostat "$combined_xyz" \
    -Nout $NCLUSTER -Eout $EWINDOW \
    -Edis 0.5 -Gdis 0.3 \
    -T 298.15 -nt $NTHREAD
wait

if [ ! -f "cluster.xyz" ]; then
    echo "ERROR: isostat did not produce cluster.xyz"
    exit 1
fi
mv -f cluster.xyz "${base}_gmx_cluster.xyz"
nclusters=$(grep -c "^${natoms}$" "${base}_gmx_cluster.xyz" 2>/dev/null || echo "?")
echo "    $nclusters clusters -> ${base}_gmx_cluster.xyz"

step7_time=$(date +%s)

# ---------- 8. (Optional) xtb re-optimization of top clusters ----------
if [ "$XTB_REOPT" -eq 1 ] && command -v xtb &>/dev/null; then
    echo ""
    echo ">>> Step 8: Re-optimizing top $XTB_NKEEP clusters with GFN2-xTB..."

    # Use molclus with xtb for re-optimization
    # Prepare settings for xtb optimization via molclus
    cat > xtb_set.ini << XTBEOF
  iprog= 4
  ngeom= $XTB_NKEEP
  itask= 0
  ibkout= -1
  distmax= 999
  ipause= 0
  iappend= 0
  freeze= 0
--- Below for xtb ---
  xtb_arg= "--gfn 2 --chrg $chg --uhf $uhf --opt loose"
XTBEOF

    ./molclus xtb_set.ini "${base}_gmx_cluster.xyz"
    wait

    if [ -f "isomers.xyz" ]; then
        # Final clustering after xtb re-opt
        ./isostat isomers.xyz -Edis 0.5 -Gdis 0.3 -T 298.15 -nt $NTHREAD \
            | tee "${base}_ranking.txt"
        wait

        if [ -f "cluster.xyz" ]; then
            mv -f cluster.xyz "${base}_final.xyz"
        fi
        mv -f isomers.xyz "${base}_final_all.xyz"
        echo "    xtb re-opt done."
    else
        echo "    WARNING: xtb re-opt via molclus failed, using GAFF clusters as final"
        cp "${base}_gmx_cluster.xyz" "${base}_final.xyz"
    fi

    rm -f xtb_set.ini
else
    if [ "$XTB_REOPT" -eq 1 ]; then
        echo ""
        echo ">>> Step 8: SKIPPED (xtb not found in PATH)"
    else
        echo ""
        echo ">>> Step 8: SKIPPED (XTB_REOPT=0)"
    fi
    cp "${base}_gmx_cluster.xyz" "${base}_final.xyz"
fi

step8_time=$(date +%s)

# ---------- 9. Cleanup ----------
echo ""
echo ">>> Cleaning up intermediate files..."
rm -f em.mdp em.tpr em.gro em.edr em.log em.trr
rm -f md_r*.mdp md_r*.tpr md_r*.gro md_r*.edr md_r*.log md_r*.trr md_r*.cpt md_r*.xtc md_r*_frames.pdb
rm -f "${base}_box.gro"
rm -f "$combined_xyz"
rm -f \#*\#
rm -f mdout.mdp step*.pdb
rm -f xtb*.log charges wbo xtbtopo.mol gfnff_adjacency
rm -f .xtboptok .CHRG .UHF coord struc.xyz

# ---------- Summary ----------
end_time=$(date +%s)
total=$((end_time - start_time))
mm=$((total / 60))
ss=$((total % 60))

echo ""
echo "============================================"
echo "  DONE in ${mm}m ${ss}s"
echo "  Topology gen: $((step2_time - start_time))s"
echo "  Energy min:   $((step4_time - step2_time))s"
echo "  MD (3 rounds):$((step5_time - step4_time))s"
echo "  Clustering:   $((step7_time - step5_time))s"
echo "  xtb re-opt:   $((step8_time - step7_time))s"
echo ""
echo "  Key output files:"
echo "    ${base}_final.xyz         <- top conformers (use this)"
if [ -f "${base}_final_all.xyz" ]; then
echo "    ${base}_final_all.xyz     <- all re-optimized conformers"
fi
if [ -f "${base}_ranking.txt" ]; then
echo "    ${base}_ranking.txt       <- Boltzmann ranking"
fi
echo "    ${base}_gmx_cluster.xyz   <- GAFF-level clusters (before xtb)"
echo "============================================"

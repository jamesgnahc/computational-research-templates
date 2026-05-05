# Command Checklist

Edit names before running. These commands assume GROMACS is available as `gmx`.

## Pack System

```bash
packmol < 04_packmol/packmol_input.inp > 04_packmol/packmol.log
gmx editconf -f 04_packmol/system_packed.pdb -o 02_topology/system/system_packed.gro
```

## Energy Minimization

```bash
gmx grompp -f 03_mdp/em.mdp -c 02_topology/system/system_packed.gro -p 02_topology/system/topol.top -o 05_runs/01_em/em.tpr -maxwarn 1
gmx mdrun -deffnm 05_runs/01_em/em
gmx energy -f 05_runs/01_em/em.edr -o 06_analysis/xvg/em_potential.xvg
```

## NVT

```bash
gmx grompp -f 03_mdp/nvt.mdp -c 05_runs/01_em/em.gro -p 02_topology/system/topol.top -o 05_runs/02_nvt/nvt.tpr -maxwarn 1
gmx mdrun -deffnm 05_runs/02_nvt/nvt
gmx energy -f 05_runs/02_nvt/nvt.edr -o 06_analysis/xvg/temperature.xvg
```

## NPT

```bash
gmx grompp -f 03_mdp/npt.mdp -c 05_runs/02_nvt/nvt.gro -t 05_runs/02_nvt/nvt.cpt -p 02_topology/system/topol.top -o 05_runs/03_npt/npt.tpr -maxwarn 1
gmx mdrun -deffnm 05_runs/03_npt/npt
gmx energy -f 05_runs/03_npt/npt.edr -o 06_analysis/xvg/pressure.xvg
gmx energy -f 05_runs/03_npt/npt.edr -o 06_analysis/xvg/density.xvg
```

## Production MD

```bash
gmx grompp -f 03_mdp/md.mdp -c 05_runs/03_npt/npt.gro -t 05_runs/03_npt/npt.cpt -p 02_topology/system/topol.top -o 05_runs/04_md/md.tpr -maxwarn 1
gmx mdrun -deffnm 05_runs/04_md/md
```

## Common Analysis

```bash
gmx energy -f 05_runs/04_md/md.edr -o 06_analysis/xvg/temperature.xvg
gmx energy -f 05_runs/04_md/md.edr -o 06_analysis/xvg/pressure.xvg
gmx energy -f 05_runs/04_md/md.edr -o 06_analysis/xvg/density.xvg
gmx rdf -f 05_runs/04_md/md.xtc -s 05_runs/04_md/md.tpr -o 06_analysis/xvg/rdf_target.xvg
gmx mindist -f 05_runs/04_md/md.xtc -s 05_runs/04_md/md.tpr -od 06_analysis/xvg/mindist.xvg
```

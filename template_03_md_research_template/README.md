# MD Research Template

This folder is a reusable template for molecular dynamics research projects. It separates reusable inputs, run outputs, analysis, DFT follow-up, and manuscript/report assets so each new project starts cleanly.

## Folder Map

| Folder | Purpose |
| --- | --- |
| `00_project_info` | Project metadata, system composition, decisions, and run notes. |
| `01_structures/raw` | Original molecular structures from drawing, experiment, database, or DFT. |
| `01_structures/prepared` | Cleaned structures ready for topology generation or packing. |
| `02_topology/ligands` | Per-molecule `.itp`, `.top`, `.gro`, force-field fragments. |
| `02_topology/system` | Combined system topology, merged atom types, final coordinate files. |
| `03_mdp` | GROMACS parameter files for EM, NVT, NPT, and production MD. |
| `04_packmol` | Packmol input/output files and packing notes. |
| `05_runs` | Stage-specific GROMACS run files. Keep heavy trajectories here or archive them. |
| `06_analysis/xvg` | Processed `.xvg` data exported from GROMACS tools. |
| `06_analysis/figures` | Publication or SI figures generated from analysis data. |
| `06_analysis/scripts` | Reusable plotting and analysis scripts. |
| `07_dft` | Optional ORCA/xTB/CREST input and result files linked to the MD study. |
| `08_report` | Manuscript notes, figure captions, methods text, and final images. |
| `99_archive` | Old attempts, superseded inputs, and frozen snapshots. |

## Recommended Workflow

1. Fill `00_project_info/project.yaml`.
2. Put original structures in `01_structures/raw`.
3. Save cleaned structures in `01_structures/prepared`.
4. Generate topology files into `02_topology/ligands`, then merge system files into `02_topology/system`.
5. Prepare `04_packmol/packmol_input.inp` and create the packed system.
6. Run GROMACS stages in order: `01_em`, `02_nvt`, `03_npt`, `04_md`.
7. Export `.xvg` analysis data to `06_analysis/xvg`.
8. Generate figures into `06_analysis/figures`.
9. Write reproducible methods and decisions in `08_report/notes`.

## Naming Rules

- Use lowercase stage names: `em`, `nvt`, `npt`, `md`.
- Use descriptive system names: `guest_host_water_100ns`, not `test2`.
- Put dates in archive folders only: `99_archive/2026-05-05_first_attempt`.
- Keep raw inputs unchanged; put edited copies under `prepared`.

## Heavy Files

Large outputs such as `.xtc`, `.trr`, `.tpr`, `.edr`, `.cpt`, `.cube`, `.gbw`, and `.densities` are ignored by the template `.gitignore`. Keep them locally or archive them separately.

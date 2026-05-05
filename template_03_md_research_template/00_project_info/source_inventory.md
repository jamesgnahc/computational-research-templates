# Source Folder Inventory

This template was created from `G:\Downloads\md_assembly` on 2026-05-05.

## Reusable Items Copied

- `mdp/em.mdp` -> `03_mdp/em.mdp`
- `mdp/nvt.mdp` -> `03_mdp/nvt.mdp`
- `mdp/npt.mdp` -> `03_mdp/npt.mdp`
- `mdp/md.mdp` -> `03_mdp/md.mdp`

## Original Folder Meaning

| Original folder | Template destination | Notes |
| --- | --- | --- |
| `structures` | `01_structures/raw` or `01_structures/prepared` | Contains molecule-specific `.xyz` and `.mol2` files. Copy only the structures needed for a new project. |
| `topol` | `02_topology/ligands` or `02_topology/system` | Contains specific HA and YP2CB topology files. Treat as project-specific, not universal defaults. |
| `mdp` | `03_mdp` | General GAFF2/GROMACS stage parameters; copied into the template. |
| `results_20260419_1401` | `05_runs` and `99_archive` | Full prior run snapshot. Keep as reference/archive, not template input. |
| `md_results` | `06_analysis` and `08_report` | Contains analysis data, figures, and a plotting script from the prior project. Use as style/reference. |
| `dft` | `07_dft` | Contains molecule-specific ORCA/xTB/CREST results. Keep outside the clean template unless reused intentionally. |

## Files Usually Worth Copying Into A New Project

- Clean initial structures: `.xyz`, `.mol2`, `.pdb`, `.gro`
- Topology source files: `.itp`, `.top`, merged atom type files
- Stage parameter files: `.mdp`
- Final analysis scripts, after replacing project-specific group names
- Final report figures and captions

## Files Usually Not Worth Copying Into A New Project

- Heavy trajectory/checkpoint/output files: `.xtc`, `.trr`, `.tpr`, `.edr`, `.cpt`
- Restart/orbital-heavy DFT files: `.gbw`, `.cube`, `.densities`
- One-off logs unless needed for reproducibility
- Auto-backup files such as `#index.ndx.1#`

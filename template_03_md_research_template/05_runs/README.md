# Runs

Use one folder per GROMACS stage:

- `01_em`
- `02_nvt`
- `03_npt`
- `04_md`

Store stage outputs in their matching folder. Export analysis-ready `.xvg` files to `06_analysis/xvg` instead of mixing them with raw run files.

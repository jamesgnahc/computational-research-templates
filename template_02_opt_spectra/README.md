# Template 02: 从已筛构象做优化和光谱计算

用途：从 `template_01_crest_conformer_search` 得到的 `*_final.xyz` 出发，继续做几何优化和光谱相关计算。

## 最直接入口：ORCA 优化 + TDDFT/SOC

把 `YOUR_COMPOUND_final.xyz` 放到本目录，然后运行：

```bash
./run_soc.sh YOUR_COMPOUND_final.xyz [charge] [multiplicity] [nroots]
```

默认值是 `charge=1`、`multiplicity=1`、`nroots=10`。

脚本会：

1. 从 `*_final.xyz` 提取第一个构象
2. ORCA 做 B3LYP/def2-SVP 几何优化
3. 用优化后的结构做 TDDFT + SOC
4. 保留 `*_opt.xyz`、`*_opt.inp/out`、`*_soc.inp/out`

关键输出：

- `YOUR_COMPOUND_opt.xyz`: ORCA 优化后的几何
- `YOUR_COMPOUND_soc.out`: TDDFT/SOC 主输出
- `YOUR_COMPOUND_1st.xyz`: 从构象集合中提取的第一个结构

可继续提取摘要：

```bash
./extract_soc.sh YOUR_COMPOUND_soc.out
./extract_energy.sh YOUR_COMPOUND_opt.out
```

## Host-guest complex 入口

如果是类似 CB host-guest 的大体系，可用：

```bash
./run_opt_complex.sh INPUT.xyz [complex_charge] [complex_mult] [nroots] [guest_charge] [guest_mult]
```

这个脚本会做：

1. r2SCAN-3c LooseOpt
2. r2SCAN-3c TightOpt
3. 按脚本内的原子数规则提取 guest
4. 对 guest 做 TDDFT + SOC

使用前必须检查 `run_opt_complex.sh` 里的：

- `cb_natoms=144`: host 原子数，其他 host 需要修改
- guest 是否确实位于 xyz 文件前半部分
- complex 和 guest 的电荷/多重度
- ORCA 路径 `/home/james/orca611/orca`

## 可选：Molclus/Gaussian NMR/ECD 流程

本目录保留了原有的 NMR/ECD 计算和分析模板：

- `11cal_nmr_ecd.sh`: 批量计算 NMR/ECD
- `12ana_nmr.sh`: NMR Boltzmann 加权分析
- `13ana_ecd.sh`: ECD 加权和作图
- `14ana_svm.sh`: NMR 统计/SVM 相关分析

这些脚本依赖更多本地环境，使用前检查：

- conda 环境路径和环境名
- `Gaussian g16`
- `ORCA`
- `Shermo`
- `Multiwfn`
- `VMD`
- `sobtop`
- `09_C*.txt`、`10_ecd*.txt` 是否适合当前分子

## 结果归档

运行结束后可以用：

```bash
./collect_results.sh YOUR_COMPOUND
```

它会把和 `YOUR_COMPOUND` 相关的结果文件收集到 `YOUR_COMPOUND_results/`。

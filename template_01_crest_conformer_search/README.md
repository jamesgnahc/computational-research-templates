# Template 01: CREST 构象搜索

用途：从一个新的分子结构出发，搜索构象并筛出最可能的 conformer。

## 推荐入口

把新分子的 `*.mol2` 放到本目录，然后运行：

```bash
./quick_conf.sh YOUR_COMPOUND.mol2 [charge] [multiplicity]
```

默认值是 `charge=1`、`multiplicity=1`。中性单重态可用：

```bash
./quick_conf.sh YOUR_COMPOUND.mol2 0 1
```

## 主要流程

`quick_conf.sh` 会依次执行：

1. `Multiwfn`: `mol2` 转 `xyz`
2. `crest`: GFN2-xTB 构象搜索
3. `isostat`: 聚类并保留低能构象
4. `molclus + Gaussian`: 对前几个构象做轻量 DFT 优化
5. `isostat`: 重新排序，输出最可能的构象

## 关键输出

- `YOUR_COMPOUND_final.xyz`: 最可能的 conformer，通常作为下一步优化/光谱计算输入
- `YOUR_COMPOUND_final_all.xyz`: 经过 DFT 优化的所有候选构象
- `YOUR_COMPOUND_ranking.txt`: Boltzmann 排名
- `YOUR_COMPOUND_crest_cluster.xyz`: CREST 后、DFT 前的聚类结果

## 需要按分子检查的参数

- `quick_conf.sh` 里的 `NCORE`、`NTHREAD`
- `quick_conf.sh` 里的 CREST 速度选项，目前为 `--quick`
- `03_set.ini` 里的 `ngeom=3`，决定有多少个构象进入 Gaussian 优化
- 命令行里的电荷和自旋多重度

## 可选大体系入口

`quick_conf_gromacs.sh` 是给大体系或 host-guest complex 用的 GROMACS 采样模板。它不是最小 CREST 流程，但保留在这里方便以后复用。

```bash
./quick_conf_gromacs.sh COMPLEX.mol2 [charge] [multiplicity] [n_clusters]
```

使用前检查脚本中的 `GMX=/home/james/gromacs2026/bin/gmx`、线程数和 MD 步数。

## 依赖

需要命令在 PATH 中可用：

- `Multiwfn`
- `crest`
- `xtb`
- `g16`

本目录已带 `isostat`、`molclus`、`sobtop` 及相关参数文件。

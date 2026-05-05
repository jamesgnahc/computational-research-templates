#!/bin/bash
# ============================================================
# 从ORCA TDDFT+SOC输出文件提取关键信息
# Usage: ./extract_soc.sh YP2CB_final_soc.out
# Output: YP2CB_final_soc_summary.txt (包含所有信息+CSV表格)
# ============================================================

if [ $# -eq 0 ]; then
    echo "Usage: $0 <orca_soc.out>"
    exit 1
fi

outfile=$1
if [ ! -f "$outfile" ]; then
    echo "ERROR: $outfile not found"
    exit 1
fi

base="${outfile%.out}"
summary="${base}_summary.txt"

# 过滤掉二进制字符
clean=$(cat "$outfile" | tr -cd '\11\12\15\40-\176')

# ============================================================
# 1) 文本摘要报告
# ============================================================
{
echo "============================================================"
echo "  ORCA TDDFT+SOC Summary"
echo "  Source: $outfile"
echo "  Extracted: $(date '+%Y-%m-%d %H:%M')"
echo "============================================================"

# --- SCF总能量 ---
scf_energy=$(echo "$clean" | grep "FINAL SINGLE POINT ENERGY" | tail -1 | awk '{print $5}')
echo ""
echo ">>> SCF Total Energy"
echo "    E(SCF) = $scf_energy Eh"

# --- HOMO / LUMO ---
echo ""
echo ">>> Frontier Orbitals (HOMO/LUMO)"
echo "    MO      OCC     E(Eh)          E(eV)"
echo "    ------- ---     ----------     ----------"

# 找最后一个占据轨道(HOMO)和第一个空轨道(LUMO)
homo_line=$(echo "$clean" | awk '/ORBITAL ENERGIES/,/MULLIKEN/' | grep -E '^\s+[0-9]+\s+2\.0000' | tail -1)
lumo_line=$(echo "$clean" | awk '/ORBITAL ENERGIES/,/MULLIKEN/' | grep -E '^\s+[0-9]+\s+0\.0000' | head -1)
homo_idx=$(echo "$homo_line" | awk '{print $1}')
lumo_idx=$(echo "$lumo_line" | awk '{print $1}')
homo_ev=$(echo "$homo_line" | awk '{print $4}')
lumo_ev=$(echo "$lumo_line" | awk '{print $4}')
gap=$(echo "$homo_ev $lumo_ev" | awk '{printf "%.4f", $2 - $1}')

# HOMO-2 到 LUMO+2
echo "$clean" | awk -v h="$homo_idx" '/ORBITAL ENERGIES/,/MULLIKEN/' | \
    grep -E '^\s+[0-9]+\s+[02]\.' | \
    awk -v h="$homo_idx" -v l="$lumo_idx" \
    '$1 >= h-2 && $1 <= l+2 {
        label = ""
        if ($1 == h-2) label = "HOMO-2"
        else if ($1 == h-1) label = "HOMO-1"
        else if ($1 == h)   label = "HOMO"
        else if ($1 == l)   label = "LUMO"
        else if ($1 == l+1) label = "LUMO+1"
        else if ($1 == l+2) label = "LUMO+2"
        printf "    %-4s    %s    %12s    %10s    %s\n", $1, $2, $3, $4, label
    }'
echo ""
echo "    HOMO-LUMO gap = $gap eV"

# --- 激发态 (Singlet) ---
echo ""
echo ">>> Singlet Excited States"
echo "    State   E(eV)      E(cm-1)    Wavelength   Main Transition        Weight"
echo "    ------  --------   --------   ----------   --------------------   ------"
echo "$clean" | awk '
/TD-DFT\/TDA EXCITED STATES \(SINGLETS\)/,/Entering triplet|TD-DFT\/TDA EXCITED STATES \(TRIPLETS\)/ {
    if ($0 ~ /^STATE/) {
        state = $2 + 0
        # 提取 E= 后面的值
        match($0, /E=\s+[-0-9.]+/)
        e_au = substr($0, RSTART+2, RLENGTH-2) + 0
        match($0, /[-0-9.]+ eV/)
        e_ev = substr($0, RSTART, RLENGTH-3) + 0
        match($0, /[-0-9.]+ cm/)
        e_cm = substr($0, RSTART, RLENGTH-3) + 0
        if (e_cm > 0) wl = 10000000.0 / e_cm; else wl = 0
        getline
        # 提取跃迁
        trans = ""
        weight = ""
        if (NF >= 4 && $2 == "->") {
            trans = $1 " -> " $3
            # 找冒号后面的数字
            for (i=1; i<=NF; i++) {
                if ($i ~ /^[0-9]\.[0-9]+$/) { weight = $i; break }
            }
        }
        if (wl > 0)
            printf "    S%-5d  %8.4f   %8.1f   %8.1f nm   %-22s %s\n", state, e_ev, e_cm, wl, trans, weight
        else
            printf "    S%-5d  %8.4f   %8.1f   %10s   %-22s %s\n", state, e_ev, e_cm, "N/A", trans, weight
    }
}'

# --- 激发态 (Triplet) ---
echo ""
echo ">>> Triplet Excited States"
echo "    State   E(eV)      E(cm-1)    Wavelength   Main Transition        Weight"
echo "    ------  --------   --------   ----------   --------------------   ------"
echo "$clean" | awk '
/TD-DFT\/TDA EXCITED STATES \(TRIPLETS\)/,/SPIN-ORBIT COUPLING/ {
    if ($0 ~ /^STATE/) {
        state = $2 + 0
        match($0, /[-0-9.]+ eV/)
        e_ev = substr($0, RSTART, RLENGTH-3) + 0
        match($0, /[-0-9.]+ cm/)
        e_cm = substr($0, RSTART, RLENGTH-3) + 0
        if (e_cm > 0) wl = 10000000.0 / e_cm; else wl = 0
        getline
        trans = ""
        weight = ""
        if (NF >= 4 && $2 == "->") {
            trans = $1 " -> " $3
            for (i=1; i<=NF; i++) {
                if ($i ~ /^[0-9]\.[0-9]+$/) { weight = $i; break }
            }
        }
        tnum = state - 3  # triplet编号从T1开始
        if (wl > 0)
            printf "    T%-5d  %8.4f   %8.1f   %8.1f nm   %-22s %s\n", tnum, e_ev, e_cm, wl, trans, weight
        else
            printf "    T%-5d  %8.4f   %8.1f   %10s   %-22s %s\n", tnum, e_ev, e_cm, "N/A", trans, weight
    }
}'

# --- S-T能隙 ---
echo ""
echo ">>> S1-T1 Gap"
s1_ev=$(echo "$clean" | awk '/EXCITED STATES \(SINGLETS\)/,/EXCITED STATES \(TRIPLETS\)/' | grep "^STATE  1:" | awk '{for(i=1;i<=NF;i++) if($i=="eV") print $(i-1)}')
t1_ev=$(echo "$clean" | awk '/EXCITED STATES \(TRIPLETS\)/,/SPIN-ORBIT/' | grep "^STATE  4:" | awk '{for(i=1;i<=NF;i++) if($i=="eV") print $(i-1)}')
if [ -n "$s1_ev" ] && [ -n "$t1_ev" ]; then
    dst=$(echo "$s1_ev $t1_ev" | awk '{printf "%.6f", $1 - $2}')
    dst_cm=$(echo "$s1_ev $t1_ev" | awk '{printf "%.1f", ($1 - $2) * 8065.54}')
    echo "    E(S1) = $s1_ev eV"
    echo "    E(T1) = $t1_ev eV"
    echo "    Delta(S1-T1) = $dst eV = $dst_cm cm-1"
else
    echo "    (Could not parse S1/T1 energies)"
fi

# --- SOC校正后能级 ---
echo ""
echo ">>> SOC Corrected Energy Levels"
echo "    State   E(cm-1)     E(eV)      Nature"
echo "    ------  ---------   --------   --------"
echo "$clean" | awk '
/Eigenvectors of the SOC matrix/,/TD-DFT\/TDA-EXCITATION/ {
    if ($0 ~ /^ STATE/) {
        state = $2 + 0
        gsub(/:/, "", $3)
        e_cm = $3 + 0
        e_ev = e_cm / 8065.54
        singlet_w = 0; triplet_w = 0
        while (1) {
            if ((getline line) <= 0) break
            if (line ~ /^ STATE/ || line ~ /^$/) break
            n = split(line, f)
            if (n >= 7) {
                w = f[1] + 0
                spin = f[n-1] + 0
                if (spin == 0) singlet_w += w
                else triplet_w += w
            }
        }
        total = singlet_w + triplet_w
        if (total > 0) {
            sp = singlet_w / total * 100
            tp = triplet_w / total * 100
        } else { sp = 0; tp = 0 }
        if (sp > tp)
            nature = sprintf("%.0f%% S / %.0f%% T", sp, tp)
        else
            nature = sprintf("%.0f%% T / %.0f%% S", tp, sp)
        printf "    %-6d  %9.2f   %8.4f   %s\n", state, e_cm, e_ev, nature
        # 如果读到了下一个STATE行，需要回退处理
        # awk不能回退，所以在while中break时已经消费了那一行
        # 重新检查当前line
        if (line ~ /^ STATE/) {
            $0 = line
            # 不能goto，在下一轮循环处理
        }
    }
}'

# --- SOC矩阵元 (S-T coupling) ---
echo ""
echo ">>> Key SOC Matrix Elements (S0 <-> Tn, S1 <-> Tn)"
echo "    Coupling                |SOC| (cm-1)"
echo "    ----------------------  -----------"
# 从SOC矩阵的real和imaginary part计算|SOC|
# S0=row0, S1=row1, S2=row2, S3=row3, T1(ms=-1)=row4, T1(ms=0)=row7, T1(ms=+1)=row10
# 对于S_n和T_m之间的SOC: |SOC| = sqrt(sum of |<Sn|SOC|Tm,ms>|^2 for ms=-1,0,+1)
# 简化：直接从SOC corrected spectrum读取

# --- SOC校正吸收光谱 ---
echo ""
echo ">>> SOC Corrected Absorption Spectrum"
echo "    Transition              E(eV)     E(cm-1)   lambda(nm)   fosc"
echo "    -----------------------  -------   --------  ----------   -----------"
echo "$clean" | awk '
/SOC CORRECTED ABSORPTION SPECTRUM VIA TRANSITION ELECTRIC DIPOLE MOMENTS/,/SOC CORRECTED ABSORPTION SPECTRUM VIA TRANSITION VELOCITY/ {
    if ($0 ~ /^  0-.*->/) {
        # 格式: "  0-3.0A  ->  4-3.0A    0.1039    838.3  11929.5  0.000605811  ..."
        sub(/->/, "->", $0)
        trans = $1 " -> " $3
        e_ev = $4 + 0
        e_cm = $5 + 0
        wl = $6 + 0
        fosc = $7 + 0
        printf "    %-25s %7.4f   %8.1f  %8.1f     %.6e\n", trans, e_ev, e_cm, wl, fosc
    }
}'

# --- CSV: 前线轨道 ---
echo ""
echo ">>> [CSV] Frontier Orbitals (HOMO-5 ~ LUMO+5)"
echo "MO,OCC,E_Eh,E_eV,Label"
echo "$clean" | awk '/ORBITAL ENERGIES/,/MULLIKEN/' | \
    grep -E '^\s+[0-9]+\s+[02]\.' | \
    awk -v h="$homo_idx" -v l="$lumo_idx" \
    '$1 >= h-5 && $1 <= l+5 {
        label = ""
        diff_h = $1 - h
        diff_l = $1 - l
        if ($2 == "2.0000") {
            if (diff_h == 0) label = "HOMO"
            else label = "HOMO" diff_h
        } else {
            if (diff_l == 0) label = "LUMO"
            else if (diff_l > 0) label = "LUMO+" diff_l
        }
        printf "%s,%s,%s,%s,%s\n", $1, $2, $3, $4, label
    }'

# --- CSV: 激发态 ---
echo ""
echo ">>> [CSV] Excited States"
echo "State,Type,E_eV,E_cm-1,Transition,Weight"
echo "$clean" | awk '
/TD-DFT\/TDA EXCITED STATES \(SINGLETS\)/,/Entering triplet|TD-DFT\/TDA EXCITED STATES \(TRIPLETS\)/ {
    if ($0 ~ /^STATE/) {
        state = $2 + 0
        match($0, /[-0-9.]+ eV/)
        e_ev = substr($0, RSTART, RLENGTH-3) + 0
        match($0, /[-0-9.]+ cm/)
        e_cm = substr($0, RSTART, RLENGTH-3) + 0
        getline
        trans = ""; weight = ""
        if (NF >= 4 && $2 == "->") {
            trans = $1 "->" $3
            for (i=1; i<=NF; i++) if ($i ~ /^[0-9]\.[0-9]+$/) { weight = $i; break }
        }
        printf "S%d,Singlet,%s,%s,%s,%s\n", state, e_ev, e_cm, trans, weight
    }
}
/TD-DFT\/TDA EXCITED STATES \(TRIPLETS\)/,/SPIN-ORBIT COUPLING/ {
    if ($0 ~ /^STATE/) {
        state = $2 + 0
        match($0, /[-0-9.]+ eV/)
        e_ev = substr($0, RSTART, RLENGTH-3) + 0
        match($0, /[-0-9.]+ cm/)
        e_cm = substr($0, RSTART, RLENGTH-3) + 0
        getline
        trans = ""; weight = ""
        if (NF >= 4 && $2 == "->") {
            trans = $1 "->" $3
            for (i=1; i<=NF; i++) if ($i ~ /^[0-9]\.[0-9]+$/) { weight = $i; break }
        }
        tnum = state - 3
        printf "T%d,Triplet,%s,%s,%s,%s\n", tnum, e_ev, e_cm, trans, weight
    }
}'

# --- CSV: SOC校正吸收光谱 ---
echo ""
echo ">>> [CSV] SOC Corrected Absorption Spectrum"
echo "Transition,E_eV,E_cm-1,Wavelength_nm,fosc,D2_au2"
echo "$clean" | awk '
/SOC CORRECTED ABSORPTION SPECTRUM VIA TRANSITION ELECTRIC DIPOLE MOMENTS/,/SOC CORRECTED ABSORPTION SPECTRUM VIA TRANSITION VELOCITY/ {
    if ($0 ~ /^  0-.*->/) {
        printf "%s -> %s,%s,%s,%s,%s,%s\n", $1, $3, $4, $5, $6, $7, $8
    }
}'

echo ""
echo "============================================================"
echo "  End of Summary"
echo "============================================================"

} > "$summary"

echo ""
echo "Done! -> $summary"
echo ""
cat "$summary"

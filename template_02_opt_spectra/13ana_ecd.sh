#!/bin/bash

start_time=$(date +%s)   # 记录脚本开始时间

echo "🔹 Activating conda environment..."
source /root/soft/anaconda3/etc/profile.d/conda.sh  # 兼容不同 Shell
conda activate tjenv


# 切换到当前脚本所在的目录
cd "$(dirname "$0")"

# 循环处理每个 *_traj.xyz 文件
for traj_file in *_traj.xyz; do
  # 获取不带扩展名的文件名
  base_name="${traj_file%_traj.xyz}"  
  # 检查文件是否存在
     
  if [ -e "$traj_file" ]; then
    
     #08制作Shermo的输入文件
  	 find . -type f -name "${base_name}_09_*.txt" -delete
     find . -type f -name "${base_name}_08_*.txt" -delete
     
     # 获取文件列表
     freq_files=(${base_name}_04_freq_gau00*.log)
     sp_files=(${base_name}_05_sp_orca00*.log)
     
     # 获取当前目录路径
     current_path=$(pwd)
     
     # 确保至少有一个文件匹配条件
     if [ ${#freq_files[@]} -gt 0 ]; then
         # 创建文件并写入数据
         for ((i = 0; i < ${#freq_files[@]}; i++)); do
             freq_file=${freq_files[$i]}
             sp_file=${sp_files[$i]}
             
             # 提取文件名和路径，写入文件
             freq_path="${current_path}/${freq_file}"
             sp_energy=$(grep "FINAL SINGLE POINT ENERGY" "$sp_file" | awk '{print $5}')
             echo "${current_path}/${freq_file};${sp_energy}" >> "${base_name}_08_sher00_input.txt"
         done
     else
         echo "没有找到 $freq_files 匹配文件"
     fi
     
     head -n 6 "${base_name}_08_sher00_input.txt" > "${base_name}_08_sher01_input.txt"
     
     
     head -n 6 "${base_name}_08_sher00_input.txt" > "${base_name}_08_sher02_input.txt"  
     ###same below head -n 4  "${base_name}_010_ecd00_rate.txt" >  "${base_name}_010_ecd01_rate.txt"
     
     # 08_shermo01.sh获得NMR的比例，08_shermo02.sh获得ECD的比例                          
     Shermo "${base_name}_08_sher00_input.txt" | tee "${base_name}_08_sher00rate.txt" 
     Shermo "${base_name}_08_sher01_input.txt" | tee "${base_name}_08_sher01rate.txt" 
     Shermo "${base_name}_08_sher02_input.txt" | tee "${base_name}_08_sher02rate.txt" 
     
     grep "Boltzmann weight=" "${base_name}_08_sher01rate.txt"  | awk '{print substr($0,length($0)-7)/100}' > "${base_name}_08_ecdrate01.txt"
     grep "Boltzmann weight=" "${base_name}_08_sher02rate.txt"  | awk '{print substr($0,length($0)-7)/100}' > "${base_name}_08_ecdrate02.txt"
     grep "Boltzmann weight=" "${base_name}_08_sher01rate.txt"  | awk '{print substr($0, length($0)-7)}' > "${base_name}_08_nmrrate.txt"
     
    
    #制作Multiwfn 计算ECD的输入文件
    # 获取文件列表
    ecd_files=(${base_name}_07_ecd01_gau*.log)
    
    # 获取当前目录路径
    current_path=$(pwd)
    # 确保目标文件不存在或清空
    output_file="${base_name}_010_ecd01_file.txt"
    > "$output_file"  # 清空目标文件
    # 确保至少有一个文件匹配条件
    if [ ${#ecd_files[@]} -gt 0 ]; then
        # 去重并写入文件
        for file in $(printf "%s\n" "${ecd_files[@]}" | sort | uniq); do
            echo "\"${current_path}/${file}\"" >> "$output_file"
        done
        echo "文件生成成功: $output_file"
    else
        echo "没有找到匹配文件"
    fi    
    
    paste "${base_name}_010_ecd01_file.txt" "${base_name}_08_ecdrate02.txt" > "${base_name}_010_ecd00_rate.txt"
    
    head -n 6  "${base_name}_010_ecd00_rate.txt" >  "${base_name}_010_ecd01_rate.txt"
    
    
    sed 's/07_ecd01_/07_ecd02_/g' "${base_name}_010_ecd01_rate.txt" > "${base_name}_010_ecd02_rate.txt"
    sed 's/07_ecd01_/07_ecd03_/g' "${base_name}_010_ecd01_rate.txt" > "${base_name}_010_ecd03_rate.txt"
    
    #Multiwfn获得三组泛函权重之后的ECD结果
    # 00010_ecd01_mul.sh
    mv -f  "${base_name}_010_ecd01_rate.txt" multiple.txt
    
    Multiwfn multiple.txt < 10_ecd01.txt
    
    mv -f  multiple.txt  "${base_name}_010_ecd01_rate.txt"
    
    mv -f spectrum_curve.txt "${base_name}_010_spectrum01_curve.txt"
    mv -f spectrum_line.txt "${base_name}_010_spectrum01_line.txt"
    mv -f curveall.txt "${base_name}_010_curveall01.txt"
    mv -f dislin.png "${base_name}_010_dislin01.png"
    
    # 00010_ecd02_mul.sh
    mv -f  "${base_name}_010_ecd02_rate.txt" multiple.txt
    
    Multiwfn multiple.txt < 10_ecd02.txt
    
    mv -f  multiple.txt  "${base_name}_010_ecd02_rate.txt"
    
    
    mv -f spectrum_curve.txt "${base_name}_010_spectrum02_curve.txt"
    mv -f spectrum_line.txt "${base_name}_010_spectrum02_line.txt"
    mv -f curveall.txt "${base_name}_010_curveall02.txt"
    mv -f dislin.png "${base_name}_010_dislin02.png"
    
    
    # 00010_ecd03_mul.sh
    mv -f  "${base_name}_010_ecd03_rate.txt" multiple.txt
    
    Multiwfn multiple.txt < 10_ecd03.txt
    
    mv -f  multiple.txt  "${base_name}_010_ecd03_rate.txt"
    
    
    mv -f spectrum_curve.txt "${base_name}_010_spectrum03_curve.txt"
    mv -f spectrum_line.txt "${base_name}_010_spectrum03_line.txt"
    mv -f curveall.txt "${base_name}_010_curveall03.txt"
    mv -f dislin.png "${base_name}_010_dislin03.png"
    
    cp "${base_name}.csv" "${base_name}_010_spectrum01_curve.csv"
    cp "${base_name}.csv" "${base_name}_010_spectrum02_curve.csv"
    cp "${base_name}.csv" "${base_name}_010_spectrum03_curve.csv"
    


    
  else
     echo "文件 $traj_file 不存在。"
  fi
done

        
./sim_ecd.py
./sim_ecdmirror.py
vmd -dispdev text -e render_vmd.tcl -eofexit
./extract_en02.py
./xyz2word.py

./fig2ppt.py
./clean.py
conda deactivate



# **确保名言文档存在**
QUOTE_FILE="star_cloud_quotes.txt"
if [ ! -f "$QUOTE_FILE" ]; then
    echo "❌ 错误：文件 $QUOTE_FILE 不存在！"
    exit 1
fi

# **计算文件总行数**
TOTAL_LINES=$(wc -l < "$QUOTE_FILE")

# **随机选择一行**
RANDOM_INDEX=$((RANDOM % TOTAL_LINES + 1))
RANDOM_QUOTE=$(sed -n "${RANDOM_INDEX}p" "$QUOTE_FILE")



# **计算运行时间**
end_time=$(date +%s)
runtime=$((end_time - start_time))
hours=$((runtime / 3600))
minutes=$((runtime / 60))
hostname=$(hostname)

echo "$RANDOM_QUOTE $hostname $hours 小时 $minutes 分钟 任务完成" | mail -s "每日智慧 | $hostname 任务完成！" 944671929@qq.com

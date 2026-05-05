set structure_files [glob *_md03.gro]   ;# 查找所有 .gro 文件
set trajectory_files [glob *_md03.xtc]  ;# 查找所有 .xtc 文件

foreach gro_file $structure_files {
    set base_name [file rootname $gro_file]  ;# 提取 base_name
    set base_name_clean [regsub "_md03$" $base_name ""]  ;# 去除 _md03
    set xtc_file "${base_name}.xtc"

    if {[file exists $xtc_file]} {
        puts "✅ 处理文件: $gro_file 和 $xtc_file"

        # 载入 .gro 和 .xtc 轨迹
        mol new $gro_file type gro
        mol addfile $xtc_file type xtc waitfor all

        # **保存完整轨迹**
        set output_traj "${base_name_clean}_traj.xyz"
        animate write xyz $output_traj beg 0 end -1

        # **提取第一个帧**
        set output_traj2 "${base_name_clean}_traj2.xyz"
        animate write xyz $output_traj2 beg 0 end 0

        puts "✅ 已保存: $output_traj 和 $output_traj2"

        # 删除分子，释放内存
        mol delete all
    } else {
        puts "⚠️ 找不到匹配的 .xtc 文件: $xtc_file"
    }
}

quit

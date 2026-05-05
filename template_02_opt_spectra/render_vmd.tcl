# 视角保存
proc sv {} {
    set myfile [open view.txt w]
    set view [molinfo top get {center_matrix rotate_matrix scale_matrix global_matrix}]
    puts $myfile $view
    puts $myfile [display get size]
    close $myfile
}

# 视角加载
proc lv {} {
    set myfile [open view.txt r]
    gets $myfile view
    gets $myfile winsize
    close $myfile
    eval "display resize $winsize"
    for {set i 0} {$i<[molinfo num]} {incr i} {
        set id [molinfo index $i]
        molinfo $id set {center_matrix rotate_matrix scale_matrix global_matrix} $view
    }
}

# 渲染优化参数
color Display Background white
set isoval 0.6
display depthcue off
display projection Orthographic
axes location Off
display shadows on                                                        # 打开阴影                           
display distance -7.0                
display height 10                    
light 3 on                                                         
render aasamples TachyonLOptiXInternal 2048                     # 设置抗锯齿强度，值越大越平滑但渲染越慢
render aosamples TachyonLOptiXInternal 2048    # 打开AO

logfile console  ;# 详细日志

# 读取所有符合 *_04_input.xyz 的文件
set structure_files [glob *_04_input.xyz]
if {[llength $structure_files] == 0} {
    puts "Error: No files matching *_04_input.xyz found!"
    quit
}

# 定义要处理的帧范围
set frames [list 0 1 2 3 4 5]  ;# 假设处理前 5 帧

# 处理所有符合的 XYZ 文件
foreach filename $structure_files {
    puts "Loading file: $filename"
    mol new $filename type xyz
    set base_name [file rootname $filename]

    # 清空 selected_frames 列表，确保每个文件独立处理
    set selected_frames [list]

    # 逐一选择每一帧并添加到 selected_frames 列表中
    foreach frame $frames {
        # 如果需要条件判断，可以在这里添加
        lappend selected_frames $frame
    }

    # 跳转到选中的帧
    foreach frame $selected_frames {
        animate goto $frame
        puts "Processing frame: $frame"

        # 设置分子显示风格
        mol default style CPK
        mol modstyle 0 top CPK 0.8 0.3 18.0 12.0
        color Name C tan
        color change rgb tan 0.700000 0.560000 0.360000
        material change mirror Opaque 0.15
        material change outline Opaque 4.000000
        material change outlinewidth Opaque 0.5
        material change ambient Glossy 0.1
        material change diffuse Glossy 0.600000
        material change opacity Glossy 0.75
        material change ambient Opaque 0.08
        material change mirror Opaque 0.0
        material change shininess Glossy 1.0
        mol modcolor 1 top ColorID 12
        mol modcolor 2 top ColorID 22
        display distance -7.0
        display height 10
        light 3 on

        # 渲染 TGA
        set output_file "${base_name}_frame${frame}"
        render Tachyon "${output_file}.dat"
        if {[catch {
            exec /usr/local/lib/vmd/tachyon_LINUXAMD64 "${output_file}.dat" -format BMP -o "${output_file}.bmp" -mediumshade -trans_vmd -res 2000 1500 -numthreads 16 -aasamples 256
        } err]} {
            puts "Error rendering frame $frame: $err"
        } else {
            puts "Rendered frame $frame: ${output_file}.bmp"
        }
        # PNG 编号 +1
        set png_frame [expr $frame + 1]
        set png_output_file "${base_name}_frame${png_frame}.png"

        # 转换为 PNG
        if {[catch {exec convert "${output_file}.bmp" -trim -quality 800 "${png_output_file}"} err]} {
            puts "Error converting TGA to PNG: $err"
        } else {
            puts "Converted to PNG: ${png_output_file}"
        }
    }

    mol delete all  ;# 清空当前分子
}

quit
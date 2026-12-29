# ============================================================================
# create_vivado_proj.tcl - Tao project Vivado 2022.2 (.xpr) san sang mo & chay
#                          cho he thong RISCV_ArtyA7_uart (RV32I + UART + AES-128)
#
#   vivado -mode batch -source create_vivado_proj.tcl
#   vivado -mode batch -source create_vivado_proj.tcl -tclargs 35t
#   vivado -mode batch -source create_vivado_proj.tcl -tclargs 100t
#   vivado -mode batch -source create_vivado_proj.tcl -tclargs all
#
#   Dau ra:
#     vivado/arty_a7_35t/riscv_aes_35t.xpr    (xc7a35ticsg324-1L)
#     vivado/arty_a7_100t/riscv_aes_100t.xpr  (xc7a100tcsg324-1)
# ============================================================================

set target "all"
if {[llength $argv] > 0} {
    set arg0 [string tolower [lindex $argv 0]]
    if {$arg0 in {35t 100t all}} {
        set target $arg0
    } else {
        puts "ERROR: Tham so khong hop le '$arg0'. Chi chap nhan: 35t | 100t | all"
        exit 1
    }
}

set root [file normalize [file dirname [info script]]]

proc add_simset {ss tb_files top_mod more_opts {is_default 0}} {
    if {!$is_default} {
        create_fileset -simset $ss
    }
    set fs [get_filesets $ss]
    add_files -fileset $fs -norecurse $tb_files
    set_property used_in {simulation} [get_files -of_objects $fs]
    set_property top $top_mod $fs
    set_property -name {xsim.simulate.runtime} -value {all} -objects $fs
    if {$more_opts ne ""} {
        set_property -name {xsim.simulate.xsim.more_options} -value $more_opts -objects $fs
    }
    update_compile_order -fileset $fs
}

proc build_proj {proj_name sub_dir part} {
    global root
    set proj_dir "$root/vivado/$sub_dir"
    file mkdir $proj_dir

    puts "=== Tao project $proj_name ($part) tai $proj_dir ==="
    create_project $proj_name $proj_dir -part $part -force

    # ---- RTL sources (tham chieu tai cho, khong copy) ----
    set rtl_files [lsort [glob "$root/rtl/*.v"]]
    add_files -fileset sources_1 -norecurse $rtl_files
    set_property top RISCV_ArtyA7_uart [current_fileset]

    # ---- Constraints ----
    add_files -fileset constrs_1 -norecurse "$root/constraints/RISCV_ArtyA7_uart.xdc"

    # ---- Implementation settings khop voi build_soc.tcl (100 MHz) ----
    set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
    set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]

    # Duong dan tuong doi tu vivado/<sub_dir>/<proj>.sim/<simset>/behav/xsim/ ve tb/data/
    set rel_data "../../../../../../tb/data"

    # ---- 8 Simulation sets san sang chay ----
    add_simset sim_1 \
        [list "$root/tb/system/tb_aes_pipeline.v"] \
        tb_aes_pipeline \
        "-testplusarg IMEM=$rel_data/prog_aes_hw_test/imem.hex -testplusarg DMEM=$rel_data/prog_aes_hw_test/dmem.hex -testplusarg EXPECT=1" \
        1

    add_simset sim_aes_bench \
        [list "$root/tb/system/tb_aes_bench.v"] \
        tb_aes_bench \
        "-testplusarg IMEM=$rel_data/prog_aes_bench/imem.hex -testplusarg DMEM=$rel_data/prog_aes_bench/dmem.hex"

    add_simset sim_aes_edge \
        [list "$root/tb/system/tb_aes_edge.v"] \
        tb_aes_edge \
        ""

    add_simset sim_aes_vectors \
        [list "$root/tb/system/tb_aes_vectors.v"] \
        tb_aes_vectors \
        "-testplusarg VEC=$rel_data/aes_vectors/nist_kat.vec"

    add_simset sim_board_flow \
        [list "$root/tb/system/tb_board_flow.v"] \
        tb_board_flow \
        "-testplusarg HEX=$rel_data/prog_aes_hw_test/imem_board.hex"

    add_simset sim_uart_pipeline \
        [list "$root/tb/system/tb_uart_pipeline.v"] \
        tb_uart_pipeline \
        "-testplusarg IMEM=$rel_data/prog_uart_demo/imem.hex -testplusarg DMEM=$rel_data/prog_uart_demo/dmem.hex"

    add_simset sim_uart_loader \
        [list "$root/tb/system/tb_uart_loader.v"] \
        tb_uart_loader \
        ""

    add_simset sim_cpu_core \
        [list "$root/tb/core/RISCV_PIPELINE.v" "$root/tb/core/tb_RISCV_pipeline.v"] \
        tb_RISCV_pipeline \
        "-testplusarg IMEM=$rel_data/rv32i_full.hex"

    current_fileset -simset [get_filesets sim_1]
    update_compile_order -fileset sources_1

    puts "    Done: $proj_dir/$proj_name.xpr"
    close_project
}

if {$target eq "35t" || $target eq "all"} {
    build_proj riscv_aes_35t arty_a7_35t xc7a35ticsg324-1L
}
if {$target eq "100t" || $target eq "all"} {
    build_proj riscv_aes_100t arty_a7_100t xc7a100tcsg324-1
}

puts "=== HOAN TAT TAO PROJECT VIVADO 2022.2 ==="

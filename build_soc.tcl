# ============================================================================
# build_soc.tcl - Build bitstream cho he thong RISCV_ArtyA7_uart
#                 (RV32I pipeline + UART MMIO + bo tang toc AES-128), 100 MHz
#
#   vivado -mode batch -source build_soc.tcl -tclargs <part> <out_dir>
#     Arty A7-35T  : xc7a35ticsg324-1L
#     Arty A7-100T : xc7a100tcsg324-1
#
#   Ket qua trong <out_dir>: RISCV_ArtyA7_uart.bit, timing.rpt, util.rpt, result.txt
# ============================================================================
set part [lindex $argv 0]
set out  [file normalize [lindex $argv 1]]
set top  RISCV_ArtyA7_uart
set root [file normalize [file dirname [info script]]]

file mkdir $out
set_param general.maxThreads 4

foreach f [glob $root/rtl/*.v] { read_verilog $f }
read_xdc $root/constraints/RISCV_ArtyA7_uart.xdc

synth_design -top $top -part $part
opt_design
place_design
phys_opt_design
route_design
phys_opt_design

report_timing_summary -max_paths 5 -file $out/timing.rpt
report_utilization -file $out/util.rpt
write_bitstream -force $out/$top.bit

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
set fh [open $out/result.txt w]
puts $fh "top=$top part=$part clk=100MHz wns=$wns whs=$whs"
close $fh

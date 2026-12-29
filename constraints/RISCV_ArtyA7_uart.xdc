## ============================================================================
## Rang buoc chan cho RISCV_ArtyA7_uart tren board Digilent Arty A7-35T / 100T
## FPGA: xc7a35ticsg324-1L / xc7a100tcsg324-1
## ============================================================================

## ---------- Clock 100 MHz ----------
set_property -dict { PACKAGE_PIN E3   IOSTANDARD LVCMOS33 } [get_ports CLK100MHZ]
create_clock -add -name sys_clk_pin -period 10.000 -waveform {0 5} [get_ports CLK100MHZ]

## ---------- Cong tac SW0..SW3 ----------
set_property -dict { PACKAGE_PIN A8   IOSTANDARD LVCMOS33 } [get_ports {sw[0]}]
set_property -dict { PACKAGE_PIN C11  IOSTANDARD LVCMOS33 } [get_ports {sw[1]}]
set_property -dict { PACKAGE_PIN C10  IOSTANDARD LVCMOS33 } [get_ports {sw[2]}]
set_property -dict { PACKAGE_PIN A10  IOSTANDARD LVCMOS33 } [get_ports {sw[3]}]

## ---------- Nut nhan BTN0..BTN3 ----------
set_property -dict { PACKAGE_PIN D9   IOSTANDARD LVCMOS33 } [get_ports {btn[0]}]
set_property -dict { PACKAGE_PIN C9   IOSTANDARD LVCMOS33 } [get_ports {btn[1]}]
set_property -dict { PACKAGE_PIN B9   IOSTANDARD LVCMOS33 } [get_ports {btn[2]}]
set_property -dict { PACKAGE_PIN B8   IOSTANDARD LVCMOS33 } [get_ports {btn[3]}]

## ---------- 4 LED xanh LD4..LD7 ----------
set_property -dict { PACKAGE_PIN H5   IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN J5   IOSTANDARD LVCMOS33 } [get_ports {led[1]}]
set_property -dict { PACKAGE_PIN T9   IOSTANDARD LVCMOS33 } [get_ports {led[2]}]
set_property -dict { PACKAGE_PIN T10  IOSTANDARD LVCMOS33 } [get_ports {led[3]}]

## ---------- LED RGB (chi dung mot so mau) ----------
set_property -dict { PACKAGE_PIN F6   IOSTANDARD LVCMOS33 } [get_ports led0_g]
set_property -dict { PACKAGE_PIN G3   IOSTANDARD LVCMOS33 } [get_ports led1_r]
set_property -dict { PACKAGE_PIN J2   IOSTANDARD LVCMOS33 } [get_ports led2_g]
set_property -dict { PACKAGE_PIN H6   IOSTANDARD LVCMOS33 } [get_ports led3_g]
set_property -dict { PACKAGE_PIN K2   IOSTANDARD LVCMOS33 } [get_ports led3_b]

## ---------- UART qua cong micro-USB (FT2232) ----------
set_property -dict { PACKAGE_PIN D10  IOSTANDARD LVCMOS33 } [get_ports uart_rxd_out]
set_property -dict { PACKAGE_PIN A9   IOSTANDARD LVCMOS33 } [get_ports uart_txd_in]
set_false_path -from [get_ports uart_txd_in]
set_false_path -to   [get_ports uart_rxd_out]

## ---------- Nut nhan / cong tac la tin hieu bat dong bo ----------
set_false_path -from [get_ports {btn[*]}]
set_false_path -from [get_ports {sw[*]}]

## ---------- LED chi thi (khong co rang buoc thoi gian ngo ra) ----------
set_false_path -to [get_ports {led[*] led0_g led1_r led2_g led3_g led3_b}]

## ---------- Clock CPU (qua BUFGCE) ----------
## CPU pipeline: 100 MHz, chu ky 10 ns.
create_generated_clock -name cpu_clk -source [get_pins bufgce_cpu/I] -divide_by 1 [get_pins bufgce_cpu/O]

## ---------- Cau hinh ----------
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

`timescale 1ns / 1ps
// RISCV_PIPELINE: Wrapper loi CPU RV32I pipeline 5 tang (chi CPU + IMEM + DMEM).
// Su dung chung logic voi RISCV_PIPELINE_SOC (ENABLE_MMIO = 0).
module RISCV_PIPELINE
 #(parameter MEM_FILE  = "",
   parameter DMEM_FILE = "",
   parameter IMEM_AW   = 10,
   parameter DMEM_AW   = 10)
(
    input         clk, reset,
    output [31:0] pc_out,
    output [31:0] wb_data,
    output        wb_en,
    output        halt
);

    RISCV_PIPELINE_SOC #(
        .MEM_FILE   (MEM_FILE),
        .DMEM_FILE  (DMEM_FILE),
        .IMEM_AW    (IMEM_AW),
        .DMEM_AW    (DMEM_AW),
        .ENABLE_MMIO(0)
    ) u_core (
        .clk       (clk),
        .reset     (reset),
        .pc_out    (pc_out),
        .wb_data   (wb_data),
        .wb_en     (wb_en),
        .io_wr     (),
        .io_rd     (),
        .io_addr   (),
        .io_wdata  (),
        .io_rdata  (32'd0),
        .imem_we   (1'b0),
        .imem_waddr({IMEM_AW{1'b0}}),
        .imem_wdata(32'd0),
        .dbg_reg   (5'd0),
        .dbg_data  (),
        .halt      (halt)
    );

endmodule

`timescale 1ns / 1ps
// ============================================================================
// RISCV_ArtyA7_uart - CPU pipeline 5 tang + bo nap chuong trinh qua UART
//                      + ngoai vi MMIO (io_bus: UART 0x1000_xxxx, AES 0x1001_xxxx)
//                      (Arty A7, cong micro-USB, 115200 8N1)
//
//   Cong USB-UART dung chung:
//     RX (may tinh -> FPGA) : luc nap chi loader nhan; luc CPU chay chi uart_mmio
//                             nhan (loader xa bo ky tu cu).
//     TX (FPGA -> may tinh) : AND 2 duong TX (UART nghi o muc 1). Loader cho TX
//                             ranh truoc khi RUN va cho mmio_tx_busy=0 sau HALT/STOP.
//
//   BTN0 : reset (in lai loi chao, nap lai tu dia chi 0)
//   BTN1 : dung CPU thu cong khi dang chay (in STOP + thanh ghi)
//   LED4..7    : so lenh da nap (4 bit thap)
//   LD0 (xanh) : CPU dang chay
//   LD1 (do)   : dang reset
//   LD2 (xanh) : cho nap chuong trinh
//
//   Cach dung: xem uart_loader.v va sw/send_hex.ps1
// ============================================================================
module RISCV_ArtyA7_uart #(
    parameter CLKS_PER_BIT = 868            // 100 MHz / 115200
)(
    input        CLK100MHZ,
    input  [3:0] btn,
    input  [3:0] sw,                        // khong dung
    output [3:0] led,
    output       led0_g,
    output       led1_r,
    output       led2_g,
    output       led3_g,
    output       led3_b,
    input        uart_txd_in,               // may tinh -> FPGA
    output       uart_rxd_out               // FPGA -> may tinh
);
    wire clk = CLK100MHZ;

    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk) rst_sync <= {rst_sync[0], btn[0]};
    wire reset = rst_sync[1];

    // Dong bo 2-FF va bat canh len cho BTN1 (dung CPU thu cong)
    reg [2:0] stop_sync = 3'b000;
    always @(posedge clk) begin
        if (reset) stop_sync <= 3'b000;
        else       stop_sync <= {stop_sync[1:0], btn[1]};
    end
    wire stop_btn_pulse = stop_sync[1] & ~stop_sync[2];

    // ---------- Bo nap ----------
    wire        ld_cpu_rst, ld_cpu_ce, cpu_halt;
    wire        imem_we;
    wire [9:0]  imem_waddr;
    wire [31:0] imem_wdata;
    wire [4:0]  dbg_reg;
    wire [31:0] dbg_data;
    wire        running;
    wire [10:0] n_words;
    wire        loader_tx, mmio_tx, mmio_tx_busy;

    uart_loader #(
        .CLKS_PER_BIT(CLKS_PER_BIT),
        .IMEM_AW     (10)
    ) loader (
        .clk         (clk),
        .rst         (reset),
        .rx          (uart_txd_in),
        .tx          (loader_tx),
        .stop_btn    (stop_btn_pulse),
        .mmio_tx_busy(mmio_tx_busy),
        .cpu_rst     (ld_cpu_rst),
        .cpu_ce      (ld_cpu_ce),
        .cpu_halt    (cpu_halt),
        .imem_we     (imem_we),
        .imem_waddr  (imem_waddr),
        .imem_wdata  (imem_wdata),
        .dbg_reg     (dbg_reg),
        .dbg_data    (dbg_data),
        .running     (running),
        .n_words     (n_words)
    );

    // ---------- Clock CPU ----------
    wire cpu_clk;
    BUFGCE bufgce_cpu (
        .I (clk),
        .CE(reset | ld_cpu_ce),
        .O (cpu_clk)
    );

    // ---------- CPU ----------
    wire [31:0] pc_out, wb_data;
    wire        wb_en;
    wire        io_wr, io_rd;
    wire [31:0] io_addr, io_wdata, io_rdata;

    RISCV_PIPELINE_SOC #(
        .MEM_FILE (""),
        .DMEM_FILE("")
    ) cpu (
        .clk       (cpu_clk),
        .reset     (reset | ld_cpu_rst),
        .pc_out    (pc_out),
        .wb_data   (wb_data),
        .wb_en     (wb_en),
        .io_wr     (io_wr),
        .io_rd     (io_rd),
        .io_addr   (io_addr),
        .io_wdata  (io_wdata),
        .io_rdata  (io_rdata),
        .imem_we   (imem_we),
        .imem_waddr(imem_waddr),
        .imem_wdata(imem_wdata),
        .dbg_reg   (dbg_reg),
        .dbg_data  (dbg_data),
        .halt      (cpu_halt)
    );

    // ---------- Ngoai vi MMIO: UART + bo tang toc AES ----------
    io_bus #(.CLKS_PER_BIT(CLKS_PER_BIT)) io (
        .clk         (clk),
        .cpu_clk     (cpu_clk),
        .rst         (reset),
        .cpu_rst     (reset | ld_cpu_rst),
        .io_wr       (io_wr),
        .io_rd       (io_rd),
        .io_addr     (io_addr),
        .io_wdata    (io_wdata),
        .io_rdata    (io_rdata),
        .rx          (running ? uart_txd_in : 1'b1),
        .tx          (mmio_tx),
        .uart_tx_busy(mmio_tx_busy)
    );

    assign uart_rxd_out = loader_tx & mmio_tx;

    // ---------- LED ----------
    reg [3:0] pwm = 0;
    always @(posedge clk) pwm <= pwm + 1'b1;
    wire dim = (pwm == 4'd0);

    assign led    = n_words[3:0];
    assign led0_g = dim & running;
    assign led1_r = dim & reset;
    assign led2_g = dim & ld_cpu_rst & ~reset;
    assign led3_g = 1'b0;
    assign led3_b = 1'b0;

endmodule

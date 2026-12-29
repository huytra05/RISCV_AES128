`timescale 1ns / 1ps
// ============================================================================
// io_bus - Giai ma dia chi ngoai vi MMIO cua CPU RISC-V
//
//   CPU dua moi truy cap dia chi 0x1xxx_xxxx ra bus io_* (xem RISCV_PIPELINE).
//   io_bus chon thiet bi theo io_addr[19:16]:
//
//     0x1000_xxxx  uart_mmio : TX / STATUS / RX       (sw/uart.h)
//     0x1001_xxxx  aes_mmio  : bo tang toc AES-128    (sw/aes_hw.h)
//     con lai      doc = 0, ghi bi bo qua
//
//   Hai mien clock: clk (100 MHz, chay lien tuc) cho UART; cpu_clk cho CPU va AES.
// ============================================================================
module io_bus #(parameter CLKS_PER_BIT = 868)(
    input         clk,          // clock lien tuc (UART baud)
    input         cpu_clk,      // clock CPU
    input         rst,          // reset UART, dong bo voi clk
    input         cpu_rst,      // reset AES, dong bo voi cpu_clk

    input         io_wr,
    input         io_rd,
    input  [31:0] io_addr,
    input  [31:0] io_wdata,
    output [31:0] io_rdata,

    input         rx,
    output        tx,
    output        uart_tx_busy
);
    wire sel_uart = (io_addr[19:16] == 4'h0);
    wire sel_aes  = (io_addr[19:16] == 4'h1);

    wire [31:0] uart_rdata, aes_rdata;

    uart_mmio #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart (
        .clk        (clk),
        .cpu_clk    (cpu_clk),
        .rst        (rst),
        .rx_clear   (cpu_rst),
        .io_wr      (io_wr & sel_uart),
        .io_rd      (io_rd & sel_uart),
        .io_addr    (io_addr),
        .io_wdata   (io_wdata),
        .io_rdata   (uart_rdata),
        .rx         (rx),
        .tx         (tx),
        .tx_busy_out(uart_tx_busy)
    );

    aes_mmio u_aes (
        .clk     (cpu_clk),
        .rst     (cpu_rst),
        .sel     (sel_aes),
        .io_wr   (io_wr),
        .io_rd   (io_rd & sel_aes),
        .io_addr (io_addr),
        .io_wdata(io_wdata),
        .io_rdata(aes_rdata)
    );

    assign io_rdata = sel_aes  ? aes_rdata  :
                      sel_uart ? uart_rdata : 32'd0;
endmodule

`timescale 1ns / 1ps
// ============================================================================
// uart_mmio - Ngoai vi UART gan vao bus MMIO cua CPU
//
//   Ban do thanh ghi (dia chi goc 0x1000_0000):
//     0x1000_0000  UART_TX     (ghi)  : gui 1 byte (bit [7:0])
//     0x1000_0004  UART_STATUS (doc)  : bit0 = TX ban (chua gui duoc byte moi)
//                                       bit1 = RX co byte moi
//     0x1000_0008  UART_RX     (doc)  : byte vua nhan (doc xong tu xoa co bit1)
//
//   Hai mien clock:
//     - clk     : 100 MHz chay lien tuc -> uart_tx / uart_rx (toc do baud on dinh)
//     - cpu_clk : clock CPU qua BUFGCE
//   cpu_clk lay tu chinh clk nen 2 mien dong bo (cung canh). Moi lan CPU ghi TX
//   hoac doc RX chi keo dai 1 chu ky cpu_clk nhung co the dai nhieu chu ky clk,
//   nen dung co "dao bit" (toggle) de bao su kien dung 1 lan sang mien clk.
// ============================================================================
module uart_mmio #(parameter CLKS_PER_BIT = 868)(   // 100 MHz / 115200 baud
    input         clk,
    input         cpu_clk,
    input         rst,          // muc cao, dong bo voi clk
    input         rx_clear,     // xoa trang thai RX khi nap / reset CPU

    input         io_wr,
    input         io_rd,
    input  [31:0] io_addr,
    input  [31:0] io_wdata,
    output [31:0] io_rdata,

    input         rx,           // tu may tinh -> FPGA
    output        tx,           // FPGA -> may tinh
    output        tx_busy_out   // TX dang ban hoac con byte cho gui
);
    wire [1:0] reg_sel = io_addr[3:2];   // 0: TX, 1: STATUS, 2: RX

    // ---------------- Mien cpu_clk: ghi nhan lenh cua CPU ----------------
    reg       tx_req_t = 1'b0;   // dao bit moi lan CPU ghi UART_TX
    reg [7:0] tx_byte  = 8'd0;
    reg       rx_ack_t = 1'b0;   // dao bit moi lan CPU doc UART_RX

    always @(posedge cpu_clk) begin
        if (rst) begin
            tx_byte  <= 8'd0;
            tx_req_t <= 1'b0;
        end else if (io_wr && reg_sel == 2'd0) begin
            tx_byte  <= io_wdata[7:0];
            tx_req_t <= ~tx_req_t;
        end

        if (rst || rx_clear) begin
            rx_ack_t <= 1'b0;
        end else if (io_rd && reg_sel == 2'd2) begin
            rx_ack_t <= ~rx_ack_t;
        end
    end

    // ---------------- Mien clk: dieu khien uart_tx / uart_rx ----------------
    reg  tx_req_seen = 1'b0;
    reg  rx_ack_seen = 1'b0;
    wire tx_busy;

    wire tx_pending = (tx_req_t != tx_req_seen);   // CPU da ghi, chua bat dau gui
    wire tx_start   = tx_pending & ~tx_busy;
    wire rx_read    = (rx_ack_t != rx_ack_seen);   // CPU vua doc RX -> xoa co

    always @(posedge clk) begin
        if (rst) begin
            tx_req_seen <= 1'b0;
            rx_ack_seen <= 1'b0;
        end else begin
            if (tx_start) tx_req_seen <= tx_req_t;
            if (rx_clear) rx_ack_seen <= 1'b0;
            else          rx_ack_seen <= rx_ack_t;
        end
    end

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk     (clk),
        .rst     (rst),
        .tx_start(tx_start),
        .tx_data (tx_byte),
        .tx      (tx),
        .tx_busy (tx_busy)
    );

    wire [7:0] rx_data;
    wire       rx_done, rx_ready;

    uart_rx #(.CLK_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk     (clk),
        .rst     (rst | rx_clear),
        .rx      (rx),
        .rx_read (rx_read),
        .rx_data (rx_data),
        .rx_done (rx_done),
        .rx_ready(rx_ready)
    );

    // Che co trong luc su kien chua sang toi mien clk, tranh CPU doc lai
    // trang thai cu (vd: doc RX 2 lan cung 1 byte).
    wire st_tx_busy  = tx_busy | tx_pending;
    wire st_rx_ready = rx_ready & ~rx_read;

    assign tx_busy_out = st_tx_busy;

    assign io_rdata = (reg_sel == 2'd1) ? {30'd0, st_rx_ready, st_tx_busy} :
                      (reg_sel == 2'd2) ? {24'd0, rx_data} :
                                          32'd0;
endmodule

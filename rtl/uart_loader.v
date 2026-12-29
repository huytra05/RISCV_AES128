`timescale 1ns / 1ps
// ============================================================================
// uart_loader - Nap chuong trinh hex qua UART, chay CPU, in thanh ghi ra UART
//
//   Terminal 115200 8N1 (PuTTY / Tera Term / script sw/send_hex.ps1):
//     - Go 8 ky tu hex = 1 lenh -> ghi vao Instruction_Mem tai dia chi tiep theo
//       (khoang trang duoc bo qua, Enter in dau nhac "AAAA> " = dia chi tiep theo)
//     - G : chay chuong trinh tu dia chi 0
//     - R : nap lai tu dia chi 0 (bo cac lenh da go)
//     - Ket thuc chuong trinh bang 0000006f (jal x0,0). Khi CPU toi lenh nay,
//       clock CPU bi dung va 32 thanh ghi duoc in ra. Nhan BTN1 khi dang chay
//       de dung thu cong (vd. chuong trinh lap vo han).
//
//   Dieu khien CPU (cpu_clk lay tu clk qua BUFGCE):
//       nap   : cpu_rst = 1, cpu_ce = 1  (clock chay de ghi Instruction_Mem)
//       chay  : cpu_rst = 0, cpu_ce = 1
//       dung  : cpu_rst = 0, cpu_ce = 0  (giu nguyen thanh ghi de in ra)
// ============================================================================
module uart_loader #(
    parameter CLKS_PER_BIT = 868,       // 100 MHz / 115200
    parameter IMEM_AW      = 10         // 1024 lenh
)(
    input                    clk,
    input                    rst,       // muc cao, dong bo voi clk

    input                    rx,        // may tinh -> FPGA
    output                   tx,        // FPGA -> may tinh
    input                    stop_btn,  // xung canh len BTN1 de dung CPU thu cong
    input                    mmio_tx_busy, // uart_mmio dang gui byte cuoi

    output reg               cpu_rst,
    output reg               cpu_ce,
    input                    cpu_halt,

    output reg               imem_we,
    output reg [IMEM_AW-1:0] imem_waddr,
    output reg [31:0]        imem_wdata,

    output     [4:0]         dbg_reg,
    input      [31:0]        dbg_data,

    output                   running,
    output     [IMEM_AW:0]   n_words    // so lenh da nap 0..2^IMEM_AW (hien len LED)
);
    // ------------------------------------------------------------------
    // Chuoi thong bao (chi ASCII)
    // ------------------------------------------------------------------
    // \015 = CR, \012 = LF (Verilog-2005 khong co "\r")
    localparam S0 = "\015\012\015\012== RV32I pipeline: nap chuong trinh qua UART ==\015\012Go 8 ky tu hex moi lenh. G = chay, R = nap lai tu 0. Dung bang 0000006f.";
    localparam S1 = "\015\012RUN...";
    localparam S2 = "\015\012HALT  so chu ky = 0x";
    localparam S3 = "\015\012STOP  so chu ky = 0x";
    localparam S4 = "  ?? (moi lenh can du 8 ky tu hex)";
    localparam S5 = "  ?? FULL (IMEM 1024 tu)";
    localparam L0 = 125, L1 = 8, L2 = 22, L3 = 22, L4 = 34, L5 = 24;   // do dai tung chuoi

    function [7:0] str_char(input [2:0] sel, input [7:0] i);
        begin
            case (sel)
                3'd0:    str_char = (i < L0) ? S0[8*(L0-1-i) +: 8] : 8'd0;
                3'd1:    str_char = (i < L1) ? S1[8*(L1-1-i) +: 8] : 8'd0;
                3'd2:    str_char = (i < L2) ? S2[8*(L2-1-i) +: 8] : 8'd0;
                3'd3:    str_char = (i < L3) ? S3[8*(L3-1-i) +: 8] : 8'd0;
                3'd4:    str_char = (i < L4) ? S4[8*(L4-1-i) +: 8] : 8'd0;
                default: str_char = (i < L5) ? S5[8*(L5-1-i) +: 8] : 8'd0;
            endcase
        end
    endfunction

    function [7:0] hexc(input [3:0] n);
        hexc = (n < 4'd10) ? (8'd48 + n) : (8'd87 + n);   // '0'..'9', 'a'..'f'
    endfunction

    // ------------------------------------------------------------------
    // UART
    // ------------------------------------------------------------------
    wire [7:0] rx_data;
    wire       rx_ready;
    wire       rx_take;

    uart_rx #(.CLK_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk     (clk),
        .rst     (rst),
        .rx      (rx),
        .rx_read (rx_take),
        .rx_data (rx_data),
        .rx_done (),
        .rx_ready(rx_ready)
    );

    reg       tx_start;
    reg [7:0] tx_data;
    wire      tx_busy;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk     (clk),
        .rst     (rst),
        .tx_start(tx_start),
        .tx_data (tx_data),
        .tx      (tx),
        .tx_busy (tx_busy)
    );

    // tx_busy len 1 sau tx_start 1 chu ky -> chan them chu ky do
    wire tx_free = ~tx_busy & ~tx_start;

    // ------------------------------------------------------------------
    // Giai ma ky tu nhan duoc
    // ------------------------------------------------------------------
    wire is_dig = (rx_data >= "0") && (rx_data <= "9");
    wire is_lo  = (rx_data >= "a") && (rx_data <= "f");
    wire is_up  = (rx_data >= "A") && (rx_data <= "F");
    wire is_hex = is_dig | is_lo | is_up;
    wire [7:0] nib8 = is_dig ? (rx_data - 8'd48) :
                      is_lo  ? (rx_data - 8'd87) : (rx_data - 8'd55);
    wire [3:0] nib  = nib8[3:0];

    // ------------------------------------------------------------------
    // FSM
    // ------------------------------------------------------------------
    localparam ST_BOOT   = 4'd0,
               ST_STR    = 4'd1,   // in chuoi str_sel roi sang str_ret
               ST_PROMPT = 4'd2,   // "\r\nAAAA> "
               ST_IDLE   = 4'd3,   // cho ky tu
               ST_ECHO   = 4'd4,   // gui lai ky tu roi sang echo_ret
               ST_RST    = 4'd5,   // giu reset CPU vai chu ky
               ST_RUN    = 4'd6,   // CPU dang chay
               ST_DRAIN  = 4'd7,   // cho cac lenh truoc halt ghi xong
               ST_CYC    = 4'd8,   // in so chu ky
               ST_DUMP   = 4'd9,   // in 32 thanh ghi
               ST_TXWAIT = 4'd10;  // cho uart_mmio gui xong byte cuoi sau khi dung CPU

    reg [3:0]  state, str_ret, echo_ret;
    reg [2:0]  str_sel;
    reg [7:0]  seq;
    reg [7:0]  echo_ch;

    reg [IMEM_AW:0] waddr;         // so lenh da nap / dia chi word tiep theo (0..1024)
    wire            imem_full = waddr[IMEM_AW];
    reg [2:0]  cnt;                // so ky tu hex da go cua lenh hien tai
    reg [27:0] acc;                // 7 ky tu hex dau
    reg        partial;            // dang go do 1 lenh

    reg [31:0] cycles;
    reg [2:0]  wcnt;
    reg        stopped;
    reg        halt_r;
    reg [4:0]  r;

    // Khi CPU dang chay (ST_RST..ST_TXWAIT), loader xa bo rx_ready de khong giu ky tu cu
    wire rx_drain = (state == ST_RST || state == ST_RUN || state == ST_DRAIN || state == ST_TXWAIT);
    assign rx_take = rx_ready && (state == ST_IDLE || rx_drain);
    assign dbg_reg = r;
    assign running = (state == ST_RUN);
    assign n_words = waddr;

    // ---------- ky tu can gui o cac trang thai in ----------
    wire [15:0] addr16 = {{(13-IMEM_AW){1'b0}}, waddr, 2'b00};
    wire [4:0]  r_tens = (r >= 5'd30) ? 5'd3 : (r >= 5'd20) ? 5'd2 : (r >= 5'd10) ? 5'd1 : 5'd0;
    wire [4:0]  r_ones = r - r_tens * 5'd10;
    wire        eol    = (r[1:0] == 2'b11);          // het 1 dong 4 thanh ghi

    reg  [7:0]  pch;    // ky tu
    reg         plast;  // ky tu cuoi cua trang thai
    always @(*) begin
        pch   = 8'd0;
        plast = 1'b0;
        case (state)
            ST_PROMPT: begin
                case (seq[2:0])
                    3'd0: pch = 8'h0D;
                    3'd1: pch = 8'h0A;
                    3'd2: pch = hexc(addr16[15:12]);
                    3'd3: pch = hexc(addr16[11:8]);
                    3'd4: pch = hexc(addr16[7:4]);
                    3'd5: pch = hexc(addr16[3:0]);
                    3'd6: pch = ">";
                    default: pch = " ";
                endcase
                plast = (seq == 8'd7);
            end
            ST_CYC: begin
                case (seq[3:0])
                    4'd8:    pch = 8'h0D;
                    4'd9:    pch = 8'h0A;
                    default: pch = hexc(cycles[4*(7-seq[2:0]) +: 4]);
                endcase
                plast = (seq == 8'd9);
            end
            ST_DUMP: begin
                case (seq[3:0])
                    4'd0:  pch = "x";
                    4'd1:  pch = 8'd48 + r_tens;
                    4'd2:  pch = 8'd48 + r_ones;
                    4'd3:  pch = "=";
                    4'd12: pch = eol ? 8'h0D : " ";
                    4'd13: pch = eol ? 8'h0A : " ";
                    default: pch = hexc(dbg_data[4*(11-seq[3:0]) +: 4]);   // seq 4..11
                endcase
                plast = (seq == 8'd13);
            end
            default: ;
        endcase
    end

    always @(posedge clk) begin
        tx_start <= 1'b0;
        imem_we  <= 1'b0;
        halt_r   <= cpu_halt;

        if (rst) begin
            state   <= ST_BOOT;
            cpu_rst <= 1'b1;
            cpu_ce  <= 1'b1;
            waddr   <= 0;
            cnt     <= 3'd0;
            partial <= 1'b0;
            seq     <= 8'd0;
            r       <= 5'd0;
            cycles  <= 32'd0;
        end else begin
            case (state)
            // ------------------------------------------------------------
            ST_BOOT: begin
                str_sel <= 3'd0;
                str_ret <= ST_PROMPT;
                seq     <= 8'd0;
                state   <= ST_STR;
            end

            ST_STR: begin
                if (str_char(str_sel, seq) == 8'd0) begin
                    if (tx_free) begin
                        seq   <= 8'd0;
                        state <= str_ret;
                    end
                end else if (tx_free) begin
                    tx_data  <= str_char(str_sel, seq);
                    tx_start <= 1'b1;
                    seq      <= seq + 8'd1;
                end
            end

            ST_PROMPT, ST_CYC, ST_DUMP: begin
                if (tx_free) begin
                    tx_data  <= pch;
                    tx_start <= 1'b1;
                    if (!plast)
                        seq <= seq + 8'd1;
                    else begin
                        seq <= 8'd0;
                        case (state)
                            ST_PROMPT: state <= ST_IDLE;
                            ST_CYC: begin
                                r     <= 5'd0;
                                state <= ST_DUMP;
                            end
                            default: begin              // ST_DUMP
                                if (r == 5'd31) begin
                                    cpu_rst <= 1'b1;    // ve che do nap
                                    cpu_ce  <= 1'b1;
                                    state   <= ST_PROMPT;
                                end else
                                    r <= r + 5'd1;
                            end
                        endcase
                    end
                end
            end

            ST_ECHO: begin
                if (tx_free) begin
                    tx_data  <= echo_ch;
                    tx_start <= 1'b1;
                    seq      <= 8'd0;
                    state    <= echo_ret;
                end
            end

            // ------------------------------------------------------------
            ST_IDLE: begin
                if (rx_take) begin
                    echo_ch  <= rx_data;
                    echo_ret <= ST_IDLE;
                    if (is_hex) begin
                        state <= ST_ECHO;
                        if (cnt == 3'd7) begin                // du 8 ky tu -> ghi (neu chua day)
                            cnt     <= 3'd0;
                            partial <= 1'b0;
                            if (!imem_full) begin
                                imem_we    <= 1'b1;
                                imem_waddr <= waddr[IMEM_AW-1:0];
                                imem_wdata <= {acc, nib};
                                waddr      <= waddr + {{IMEM_AW{1'b0}}, 1'b1};
                            end else begin
                                str_sel  <= 3'd5;
                                str_ret  <= ST_IDLE;          // cho '\r' (neu co) in 1 dau nhac "1000> "
                                echo_ret <= ST_STR;
                            end
                        end else begin
                            acc     <= {acc[23:0], nib};
                            cnt     <= cnt + 3'd1;
                            partial <= 1'b1;
                        end
                    end else if (rx_data == "G" || rx_data == "g") begin
                        waddr    <= 0;                         // lan nap sau bat dau tu 0
                        cnt      <= 3'd0;
                        partial  <= 1'b0;
                        str_sel  <= 3'd1;
                        str_ret  <= ST_RST;
                        echo_ret <= ST_STR;
                        wcnt     <= 3'd0;
                        state    <= ST_ECHO;
                    end else if (rx_data == "R" || rx_data == "r") begin
                        waddr    <= 0;
                        cnt      <= 3'd0;
                        partial  <= 1'b0;
                        echo_ret <= ST_PROMPT;
                        state    <= ST_ECHO;
                    end else if (rx_data == 8'h0D) begin      // Enter
                        cnt     <= 3'd0;
                        partial <= 1'b0;
                        seq     <= 8'd0;
                        if (partial) begin
                            str_sel <= 3'd4;
                            str_ret <= ST_PROMPT;
                            state   <= ST_STR;
                        end else
                            state   <= ST_PROMPT;
                    end else if (rx_data == " " || rx_data == 8'h09) begin
                        state <= ST_ECHO;
                    end
                    // ky tu khac (vd '\n') bo qua
                end
            end

            // ------------------------------------------------------------
            ST_RST: begin                                 // CPU dang reset
                cpu_rst <= 1'b1;
                cpu_ce  <= 1'b1;
                wcnt    <= wcnt + 3'd1;
                if (wcnt == 3'd7) begin
                    cpu_rst <= 1'b0;
                    cycles  <= 32'd0;
                    state   <= ST_RUN;
                end
            end

            ST_RUN: begin
                cycles <= cycles + 32'd1;
                if (halt_r) begin
                    stopped <= 1'b0;
                    wcnt    <= 3'd0;
                    state   <= ST_DRAIN;
                end else if (stop_btn) begin               // nhan BTN1 -> dung thu cong
                    stopped <= 1'b1;
                    wcnt    <= 3'd0;
                    state   <= ST_DRAIN;
                end
            end

            ST_DRAIN: begin                               // 4 chu ky cho MEM/WB xong
                wcnt <= wcnt + 3'd1;
                if (wcnt == 3'd3) begin
                    cpu_ce  <= 1'b0;                      // dung clock CPU truoc khi cho TX
                    state   <= ST_TXWAIT;
                end
            end

            ST_TXWAIT: begin                              // cho uart_mmio phat xong byte cuoi
                if (!mmio_tx_busy) begin
                    str_sel <= stopped ? 3'd3 : 3'd2;
                    str_ret <= ST_CYC;
                    seq     <= 8'd0;
                    state   <= ST_STR;
                end
            end

            default: state <= ST_BOOT;
            endcase
        end
    end
endmodule

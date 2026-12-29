`timescale 1ns / 1ps
// ============================================================================
// tb_board_uart_full - Kiem thu toan dien top board RISCV_ArtyA7_uart (TC01..TC11)
//   TC01: Nap uart_demo qua UART, gui "ab1\r", kiem tra echo "AB1\r\n"
//   TC02: Gui ESC (0x1B), kiem tra "Bye!", HALT, x10=000013ba (5050)
//   TC03: Kiem tra khong sot ky tu 'G' cu trong uart_mmio khi chay chuong trinh
//   TC04: Kiem tra khung TX cuoi ngay truoc HALT (khong dung uart_flush)
//   TC05: Kiem tra khung TX dau ngay sau chuoi RUN...
//   TC06: Kiem tra dung CPU thu cong bang BTN1
//   TC07: Reset/nap lai va chay nhieu chuong trinh lien tiep
//   TC08: Chay o CLKS_PER_BIT=868 voi chuong trinh echo 23 lenh (truyen -Ptb_board_uart_full.BIT=868)
//   TC09: Kiem tra jal x1, 0 (rd != x0) KHONG kich hoat HALT
//   TC10: Nhan va giu BTN1 trong luc CPU dang phat UART (dung CPU ngay, khong cat byte TX)
//   TC11: Kiem tra ca loader va uart_mmio khong giu du lieu RX cu sau STOP & nap lai
// ============================================================================
module tb_board_uart_full;

    parameter BIT = 16;

    reg        clk = 1'b0;
    always #5 clk = ~clk;

    reg  [3:0] btn = 4'b0001;          // BTN0 = reset
    reg        rx  = 1'b1;
    wire       tx;
    wire [3:0] led;

    RISCV_ArtyA7_uart #(.CLKS_PER_BIT(BIT)) dut (
        .CLK100MHZ   (clk),
        .btn         (btn),
        .sw          (4'b0000),
        .led         (led),
        .led0_g      (), .led1_r(), .led2_g(), .led3_g(), .led3_b(),
        .uart_txd_in (rx),
        .uart_rxd_out(tx)
    );

    // ---------- Bo giai ma TX nghiem ngat ----------
    reg [7:0]  rx_buf [0:4095];
    integer    rx_len = 0;
    integer    frame_errors = 0;
    reg [7:0]  ch;
    reg        got_prompt = 1'b0;
    reg        echo = 1'b0;
    integer    b;

    initial forever begin
        @(negedge tx);
        repeat (BIT / 2) @(posedge clk);
        for (b = 0; b < 8; b = b + 1) begin
            repeat (BIT) @(posedge clk);
            ch[b] = tx;
        end
        repeat (BIT) @(posedge clk);
        if (!tx) begin
            $display("\n[LOI] Thieu bit stop tai byte #%0d (0x%02x)", rx_len, ch);
            frame_errors = frame_errors + 1;
        end
        if (rx_len < 4096) begin
            rx_buf[rx_len] = ch;
            rx_len = rx_len + 1;
        end
        if (echo) $write("%c", ch);
        if (ch == ">") got_prompt = 1'b1;
    end

    function integer buf_contains(input [8*32-1:0] pat, input integer plen);
        integer i, j, ok;
        begin
            buf_contains = 0;
            if (rx_len >= plen) begin
                for (i = 0; i <= rx_len - plen; i = i + 1) begin
                    ok = 1;
                    for (j = 0; j < plen; j = j + 1) begin
                        if (rx_buf[i + j] !== pat[8*(plen - 1 - j) +: 8]) ok = 0;
                    end
                    if (ok) buf_contains = 1;
                end
            end
        end
    endfunction

    // ---------- Gui UART ----------
    task send_byte(input [7:0] d);
        integer k;
        begin
            rx = 1'b0; repeat (BIT) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin rx = d[k]; repeat (BIT) @(posedge clk); end
            rx = 1'b1; repeat (BIT) @(posedge clk);
        end
    endtask

    function [7:0] hexc(input [3:0] n);
        hexc = (n < 10) ? ("0" + n) : ("a" + n - 10);
    endfunction

    task send_word(input [31:0] w);
        integer j;
        begin
            got_prompt = 1'b0;
            for (j = 7; j >= 0; j = j - 1) send_byte(hexc(w[j*4 +: 4]));
            send_byte(8'h0D);
            wait (got_prompt);
        end
    endtask

    task wait_prompt;
        begin
            got_prompt = 1'b0;
            wait (got_prompt);
        end
    endtask

    task wait_rx_bytes(input integer n);
        begin
            while (rx_len < n) @(posedge clk);
        end
    endtask

    reg [31:0]      prog [0:1023];
    reg [8*256-1:0] hex_file;
    integer         n, i, errors = 0;
    reg [31:0]      freeze_pc1, freeze_pc2;

    initial begin
        $display("=== tb_board_uart_full (CLKS_PER_BIT = %0d) ===", BIT);

        if (!$value$plusargs("HEX=%s", hex_file)) hex_file = "../tb/data/prog_uart_demo/imem_board.hex";
        for (i = 0; i < 1024; i = i + 1) prog[i] = 32'hxxxxxxxx;
        $readmemh(hex_file, prog);
        n = 0;
        while (n < 1024 && prog[n] !== 32'hxxxxxxxx) n = n + 1;

        repeat (5) @(posedge clk);
        btn = 4'b0000;
        wait_prompt;                                  // loi chao + "0000> "

        // ====================================================================
        // TC01, TC02, TC03 (+ TC08 khi BIT=868): echo qua top board
        // ====================================================================
        if (BIT < 100) begin
            $display("[TC01/02/03] Nap %0d lenh uart_demo qua UART...", n);
            got_prompt = 1'b0; send_byte("R"); wait (got_prompt);
            for (i = 0; i < n; i = i + 1) send_word(prog[i]);

            rx_len = 0;
            got_prompt = 1'b0;
            echo = 1'b1;
            send_byte("G");
            // Doi den khi uart_demo in xong dong "ESC de thoat.\r\n"
            while (!buf_contains("ESC de thoat.", 13)) @(posedge clk);
            repeat (50 * BIT) @(posedge clk);
            // TC03: Sau "ESC de thoat.\r\n" khong duoc co ky tu 'G' bi echo ra
            begin : blk_tc03
                integer snap;
                snap = rx_len;
                repeat (40 * BIT) @(posedge clk);
                if (rx_len != snap) begin
                    $display("\n[FAIL][TC03] Phat hien du lieu rac/G ton du (%0d byte)", rx_len - snap);
                    errors = errors + 1;
                end
            end

            // TC01: Gui "ab1\r", kiem tra "AB1\r\n"
            begin : blk_tc01
                integer before_echo;
                before_echo = rx_len;
                send_byte("a");
                send_byte("b");
                send_byte("1");
                send_byte(8'h0D);
                while (rx_len < before_echo + 5) @(posedge clk);
                if (rx_buf[before_echo]   !== "A" ||
                    rx_buf[before_echo+1] !== "B" ||
                    rx_buf[before_echo+2] !== "1" ||
                    rx_buf[before_echo+3] !== 8'h0D ||
                    rx_buf[before_echo+4] !== 8'h0A) begin
                    $display("\n[FAIL][TC01] Echo khong khop AB1\\r\\n");
                    errors = errors + 1;
                end
            end

            // TC02: Gui ESC (0x1B), kiem tra Bye!, HALT, x10=000013ba (5050)
            send_byte(8'h1B);
            wait (got_prompt);
            echo = 1'b0;
            if (!buf_contains("Bye!", 4) || !buf_contains("HALT", 4) || !buf_contains("x10=000013ba", 12)) begin
                $display("\n[FAIL][TC02] Thieu Bye!, HALT hoac x10=000013ba");
                errors = errors + 1;
            end
        end else begin
            $display("[TC01/02/03/08] Nap 23 lenh echo+ESC o toc do that BIT=%0d...", BIT);
            got_prompt = 1'b0; send_byte("R"); wait (got_prompt);
            send_word(32'h100002b7);                      // 0:  lui  x5, 0x10000
            send_word(32'h00001537);                      // 1:  lui  x10, 0x1
            send_word(32'h3ba50513);                      // 2:  addi x10, x10, 0x3ba (-> 0x13ba = 5050)
            send_word(32'h02100313);                      // 3:  addi x6, x0, '!'
            send_word(32'h0062a023);                      // 4:  sw   x6, 0(x5)
            send_word(32'h0042a383);                      // 5:  loop: lw x7, 4(x5)
            send_word(32'h0023f393);                      // 6:  andi x7, x7, 2
            send_word(32'hfe038ce3);                      // 7:  beq  x7, x0, -8  (-> loop)
            send_word(32'h0082a303);                      // 8:  lw   x6, 8(x5)
            send_word(32'h01b00393);                      // 9:  addi x7, x0, 0x1b
            send_word(32'h02730263);                      // 10: beq  x6, x7, +36 (-> done)
            send_word(32'h06100393);                      // 11: addi x7, x0, 0x61
            send_word(32'h00734463);                      // 12: blt  x6, x7, +8  (-> txw)
            send_word(32'hfe030313);                      // 13: addi x6, x6, -32
            send_word(32'h0042a383);                      // 14: txw: lw x7, 4(x5)
            send_word(32'h0013f393);                      // 15: andi x7, x7, 1
            send_word(32'hfe039ce3);                      // 16: bne  x7, x0, -8  (-> txw)
            send_word(32'h0062a023);                      // 17: sw   x6, 0(x5)
            send_word(32'hfcdff06f);                      // 18: jal  x0, -52     (-> loop)
            send_word(32'h0042a383);                      // 19: done: lw x7, 4(x5)
            send_word(32'h0013f393);                      // 20: andi x7, x7, 1
            send_word(32'hfe039ce3);                      // 21: bne  x7, x0, -8  (-> done)
            send_word(32'h0000006f);                      // 22: jal  x0, 0

            rx_len = 0;
            got_prompt = 1'b0;
            echo = 1'b1;
            send_byte("G");
            while (!buf_contains("RUN...!", 7)) @(posedge clk);
            // TC03: Sau RUN...! khong duoc co ky tu 'G' ton du bi echo ra
            begin : blk_tc03_fast
                integer snap;
                snap = rx_len;
                repeat (40 * BIT) @(posedge clk);
                if (rx_len != snap) begin
                    $display("\n[FAIL][TC03] Phat hien du lieu rac/G ton du (%0d byte)", rx_len - snap);
                    errors = errors + 1;
                end
            end

            // TC01: Gui "ab1", kiem tra echo "AB1"
            begin : blk_tc01_fast
                integer before_echo;
                before_echo = rx_len;
                send_byte("a");
                send_byte("b");
                send_byte("1");
                while (rx_len < before_echo + 3) @(posedge clk);
                if (rx_buf[before_echo]   !== "A" ||
                    rx_buf[before_echo+1] !== "B" ||
                    rx_buf[before_echo+2] !== "1") begin
                    $display("\n[FAIL][TC01] Echo khong khop AB1");
                    errors = errors + 1;
                end
            end

            // TC02: Gui ESC (0x1B), kiem tra HALT va x10=000013ba (5050)
            send_byte(8'h1B);
            wait (got_prompt);
            echo = 1'b0;
            if (!buf_contains("HALT", 4) || !buf_contains("x10=000013ba", 12)) begin
                $display("\n[FAIL][TC02] Thieu HALT hoac x10=000013ba");
                errors = errors + 1;
            end
        end

        // ====================================================================
        // TC04 & TC05: Ghi UART_TX ngay sau RUN... va HALT ngay khong flush
        // ====================================================================
        $display("\n[TC04/05] Kiem tra framing TX ngay sau RUN... va ngay truoc HALT...");
        got_prompt = 1'b0; send_byte("R"); wait (got_prompt);
        send_word(32'h100002b7);                      // lui  x5, 0x10000
        send_word(32'h05a00313);                      // addi x6, x0, 'Z'
        send_word(32'h0062a023);                      // sw   x6, 0(x5)
        send_word(32'h0000006f);                      // jal  x0, 0

        rx_len = 0;
        got_prompt = 1'b0;
        send_byte("G");
        wait (got_prompt);
        if (!buf_contains("RUN...Z", 7) || !buf_contains("Z\015\012HALT", 7)) begin
            $display("[FAIL][TC04/05] Chuoi RUN...Z\\r\\nHALT bi sai hoac chong khung");
            errors = errors + 1;
        end

        // ====================================================================
        // TC09: jal x1, 0 (rd != x0) KHONG duoc kich hoat HALT
        // ====================================================================
        $display("[TC09] Kiem tra jal x1, 0 khong kich hoat HALT...");
        got_prompt = 1'b0; send_byte("R"); wait (got_prompt);
        send_word(32'h000000ef);                      // jal x1, 0

        rx_len = 0;
        got_prompt = 1'b0;
        send_byte("G");
        while (!dut.running) @(posedge clk);
        repeat (40 * BIT) @(posedge clk);
        if (dut.cpu_halt !== 1'b0 || dut.running !== 1'b1) begin
            $display("[FAIL][TC09] jal x1, 0 bi nhan nham la HALT!");
            errors = errors + 1;
        end
        btn[1] = 1'b1; repeat (20) @(posedge clk); btn[1] = 1'b0;
        wait (got_prompt);
        if (!buf_contains("STOP", 4)) begin
            $display("[FAIL][TC09] Khong dung duoc bang BTN1");
            errors = errors + 1;
        end

        // ====================================================================
        // TC06 & TC10: Nhan va giu BTN1 trong luc CPU dang phat UART lien tuc
        // ====================================================================
        $display("[TC06/10] Kiem tra BTN1 giua luc CPU dang phat UART + giu nut lau...");
        got_prompt = 1'b0; send_byte("R"); wait (got_prompt);
        send_word(32'h100002b7);                      // 0: lui  x5, 0x10000
        send_word(32'h04100313);                      // 1: addi x6, x0, 'A'
        send_word(32'h0042a383);                      // 2: lw   x7, 4(x5)
        send_word(32'h0013f393);                      // 3: andi x7, x7, 1
        send_word(32'hfe039ce3);                      // 4: bne  x7, x0, -8  (-> 2)
        send_word(32'h0062a023);                      // 5: sw   x6, 0(x5)
        send_word(32'hff1ff06f);                      // 6: jal  x0, -16     (-> 2)

        rx_len = 0;
        got_prompt = 1'b0;
        send_byte("G");
        while (!dut.running) @(posedge clk);
        // Gui them ky tu nhieu vao RX trong luc CPU dang chay de kiem tra TC11
        send_byte("z");
        // Doi dung luc uart_mmio dang ban phat TX
        wait (dut.mmio_tx_busy == 1'b1);
        btn[1] = 1'b1;                                // nhan va giu BTN1 50 chu ky
        repeat (12) @(posedge clk);
        freeze_pc1 = dut.pc_out;                      // PC phai dong bang trong khi cho TX xong
        repeat (38) @(posedge clk);
        freeze_pc2 = dut.pc_out;
        btn[1] = 1'b0;
        if (freeze_pc1 !== freeze_pc2) begin
            $display("[FAIL][TC10] CPU khong dung clock ngay sau ST_DRAIN (PC %h -> %h)", freeze_pc1, freeze_pc2);
            errors = errors + 1;
        end
        wait (got_prompt);
        if (!buf_contains("STOP", 4)) begin
            $display("[FAIL][TC06/10] Khong thay STOP sau khi nhan BTN1");
            errors = errors + 1;
        end

        // ====================================================================
        // TC07 & TC11: Sau STOP & co ky tu nhieu 'z' o lan truoc, nap chuong
        // trinh moi va kiem tra UART_STATUS.RX_READY == 0 (khong du lieu cu)
        // ====================================================================
        $display("[TC07/11] Nap chuong trinh moi sau STOP, kiem tra khong giu RX cu...");
        got_prompt = 1'b0; send_byte("R"); wait (got_prompt);
        send_word(32'h100002b7);                      // lui  x5, 0x10000
        send_word(32'h0042a503);                      // lw   x10, 4(x5)  (UART_STATUS)
        send_word(32'h00257513);                      // andi x10, x10, 2 (RX_READY)
        send_word(32'h0000006f);                      // jal  x0, 0

        rx_len = 0;
        got_prompt = 1'b0;
        send_byte("G");
        wait (got_prompt);
        if (!buf_contains("HALT", 4) || !buf_contains("x10=00000000", 12)) begin
            $display("[FAIL][TC07/11] Con du lieu RX cu hoac nap lai sau STOP that bai");
            errors = errors + 1;
        end

        // Ket luan
        if (frame_errors != 0) begin
            $display("[FAIL] Co %0d loi framing/stop-bit UART!", frame_errors);
            errors = errors + frame_errors;
        end
        $display("------------------------------------------");
        if (errors == 0) $display(">>> TAT CA TEST PASS (TC01..TC11, BIT=%0d) <<<", BIT);
        else             $display(">>> CO %0d LOI <<<", errors);
        $finish;
    end

    initial begin
        #((64'd4_000_000) * BIT);
        $display("\n>>> TIMEOUT (BIT=%0d) <<<", BIT);
        $finish;
    end
endmodule

`ifndef XILINX_SIMULATOR
module BUFGCE (input I, input CE, output O);
    reg en = 1'b1;
    always @(I or CE) if (!I) en = CE;
    assign O = I & en;
endmodule
`endif

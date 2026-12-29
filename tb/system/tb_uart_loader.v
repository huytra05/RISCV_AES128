`timescale 1ns / 1ps
// ============================================================================
// tb_uart_loader - Mo phong RISCV_ArtyA7_uart nhu mot terminal
//   1. Nap chuong trinh tinh 1+2+...+10 (x2 = 55 = 0x37), go G, kiem tra dump
//   2. Nap chuong trinh lap vo han, go G, nhan BTN1 de dung, kiem tra STOP
//   Dung CLKS_PER_BIT nho de mo phong nhanh (tren board la 868)
// ============================================================================
module tb_uart_loader;

    localparam BIT = 16;

    reg        clk = 1'b0;
    always #5 clk = ~clk;

    reg  [3:0] btn = 4'b0001;          // BTN0 = reset
    reg        rx  = 1'b1;             // may tinh -> FPGA
    wire       tx;                     // FPGA -> may tinh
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

    // ---------- Giai ma TX, in ra nhu terminal ----------
    reg [7:0]    ch;
    reg [8*12-1:0] last12 = 0;         // 12 ky tu cuoi de do ket qua
    reg          got_prompt = 1'b0;
    reg          saw_x02 = 1'b0, saw_stop = 1'b0, saw_err = 1'b0;
    integer b;

    initial forever begin
        @(negedge tx);
        repeat (BIT / 2) @(posedge clk);
        for (b = 0; b < 8; b = b + 1) begin
            repeat (BIT) @(posedge clk);
            ch[b] = tx;
        end
        repeat (BIT) @(posedge clk);
        if (!tx) $display("\n[LOI] Thieu bit stop");
        $write("%c", ch);
        last12 = {last12[8*11-1:0], ch};
        if (ch == ">")                       got_prompt = 1'b1;
        if (last12 == "x02=00000037")        saw_x02  = 1'b1;
        if (last12[8*4-1:0] == "STOP")       saw_stop = 1'b1;
        if (last12[8*2-1:0] == "??")         saw_err  = 1'b1;
    end

    // ---------- Gui (may tinh -> FPGA) ----------
    task send_byte(input [7:0] d);
        integer k;
        begin
            rx = 1'b0; repeat (BIT) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                rx = d[k]; repeat (BIT) @(posedge clk);
            end
            rx = 1'b1; repeat (BIT) @(posedge clk);
        end
    endtask

    // gui 1 dong (toi da 16 ky tu) + Enter, doi dau nhac "> "
    task send_line(input [8*16-1:0] s);
        integer j, len;
        begin
            len = 0;
            for (j = 0; j < 16; j = j + 1) if (s[j*8 +: 8] != 0) len = j + 1;
            got_prompt = 1'b0;
            for (j = len - 1; j >= 0; j = j - 1) send_byte(s[j*8 +: 8]);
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

    integer errors = 0;

    initial begin
        repeat (5) @(posedge clk);
        btn = 4'b0000;
        wait_prompt;                                  // loi chao + "0000> "

        // ===== 1. Tong 1..10 =====
        send_line("00a00093");                        // addi x1, x0, 10
        send_line("00000113");                        // addi x2, x0, 0
        send_line("00110133");                        // loop: add x2, x2, x1
        send_line("fff08093");                        //       addi x1, x1, -1
        send_line("fe009ce3");                        //       bne  x1, x0, loop
        send_line("0000006f");                        // jal x0, 0  (dung)
        send_line("123");                             // thieu ky tu -> bao loi
        if (!saw_err) begin $display("\n[FAIL] khong bao loi lenh thieu ky tu"); errors = errors + 1; end

        got_prompt = 1'b0;
        send_byte("G");
        wait (got_prompt);                            // in xong 32 thanh ghi
        if (!saw_x02) begin $display("\n[FAIL] khong thay x02=00000037"); errors = errors + 1; end

        // ===== 2. Lap vo han, nhan BTN1 de dung (giu lau khong bi trigger 2 lan) =====
        send_line("00100093");                        // addi x1, x0, 1
        send_line("00108093");                        // loop: addi x1, x1, 1
        send_line("ffdff06f");                        //       jal  x0, loop
        send_byte("G");
        repeat (3000) @(posedge clk);
        got_prompt = 1'b0;
        btn[1] = 1'b1;                                // nhan BTN1 -> dung CPU
        repeat (40) @(posedge clk);
        btn[1] = 1'b0;
        wait (got_prompt);
        if (!saw_stop) begin $display("\n[FAIL] khong thay STOP"); errors = errors + 1; end

        $display("\n------------------------------------------");
        if (errors == 0) $display(">>> TAT CA TEST PASS <<<");
        else             $display(">>> CO %0d LOI <<<", errors);
        $finish;
    end

    initial begin
        #50_000_000;
        $display("\n>>> TIMEOUT <<<");
        $finish;
    end
endmodule

// Mo hinh BUFGCE cho mo phong ngoai Vivado (Icarus). Trong Vivado (xsim)
// da co san BUFGCE trong thu vien UNISIM nen bo qua doan nay.
`ifndef XILINX_SIMULATOR
module BUFGCE (input I, input CE, output O);
    reg en = 1'b1;
    always @(I or CE) if (!I) en = CE;     // chot CE khi clock thap -> khong glitch
    assign O = I & en;
endmodule
`endif

`timescale 1ns / 1ps
// ============================================================================
// tb_board_flow - Mo phong DUNG quy trinh test tren board Arty A7:
//   top RISCV_ArtyA7_uart, may tinh gui file hex qua UART giong sw/send_hex.ps1
//   (Enter -> R -> tung lenh 8 ky tu hex + Enter -> G), roi doc chu board gui ve.
//
//   +HEX=<imem_board.hex>   file nap (sinh boi elf2hex.py)
//   +PASS=<chuoi>           chuoi phai xuat hien tren terminal (mac dinh "TAT CA DUNG")
//   DMEM duoc lap rac 0xDEADBEEF truoc khi nap -> gia lap board con du lieu cu,
//   chung minh chuong trinh tu khoi tao DMEM (board chi nap duoc IMEM).
//   CLKS_PER_BIT nho (16) de mo phong nhanh; tren board la 868 (115200 baud).
// ============================================================================
module tb_board_flow;

    localparam BIT = 16;

    reg        clk = 1'b0;
    always #5 clk = ~clk;

    reg  [3:0] btn = 4'b0001;
    reg        rx  = 1'b1;
    wire       tx;

    RISCV_ArtyA7_uart #(.CLKS_PER_BIT(BIT)) dut (
        .CLK100MHZ   (clk),
        .btn         (btn),
        .sw          (4'b0000),
        .led         (),
        .led0_g      (), .led1_r(), .led2_g(), .led3_g(), .led3_b(),
        .uart_txd_in (rx),
        .uart_rxd_out(tx)
    );

    // ---------- Terminal: giai ma TX ----------
    reg [7:0]       ch;
    reg [8*16-1:0]  last = 0;
    reg [8*16-1:0]  pass_str;
    integer         pass_len;
    reg             got_prompt = 1'b0, saw_pass = 1'b0, saw_x31 = 1'b0, saw_err = 1'b0;
    reg             echo = 1'b0;            // chi in ra terminal sau khi go G
    integer b;

    initial forever begin
        @(negedge tx);
        repeat (BIT / 2) @(posedge clk);
        for (b = 0; b < 8; b = b + 1) begin
            repeat (BIT) @(posedge clk);
            ch[b] = tx;
        end
        repeat (BIT) @(posedge clk);
        if (echo) $write("%c", ch);
        last = {last[8*15-1:0], ch};
        if (ch == ">")                                     got_prompt = 1'b1;
        if (last[8*2-1:0] == "??")                         saw_err    = 1'b1;
        if (last[8*4-1:0] == "x31=")                       saw_x31    = 1'b1;
        if (pass_len > 0 && ((last ^ pass_str) & ((128'd1 << (8*pass_len)) - 1)) == 0)
            saw_pass = 1'b1;
    end

    // ---------- Gui ----------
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

    reg [31:0] prog [0:1023];
    reg [8*256-1:0] hex_file;
    integer n, i, j;

    initial begin
        if (!$value$plusargs("HEX=%s", hex_file)) $fatal(1, "thieu +HEX=<file>");
        if (!$value$plusargs("PASS=%s", pass_str)) pass_str = "TAT CA DUNG";
        pass_len = 0;
        for (j = 0; j < 16; j = j + 1) if (pass_str[j*8 +: 8] != 0) pass_len = j + 1;
        for (i = 0; i < 1024; i = i + 1) prog[i] = 32'hxxxxxxxx;
        $readmemh(hex_file, prog);
        n = 0;
        while (n < 1024 && prog[n] !== 32'hxxxxxxxx) n = n + 1;

        // board con du lieu cu trong DMEM
        for (i = 0; i < 1024; i = i + 1) dut.cpu.Data_memory.Dmemory[i] = 32'hDEADBEEF;

        repeat (5) @(posedge clk);
        btn = 4'b0000;
        got_prompt = 0; wait (got_prompt);                 // loi chao + "0000> "

        // giong send_hex.ps1: Enter, R, tung lenh, G
        got_prompt = 0; send_byte(8'h0D); wait (got_prompt);
        got_prompt = 0; send_byte("R");   wait (got_prompt);
        $display("Nap %0d lenh tu %0s qua UART ...", n, hex_file);
        for (i = 0; i < n; i = i + 1) begin
            got_prompt = 0;
            for (j = 7; j >= 0; j = j - 1) send_byte(hexc(prog[i][j*4 +: 4]));
            send_byte(8'h0D);
            wait (got_prompt);
        end
        $display("Da nap xong. Go G:\n---------------- TERMINAL ----------------");
        echo = 1;
        send_byte("G");
        wait (saw_x31);
        got_prompt = 0; wait (got_prompt);
        echo = 0;
        $display("\n------------------------------------------");
        if (!saw_err && saw_pass) $display(">>> TAT CA TEST PASS <<<  (thay \"%0s\")", pass_str);
        else $display(">>> CO LOI <<<  err=%0d  thay \"%0s\"=%0d", saw_err, pass_str, saw_pass);
        $finish;
    end

    initial begin
        #2_000_000_000;
        $display("\n>>> TIMEOUT <<<");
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

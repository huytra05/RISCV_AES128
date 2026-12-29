`timescale 1ns / 1ps
// ============================================================================
// tb_imem_overflow - Kiem thu chan tran IMEM (1024 tu) tren RISCV_ArtyA7_uart:
//   1. Nap 1023 tu -> n_words = 1023, dau nhac "0ffc> "
//   2. Nap tu thu 1024 -> n_words = 1024, dau nhac "1000> "
//   3. Nap tu thu 1025 -> in "?? FULL", dau nhac van "1000> ", IMEM[0] khong bi ghi de
//   4. Go G -> CPU chay tron 1024 lenh, dung tai tu cuoi, dump dung x01=0000000a
//   5. Nap lai toi day -> go R -> ve "0000> " (n_words=0), cho phep nap lai tu 0
// ============================================================================
module tb_imem_overflow;

    localparam BIT = 8;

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

    reg [7:0]      ch;
    reg [8*6-1:0]  last6  = 0;
    reg [8*7-1:0]  last7  = 0;
    reg [8*12-1:0] last12 = 0;
    reg [8*6-1:0]  last_prompt = 0;
    reg            got_prompt = 1'b0;
    reg            saw_full = 1'b0, saw_x01 = 1'b0;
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
        last6  = {last6[8*5-1:0], ch};
        last7  = {last7[8*6-1:0], ch};
        last12 = {last12[8*11-1:0], ch};
        if (last7  == "?? FULL")      saw_full = 1'b1;
        if (last12 == "x01=0000000a") saw_x01  = 1'b1;
        if (last6[15:0] == "> ") begin
            last_prompt = last6;
            got_prompt  = 1'b1;
        end
    end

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

    function [7:0] hexc(input [3:0] n);
        hexc = (n < 4'd10) ? (8'd48 + n) : (8'd87 + n);
    endfunction

    task send_word_cr(input [31:0] w);
        integer i;
        begin
            got_prompt = 1'b0;
            for (i = 7; i >= 0; i = i - 1)
                send_byte(hexc(w[4*i +: 4]));
            send_byte(8'h0D);
            wait (got_prompt);
        end
    endtask

    integer idx, errors = 0;

    initial begin
        $display("=== tb_imem_overflow ===");
        repeat (5) @(posedge clk);
        got_prompt = 1'b0;
        btn = 4'b0000;
        wait (got_prompt);
        if (last_prompt !== "0000> ") begin
            $display("  [FAIL] Prompt ban dau = '%0s', mong doi '0000> '", last_prompt);
            errors = errors + 1;
        end

        // 1. Nap 1023 tu: IMEM[0] = addi x1, x0, 10; IMEM[1..1022] = NOP
        send_word_cr(32'h00a00093);
        for (idx = 1; idx < 1023; idx = idx + 1)
            send_word_cr(32'h00000013);

        if (dut.n_words !== 11'd1023 || last_prompt !== "0ffc> ") begin
            $display("  [FAIL] Sau 1023 tu: n_words=%0d prompt='%0s'", dut.n_words, last_prompt);
            errors = errors + 1;
        end else begin
            $display("  PASS  1023 tu -> n_words=1023, prompt='0ffc> '");
        end

        // 2. Nap tu thu 1024: jal x0, 0
        send_word_cr(32'h0000006f);
        if (dut.n_words !== 11'd1024 || last_prompt !== "1000> ") begin
            $display("  [FAIL] Sau 1024 tu: n_words=%0d prompt='%0s'", dut.n_words, last_prompt);
            errors = errors + 1;
        end else begin
            $display("  PASS  1024 tu -> n_words=1024, prompt='1000> '");
        end

        // 3. Nap tu thu 1025: phai bao "?? FULL", giu "1000> ", khong ghi de IMEM[0]
        saw_full = 1'b0;
        send_word_cr(32'hdeadbeef);
        if (!saw_full || dut.n_words !== 11'd1024 || last_prompt !== "1000> " ||
            dut.cpu.Instruction_Mem.Memory[0] !== 32'h00a00093 ||
            dut.cpu.Instruction_Mem.Memory[1023] !== 32'h0000006f) begin
            $display("  [FAIL] Khi tran 1025 tu: full=%b n_words=%0d prompt='%0s' mem0=%h mem1023=%h",
                     saw_full, dut.n_words, last_prompt,
                     dut.cpu.Instruction_Mem.Memory[0], dut.cpu.Instruction_Mem.Memory[1023]);
            errors = errors + 1;
        end else begin
            $display("  PASS  Tu 1025 -> '?? FULL', prompt='1000> ', IMEM khong bi ghi de");
        end

        // 4. Chay chuong trinh 1024 lenh -> kiem tra x01=0000000a
        saw_x01    = 1'b0;
        got_prompt = 1'b0;
        send_byte("G");
        wait (got_prompt);
        if (!saw_x01 || last_prompt !== "0000> ") begin
            $display("  [FAIL] Chay 1024 lenh: saw_x01=%b prompt='%0s'", saw_x01, last_prompt);
            errors = errors + 1;
        end else begin
            $display("  PASS  Chay tron 1024 lenh, x01=0000000a");
        end

        // 5. Nap lai den day roi bam R -> quay ve 0000> va cho nap moi
        for (idx = 0; idx < 1024; idx = idx + 1)
            send_word_cr(32'h00000013);
        if (last_prompt !== "1000> ") begin
            $display("  [FAIL] Nap lai lan 2 khong dat '1000> ' (%0s)", last_prompt);
            errors = errors + 1;
        end

        got_prompt = 1'b0;
        send_byte("R");
        wait (got_prompt);
        if (dut.n_words !== 11'd0 || last_prompt !== "0000> ") begin
            $display("  [FAIL] Sau R: n_words=%0d prompt='%0s'", dut.n_words, last_prompt);
            errors = errors + 1;
        end

        send_word_cr(32'h00500093);
        if (dut.n_words !== 11'd1 || last_prompt !== "0004> " ||
            dut.cpu.Instruction_Mem.Memory[0] !== 32'h00500093) begin
            $display("  [FAIL] Nap moi sau R that bai: n_words=%0d prompt='%0s' mem0=%h",
                     dut.n_words, last_prompt, dut.cpu.Instruction_Mem.Memory[0]);
            errors = errors + 1;
        end else begin
            $display("  PASS  R khi day -> '0000> ', cho phep nap lai tu dia chi 0");
        end

        $display("------------------------------------------");
        if (errors == 0) $display(">>> TAT CA TEST PASS <<<");
        else             $display(">>> CO %0d TEST FAIL <<<", errors);
        $finish;
    end

    initial begin
        #150_000_000;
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

`timescale 1ns / 1ps
// ============================================================================
// tb_uart_pipeline - Mo phong RISCV_PIPELINE + uart_mmio chay chuong trinh C
//   - Nap sw/build/imem.hex, dmem.hex (bien dich bang: sw/run_c.ps1 <file.c> -NoSim)
//   - Giai ma duong TX -> in ra man hinh nhu terminal
//   - Gui chuoi "+SEND=<chuoi>" vao duong RX (mac dinh "ab1\r" + ESC)
//   - Dung CLKS_PER_BIT nho de mo phong nhanh (tren board la 868)
// ============================================================================
module tb_uart_pipeline;

    localparam BIT        = 16;           // so chu ky clock / bit UART (mo phong)
    localparam MAX_CYCLES = 2_000_000;
    localparam TOHOST     = 32'h00001000;

    reg  clk = 1'b0, reset = 1'b1;
    always #5 clk = ~clk;

    wire [31:0] pc_out, wb_data;
    wire        wb_en, io_wr, io_rd;
    wire [31:0] io_addr, io_wdata, io_rdata;
    wire        tx;
    reg         rx = 1'b1;

    RISCV_PIPELINE_SOC dut (
        .clk(clk), .reset(reset),
        .pc_out(pc_out), .wb_data(wb_data), .wb_en(wb_en),
        .io_wr(io_wr), .io_rd(io_rd), .io_addr(io_addr),
        .io_wdata(io_wdata), .io_rdata(io_rdata),
        .imem_we(1'b0), .imem_waddr(10'd0), .imem_wdata(32'd0),
        .dbg_reg(5'd0), .dbg_data(), .halt()
    );

    uart_mmio #(.CLKS_PER_BIT(BIT)) uart (
        .clk(clk), .cpu_clk(clk), .rst(reset), .rx_clear(1'b0),
        .io_wr(io_wr), .io_rd(io_rd), .io_addr(io_addr),
        .io_wdata(io_wdata), .io_rdata(io_rdata),
        .rx(rx), .tx(tx), .tx_busy_out()
    );

    // ---------- Nap chuong trinh ----------
    reg [8*256-1:0] imem_file, dmem_file;
    reg [8*64-1:0]  send_str;
    integer i;
    initial begin
        if (!$value$plusargs("IMEM=%s", imem_file)) imem_file = "../tb/data/prog_uart_demo/imem.hex";
        if (!$value$plusargs("DMEM=%s", dmem_file)) dmem_file = "../tb/data/prog_uart_demo/dmem.hex";
        #1;
        for (i = 0; i < 1024; i = i + 1)
            dut.Instruction_Mem.Memory[i] = 32'h00000013;
        $readmemh(imem_file, dut.Instruction_Mem.Memory);
        $readmemh(dmem_file, dut.Data_memory.Dmemory);
    end

    // ---------- Giai ma TX (FPGA -> may tinh) ----------
    integer n_rx_chars = 0;
    integer tx_idle    = 0;         // so chu ky lien tiep duong TX dung yen
    reg [7:0] ch;
    integer b;
    always @(posedge clk) tx_idle <= tx ? tx_idle + 1 : 0;

    initial begin
        forever begin
            @(negedge tx);
            repeat (BIT / 2) @(posedge clk);          // giua bit start
            for (b = 0; b < 8; b = b + 1) begin
                repeat (BIT) @(posedge clk);
                ch[b] = tx;
            end
            repeat (BIT) @(posedge clk);              // bit stop
            if (!tx) $display("\n[LOI] Thieu bit stop");
            $write("%c", ch);
            n_rx_chars = n_rx_chars + 1;
        end
    end

    // ---------- Gui RX (may tinh -> FPGA) ----------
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

    task wait_tx_quiet;            // doi CPU gui xong (TX dung yen ~1000 bit,
        begin                      // du lau de CPU tinh xong phep chia khi in so)
            @(posedge clk);
            wait (tx_idle > 1000 * BIT);
        end
    endtask

    // ---------- Theo doi ket qua ----------
    integer cycles = 0;
    reg     done   = 1'b0;
    reg [31:0] result;
    always @(posedge clk) if (!reset) begin
        cycles <= cycles + 1;
        if (dut.mem_mem_write && dut.mem_result == TOHOST)                         result <= dut.mem_store_data;
        if (dut.mem_mem_write && dut.mem_result == TOHOST + 4 && dut.mem_store_data == 1) done <= 1'b1;
    end

    // ---------- Kich ban ----------
    integer len, j;
    initial begin
        if (!$value$plusargs("SEND=%s", send_str)) send_str = "ab1";
        len = 0;
        for (j = 0; j < 64; j = j + 1) if (send_str[j*8 +: 8] != 0) len = j + 1;

        repeat (3) @(posedge clk);
        @(negedge clk) reset = 1'b0;
        $display("---------------- TERMINAL ----------------");

        wait_tx_quiet;                               // doi loi chao
        for (j = len - 1; j >= 0; j = j - 1) begin   // gui tung ky tu
            send_byte(send_str[j*8 +: 8]);
            wait_tx_quiet;
        end
        send_byte(8'h0D); wait_tx_quiet;             // Enter
        send_byte(8'h1B);                            // ESC

        wait (done || cycles >= MAX_CYCLES);
        wait_tx_quiet;
        $display("------------------------------------------");
        if (!done) $display(">>> TIMEOUT sau %0d chu ky (PC = %h) <<<", cycles, pc_out);
        else       $display("main() tra ve %0d, %0d ky tu nhan qua TX, %0d chu ky\n>>> XONG <<<",
                            result, n_rx_chars, cycles);
        $finish;
    end

    initial begin
        #(MAX_CYCLES * 10 + 100000);
        $display("\n>>> TIMEOUT (tong) <<<");
        $finish;
    end
endmodule

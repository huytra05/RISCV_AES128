`timescale 1ns / 1ps
// ============================================================================
// tb_aes_bench - Do chu ky thuc thi AES-128 ECB: Phan mem (C) vs Phan cung (MMIO)
//   Theo doi moc ghi vao tohost[2] (0x00001008) de tach chinh xac:
//     - Khoi tao khoa (SW KeyExpand vs HW aes_hw_init)
//     - 1 khoi, 16 khoi, 64 khoi (tinh day du chi phi truyen/doc MMIO)
//     - Thoi gian loi HW (START -> DONE) de tinh chi phi giao tiep MMIO
// ============================================================================
module tb_aes_bench;

    localparam MAX_CYCLES = 2_000_000;
    localparam TOHOST     = 32'h00001000;
    localparam MARK_ADDR  = 32'h00001008;
    localparam AES        = 32'h10010000;

    reg  clk = 1'b0, reset = 1'b1;
    always #5 clk = ~clk;

    wire [31:0] pc_out, wb_data;
    wire        wb_en, io_wr, io_rd;
    wire [31:0] io_addr, io_wdata, io_rdata;
    wire        tx;

    RISCV_PIPELINE_SOC dut (
        .clk(clk), .reset(reset),
        .pc_out(pc_out), .wb_data(wb_data), .wb_en(wb_en),
        .io_wr(io_wr), .io_rd(io_rd), .io_addr(io_addr),
        .io_wdata(io_wdata), .io_rdata(io_rdata),
        .imem_we(1'b0), .imem_waddr(10'd0), .imem_wdata(32'd0),
        .dbg_reg(5'd0), .dbg_data(), .halt()
    );

    io_bus #(.CLKS_PER_BIT(16)) bus (
        .clk(clk), .cpu_clk(clk), .rst(reset), .cpu_rst(reset),
        .io_wr(io_wr), .io_rd(io_rd), .io_addr(io_addr),
        .io_wdata(io_wdata), .io_rdata(io_rdata),
        .rx(1'b1), .tx(tx), .uart_tx_busy()
    );

    reg [8*256-1:0] imem_file, dmem_file;
    integer i;
    initial begin
        if (!$value$plusargs("IMEM=%s", imem_file)) imem_file = "../tb/data/prog_aes_bench/imem.hex";
        if (!$value$plusargs("DMEM=%s", dmem_file)) dmem_file = "../tb/data/prog_aes_bench/dmem.hex";
        #1;
        for (i = 0; i < 1024; i = i + 1)
            dut.Instruction_Mem.Memory[i] = 32'h00000013;
        $readmemh(imem_file, dut.Instruction_Mem.Memory);
        $readmemh(dmem_file, dut.Data_memory.Dmemory);
    end

    integer cycles = 0;
    reg     done   = 1'b0;
    reg [31:0] result;

    integer mark_cyc [0:16];
    integer t_start = 0, hw_core_cyc = 0, sum_core = 0, n_core = 0;
    reg     hw_run = 1'b0;

    always @(posedge clk) if (!reset) begin
        cycles <= cycles + 1;
        if (dut.mem_mem_write && dut.mem_result == TOHOST)                                result <= dut.mem_store_data;
        if (dut.mem_mem_write && dut.mem_result == TOHOST + 4 && dut.mem_store_data == 1) done   <= 1'b1;
        if (dut.mem_mem_write && dut.mem_result == MARK_ADDR && dut.mem_store_data <= 16)
            mark_cyc[dut.mem_store_data] <= cycles;

        if (io_wr && io_addr == AES + 32'h40 && io_wdata[2]) begin
            t_start <= cycles; hw_run <= 1'b1;
        end
        if (hw_run && bus.u_aes.out_valid) begin
            hw_core_cyc <= (cycles - t_start) + 1;   // Dem ca T0 va T13: 14 moc lay mau, khoang cach 13 chu ky
            sum_core    <= sum_core + (cycles - t_start) + 1;
            n_core      <= n_core + 1;
            hw_run      <= 1'b0;
        end
    end

    integer sw_key, hw_key, sw_1, hw_1, sw_16, hw_16, sw_64, hw_64;
    integer mmio_1, core_avg;

    initial begin
        for (i = 0; i <= 16; i = i + 1) mark_cyc[i] = 0;
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 1'b0;

        wait (done || cycles >= MAX_CYCLES);
        @(posedge clk);

        if (!done) begin
            $display(">>> TIMEOUT sau %0d chu ky (PC = %h) <<<", cycles, pc_out);
        end else begin
            sw_key = mark_cyc[2]  - mark_cyc[1];
            hw_key = mark_cyc[4]  - mark_cyc[3];
            sw_1   = mark_cyc[6]  - mark_cyc[5];
            hw_1   = mark_cyc[8]  - mark_cyc[7];
            sw_16  = mark_cyc[10] - mark_cyc[9];
            hw_16  = mark_cyc[12] - mark_cyc[11];
            sw_64  = mark_cyc[14] - mark_cyc[13];
            hw_64  = mark_cyc[16] - mark_cyc[15];
            core_avg = (n_core > 0) ? (sum_core / n_core) : 0;
            mmio_1   = hw_1 - core_avg;

            $display("=== BENCHMARK AES-128 ECB (100 MHz, cung CPU RV32I) ===");
            $display("  main() tra ve : %0d (1 = SW & HW khop hoan toan)", result);
            $display("  Khoi tao khoa : SW = %0d cyc | HW = %0d cyc | Speedup = %0.2fx",
                     sw_key, hw_key, (hw_key > 0) ? (1.0 * sw_key / hw_key) : 0.0);
            $display("  1 khoi        : SW = %0d cyc (%0.2f us) | HW = %0d cyc (%0.2f us) | Speedup = %0.2fx",
                     sw_1, sw_1 * 0.01, hw_1, hw_1 * 0.01, (hw_1 > 0) ? (1.0 * sw_1 / hw_1) : 0.0);
            $display("  16 khoi       : SW = %0d cyc (%0.2f us) | HW = %0d cyc (%0.2f us) | Speedup = %0.2fx",
                     sw_16, sw_16 * 0.01, hw_16, hw_16 * 0.01, (hw_16 > 0) ? (1.0 * sw_16 / hw_16) : 0.0);
            $display("  64 khoi       : SW = %0d cyc (%0.2f us) | HW = %0d cyc (%0.2f us) | Speedup = %0.2fx",
                     sw_64, sw_64 * 0.01, hw_64, hw_64 * 0.01, (hw_64 > 0) ? (1.0 * sw_64 / hw_64) : 0.0);
            $display("  Loi HW (START->DONE): %0d cyc/khoi | Chi phi giao tiep MMIO (1 khoi): ~%0d cyc",
                     core_avg, mmio_1);
            $display("  Thong luong 64 khoi (1024 B @ 100 MHz): SW = %0.2f KB/s | HW = %0.2f KB/s",
                     (1024.0 * 100_000.0) / sw_64, (1024.0 * 100_000.0) / hw_64);
            if (result == 1) $display(">>> TAT CA TEST PASS <<<");
            else             $display("[LOI] Ket qua khop du lieu sai (result=%0d)", result);
        end
        $finish;
    end
endmodule

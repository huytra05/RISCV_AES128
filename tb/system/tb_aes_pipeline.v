`timescale 1ns / 1ps
// ============================================================================
// tb_aes_pipeline - Mo phong RISCV_PIPELINE + io_bus (UART + bo tang toc AES)
//   - Nap +IMEM=<imem.hex> +DMEM=<dmem.hex> (mac dinh sw/build/), +EXPECT=<so>
//   - In duong TX ra man hinh nhu terminal
//   - Do so chu ky moi khoi AES:
//       phan cung : tu lenh ghi CTRL.START den khi DONE = 1
//       ca ham    : tu lenh ghi DIN0 den lenh doc DOUT3 (aes_hw_block)
//   - Ket luan "TAT CA TEST PASS" neu main() tra ve dung EXPECT
// ============================================================================
module tb_aes_pipeline;

    localparam BIT        = 8;            // so chu ky clock / bit UART (mo phong)
    localparam MAX_CYCLES = 3_000_000;
    localparam TOHOST     = 32'h00001000;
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

    io_bus #(.CLKS_PER_BIT(BIT)) bus (
        .clk(clk), .cpu_clk(clk), .rst(reset), .cpu_rst(reset),
        .io_wr(io_wr), .io_rd(io_rd), .io_addr(io_addr),
        .io_wdata(io_wdata), .io_rdata(io_rdata),
        .rx(1'b1), .tx(tx), .uart_tx_busy()
    );

    // ---------- Nap chuong trinh ----------
    reg [8*256-1:0] imem_file, dmem_file;
    integer expect_val;
    integer i;
    initial begin
        if (!$value$plusargs("IMEM=%s", imem_file)) imem_file = "../tb/data/prog_aes_hw_test/imem.hex";
        if (!$value$plusargs("DMEM=%s", dmem_file)) dmem_file = "../tb/data/prog_aes_hw_test/dmem.hex";
        if (!$value$plusargs("EXPECT=%d", expect_val)) expect_val = 1;
        #1;
        for (i = 0; i < 1024; i = i + 1)
            dut.Instruction_Mem.Memory[i] = 32'h00000013;
        $readmemh(imem_file, dut.Instruction_Mem.Memory);
        $readmemh(dmem_file, dut.Data_memory.Dmemory);
    end

    // ---------- Giai ma TX ----------
    reg [7:0] ch;
    integer b;
    initial begin
        forever begin
            @(negedge tx);
            repeat (BIT / 2) @(posedge clk);
            for (b = 0; b < 8; b = b + 1) begin
                repeat (BIT) @(posedge clk);
                ch[b] = tx;
            end
            repeat (BIT) @(posedge clk);
            if (!tx) $display("\n[LOI] Thieu bit stop");
            $write("%c", ch);
        end
    end

    integer tx_idle = 0;
    always @(posedge clk) tx_idle <= tx ? tx_idle + 1 : 0;

    // ---------- Theo doi ket qua + do chu ky AES ----------
    integer cycles = 0;
    reg     done   = 1'b0;
    reg [31:0] result;

    integer t_din = 0, t_start = 0, hw_cyc = 0, n_blk = 0;
    integer sum_hw = 0, sum_call = 0, min_call = 1 << 30, max_call = 0;
    reg     hw_run = 1'b0;

    always @(posedge clk) if (!reset) begin
        cycles <= cycles + 1;
        if (dut.mem_mem_write && dut.mem_result == TOHOST)                                result <= dut.mem_store_data;
        if (dut.mem_mem_write && dut.mem_result == TOHOST + 4 && dut.mem_store_data == 1) done   <= 1'b1;

        if (io_wr && io_addr == AES + 32'h20) t_din <= cycles;            // ghi DIN0
        if (io_wr && io_addr == AES + 32'h40 && io_wdata[2]) begin       // START
            t_start <= cycles; hw_run <= 1'b1;
        end
        if (hw_run && bus.u_aes.done) begin                              // DONE
            hw_cyc <= cycles - t_start; hw_run <= 1'b0;
        end
        if (io_rd && io_addr == AES + 32'h3C) begin                      // doc DOUT3
            n_blk    <= n_blk + 1;
            sum_hw   <= sum_hw + hw_cyc;
            sum_call <= sum_call + (cycles - t_din);
            if (cycles - t_din < min_call) min_call <= cycles - t_din;
            if (cycles - t_din > max_call) max_call <= cycles - t_din;
        end
    end

    // ---------- Kich ban ----------
    initial begin
        repeat (3) @(posedge clk);
        @(negedge clk) reset = 1'b0;
        $display("---------------- TERMINAL ----------------");
        wait (done || cycles >= MAX_CYCLES);
        @(posedge clk);
        wait (tx_idle > 20 * BIT);
        $display("------------------------------------------");
        if (!done) begin
            $display(">>> TIMEOUT sau %0d chu ky (PC = %h) <<<", cycles, pc_out);
        end else begin
            $display("  main() tra ve : %0d", result);
            $display("  Mong doi      : %0d", expect_val);
            $display("  So chu ky     : %0d", cycles);
            if (n_blk > 0) begin
                $display("  Khoi AES      : %0d khoi", n_blk);
                $display("    phan cung   : %0d chu ky/khoi (START -> DONE, trung binh)", sum_hw / n_blk);
                $display("    ham C       : %0d chu ky/khoi (ghi DIN0 -> doc DOUT3, %0d..%0d)",
                         sum_call / n_blk, min_call, max_call);
            end
            if (result == expect_val) $display("\n>>> TAT CA TEST PASS <<<");
            else                      $display("\n[LOI] Ket qua sai");
        end
        $finish;
    end
endmodule

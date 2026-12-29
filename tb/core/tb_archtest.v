`timescale 1ns / 1ps
// ============================================================================
// tb_archtest - Chay 1 test riscv-arch-test tren RISCV_PIPELINE, in chu ky (signature)
//
//   +IMEM=<imem.hex> +DMEM=<dmem.hex>   (elf2hex.py ... 0x200000 0x200000)
//   +TOHOST=<hex>  +SIG_BEGIN=<hex>  +SIG_END=<hex>   (dia chi tu riscv-none-elf-nm)
//   +SIG=<file>    : ghi chu ky, 1 word hex / dong (giong Spike +signature-granularity=4)
//   Bo nho mo rong: IMEM 2 MB (0x000000), DMEM 64 KB (0x200000)
// ============================================================================
module tb_archtest;

    localparam IAW        = 19;               // 512K word = 2 MB  (IMEM)
    localparam DAW        = 14;               // 16K word  = 64 KB (DMEM)
    localparam MAX_CYCLES = 5_000_000;

    reg clk = 1'b0, reset = 1'b1;
    always #5 clk = ~clk;

    wire [31:0] pc_out, wb_data;
    wire        wb_en;

    RISCV_PIPELINE #(.MEM_FILE(""), .DMEM_FILE(""), .IMEM_AW(IAW), .DMEM_AW(DAW)) dut (
        .clk(clk), .reset(reset),
        .pc_out(pc_out), .wb_data(wb_data), .wb_en(wb_en)
    );

    reg [8*512-1:0] imem_file, dmem_file, sig_file;
    reg [31:0] tohost, sig_begin, sig_end;
    integer i, fd, cycles = 0;
    reg done = 1'b0;

    initial begin
        if (!$value$plusargs("IMEM=%s", imem_file))      $fatal(1, "thieu +IMEM");
        if (!$value$plusargs("DMEM=%s", dmem_file))      $fatal(1, "thieu +DMEM");
        if (!$value$plusargs("SIG=%s", sig_file))        $fatal(1, "thieu +SIG");
        if (!$value$plusargs("TOHOST=%h", tohost))       $fatal(1, "thieu +TOHOST");
        if (!$value$plusargs("SIG_BEGIN=%h", sig_begin)) $fatal(1, "thieu +SIG_BEGIN");
        if (!$value$plusargs("SIG_END=%h", sig_end))     $fatal(1, "thieu +SIG_END");
        #1;
        for (i = 0; i < (1 << IAW); i = i + 1) dut.u_core.Instruction_Mem.Memory[i] = 32'h00000013;
        for (i = 0; i < (1 << DAW); i = i + 1) dut.u_core.Data_memory.Dmemory[i]    = 32'h0;
        $readmemh(imem_file, dut.u_core.Instruction_Mem.Memory);
        $readmemh(dmem_file, dut.u_core.Data_memory.Dmemory);
        repeat (2) @(posedge clk);
        @(negedge clk) reset = 1'b0;
    end

    always @(posedge clk) if (!reset && !done) begin
        cycles <= cycles + 1;
        if (dut.u_core.mem_mem_write && dut.u_core.mem_result == tohost && dut.u_core.mem_store_data == 32'd1)
            done <= 1'b1;
        if (cycles >= MAX_CYCLES) begin
            $display("[LOI] TIMEOUT sau %0d chu ky, PC = %h", cycles, pc_out);
            $finish;
        end
    end

    initial begin
        wait (done);
        repeat (5) @(posedge clk);                 // cac store truoc do da ghi xong
        fd = $fopen(sig_file, "w");
        for (i = sig_begin; i < sig_end; i = i + 4)
            $fdisplay(fd, "%h", dut.u_core.Data_memory.Dmemory[(i >> 2) & ((1 << DAW) - 1)]);
        $fclose(fd);
        $display("XONG sau %0d chu ky, chu ky %0d word", cycles, (sig_end - sig_begin) / 4);
        $finish;
    end
endmodule

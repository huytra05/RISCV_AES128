`timescale 1ns / 1ps
// ============================================================================
// tb_cosim - Chay chuong trinh tren RISCV_PIPELINE va ghi log de so voi Spike
//
//   +IMEM=<imem.hex> +DMEM=<dmem.hex> +LOG=<rtl.log>
//   Log (moi dong 1 su kien, theo dung thu tu CPU thuc hien):
//     W <rd> <gia tri hex>     : tang WB ghi thanh ghi rd (rd != 0)
//     S <dia chi> <du lieu>    : tang MEM ghi bo nho (du lieu da cat theo sb/sh/sw)
//   Ket thuc khi chuong trinh ghi 1 vao 0x1004 (co "xong"), hoac het MAX_CYCLES.
// ============================================================================
module tb_cosim;

    localparam MAX_CYCLES = 300000;

    reg clk = 1'b0, reset = 1'b1;
    wire [31:0] pc_out, wb_data;
    wire        wb_en;

    RISCV_PIPELINE #(.MEM_FILE(""), .DMEM_FILE("")) dut (
        .clk(clk), .reset(reset),
        .pc_out(pc_out), .wb_data(wb_data), .wb_en(wb_en),
        .halt()
    );

    always #5 clk = ~clk;

    reg [8*512-1:0] imem_file, dmem_file, log_file;
    integer fd, i, cycles = 0, done_at = -1;

    initial begin
        if (!$value$plusargs("IMEM=%s", imem_file)) $fatal(1, "thieu +IMEM");
        if (!$value$plusargs("DMEM=%s", dmem_file)) $fatal(1, "thieu +DMEM");
        if (!$value$plusargs("LOG=%s",  log_file))  log_file = "rtl.log";
        #1;
        for (i = 0; i < 1024; i = i + 1) begin
            dut.u_core.Instruction_Mem.Memory[i] = 32'h00000013;
            dut.u_core.Data_memory.Dmemory[i]    = 32'h0;
        end
        $readmemh(imem_file, dut.u_core.Instruction_Mem.Memory);
        $readmemh(dmem_file, dut.u_core.Data_memory.Dmemory);
        fd = $fopen(log_file, "w");
        repeat (2) @(posedge clk);
        @(negedge clk) reset = 1'b0;
    end

    // du lieu store sau khi cat theo do rong (giong Spike in ra)
    wire [1:0]  st_size = dut.u_core.mem_funct3[1:0];
    wire [31:0] st_data = (st_size == 2'b00) ? {24'd0, dut.u_core.mem_store_data[7:0]}  :
                          (st_size == 2'b01) ? {16'd0, dut.u_core.mem_store_data[15:0]} :
                                               dut.u_core.mem_store_data;

    always @(posedge clk) if (!reset) begin
        cycles = cycles + 1;
        if (wb_en)
            $fdisplay(fd, "W %0d %h", dut.u_core.wb_rd, wb_data);
        if (dut.u_core.mem_mem_write)
            $fdisplay(fd, "S %h %h", dut.u_core.mem_result, st_data);
        if (dut.u_core.mem_mem_write && dut.u_core.mem_result == 32'h1004 && dut.u_core.mem_store_data == 32'd1)
            done_at = cycles;
        // cho vai chu ky de cac lenh truoc do ghi xong o tang WB
        if (done_at >= 0 && cycles >= done_at + 5) begin
            $fclose(fd);
            $display("COSIM DONE %0d cycles", cycles);
            $finish;
        end
        if (cycles >= MAX_CYCLES) begin
            $fclose(fd);
            $display("COSIM TIMEOUT PC=%h", pc_out);
            $finish;
        end
    end
endmodule

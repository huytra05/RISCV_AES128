`timescale 1ns / 1ps
// RISCV_PIPELINE_SOC: lop vo SoC = loi RISCV_PIPELINE + bus MMIO (UART/AES),
// cong nap IMEM (uart_loader) va cong doc thanh ghi dbg. Dung cho board / tb UART, AES.
module RISCV_PIPELINE_SOC
 #(parameter MEM_FILE  = "",
   parameter DMEM_FILE = "",
   // Kich thuoc bo nho (so bit dia chi WORD): 10 -> 1024 word = 4 KB (mac dinh, board).
   // Testbench co the tang (vd. 14 -> 64 KB) de chay bo test lon (riscv-arch-test).
   parameter IMEM_AW     = 10,
   parameter DMEM_AW     = 10,
   parameter ENABLE_MMIO = 1)
(
    input         clk, reset,
    output [31:0] pc_out,
    output [31:0] wb_data,
    output        wb_en,

    // Bus ngoai vi (MMIO): dia chi 0x1xxx_xxxx (bit [31:28] = 1) di ra ngoai
    // thay vi vao Data_memory. Dung cho UART (xem uart_mmio.v).
    output        io_wr,
    output        io_rd,
    output [31:0] io_addr,
    output [31:0] io_wdata,
    input  [31:0] io_rdata,

    // Nap chuong trinh tu ngoai (uart_loader). Khong dung thi bo trong / noi 0.
    input         imem_we,
    input  [IMEM_AW-1:0] imem_waddr,
    input  [31:0] imem_wdata,

    // Doc thanh ghi de in ra (uart_loader)
    input  [4:0]  dbg_reg,
    output [31:0] dbg_data,

    // = 1 khi lenh dung chuong trinh dang o tang EX:
    //   "jal x0,0" (0000006f, nhay tai cho), ECALL hoac EBREAK
    output        halt
);

    wire        pc_stall, if_id_stall, if_id_flush, id_ex_flush, load_use;

    // ---- Doi huong PC (redirect) ----
    //   id_redirect  : nhay som o ID - JAL (luon dung) va nhanh LUI du doan nhay
    //                  (vong lap). Mat 1 chu ky.
    //   mem_redirect : quyet dinh o EX (du doan nhanh sai, JALR, ECALL/EBREAK) duoc
    //                  DANG KY roi moi ap dung o chu ky sau (lenh nhanh dang o MEM).
    //                  Mat 3 chu ky nhung cat duong toi han
    //                  forward -> so sanh nhanh -> flush ra lam 2 chu ky.
    wire        id_redirect;
    wire [31:0] id_target;
    reg         mem_redirect;
    reg  [31:0] mem_redirect_pc;

    wire [31:0] if_pc, if_pc4, if_inst, pc_next;

    assign pc_next = mem_redirect ? mem_redirect_pc :
                     id_redirect  ? id_target       :
                     pc_stall     ? if_pc           : if_pc4;

    Program_Counter Program_Counter(
        .clk   (clk),
        .rst   (reset),
        .PC_in (pc_next),
        .PC_out(if_pc)
    );

    PC_Adder PC_Adder(
        .From_PC(if_pc),
        .PC_plus(if_pc4)
    );

    Instruction_Mem #(
        .ADDR_WIDTH(IMEM_AW),
        .MEM_FILE  (MEM_FILE)
    ) Instruction_Mem (
        .read_address(if_pc),
        .instruction (if_inst),
        .clk         (clk),
        .we          (imem_we),
        .waddr       (imem_waddr),
        .wdata       (imem_wdata)
    );

    // ======================= IF/ID =======================
    wire [31:0] id_pc, id_pc4, id_inst;
    wire        id_valid;

    IF_ID IF_ID(
        .clk     (clk),
        .rst     (reset),
        .stall   (if_id_stall),
        .flush   (if_id_flush),
        .if_pc   (if_pc),
        .if_pc4  (if_pc4),
        .if_inst (if_inst),
        .id_pc   (id_pc),
        .id_pc4  (id_pc4),
        .id_inst (id_inst),
        .id_valid(id_valid)
    );

    wire [4:0] id_rs1 = id_inst[19:15];
    wire [4:0] id_rs2 = id_inst[24:20];
    wire [4:0] id_rd  = id_inst[11:7];

    wire       id_branch, id_mem_read, id_mem_to_reg, id_mem_write;
    wire       id_alu_src, id_reg_write, id_jal, id_jalr, id_sys;
    wire [1:0] id_alu_op, id_alu_a_sel;

    Control_unit Control_unit(
        .OPcode    (id_inst[6:0]),
        .branch    (id_branch),
        .mem_read  (id_mem_read),
        .mem_to_reg(id_mem_to_reg),
        .mem_write (id_mem_write),
        .ALU_src   (id_alu_src),
        .reg_write (id_reg_write),
        .ALUop_out (id_alu_op),
        .jal       (id_jal),
        .jalr      (id_jalr),
        .ALU_a_sel (id_alu_a_sel),
        .sys       (id_sys)
    );

    // bubble trong IF_ID (id_valid = 0) -> tat het tin hieu dieu khien
    wire id_reg_write_v = id_reg_write & id_valid;
    wire id_mem_read_v  = id_mem_read  & id_valid;
    wire id_mem_write_v = id_mem_write & id_valid;
    wire id_branch_v    = id_branch    & id_valid;
    wire id_jal_v       = id_jal       & id_valid;
    wire id_jalr_v      = id_jalr      & id_valid;
    wire id_sys_v       = id_sys       & id_valid;

    wire        wb_reg_write;
    wire [4:0]  wb_rd;
    wire [31:0] rf_rd1, rf_rd2;

    Register_file Register_file(
        .clk       (clk),
        .rst       (reset),
        .read_reg1 (id_rs1),
        .read_reg2 (id_rs2),
        .write_reg (wb_rd),
        .write_data(wb_data),
        .reg_write (wb_reg_write),
        .read_data1(rf_rd1),
        .read_data2(rf_rd2),
        .dbg_reg   (dbg_reg),
        .dbg_data  (dbg_data)
    );

    wire wb_hit_rs1 = wb_reg_write && (wb_rd != 5'd0) && (wb_rd == id_rs1);
    wire wb_hit_rs2 = wb_reg_write && (wb_rd != 5'd0) && (wb_rd == id_rs2);
    wire [31:0] id_rs1_data = wb_hit_rs1 ? wb_data : rf_rd1;
    wire [31:0] id_rs2_data = wb_hit_rs2 ? wb_data : rf_rd2;

    wire [31:0] id_imm;

    Imm_Gen Imm_Gen(
        .Inst_in (id_inst),
        .Inst_out(id_imm)
    );

    // ---- Nhay som o ID ----
    // Du doan tinh BTFN: nhanh nhay LUI (imm < 0, thuong la cuoi vong lap) -> doan nhay,
    // nhanh nhay TOI -> doan khong nhay. EX kiem tra lai va sua neu doan sai.
    // Khong nhay khi dang stall load-use (lenh o ID se doi them 1 chu ky) hoac khi
    // mem_redirect (lenh o ID nam tren nhanh sai, sap bi xoa).
    wire id_pred_taken = id_branch_v & id_imm[31];
    assign id_target   = id_pc + id_imm;
    assign id_redirect = (id_jal_v | id_pred_taken) & ~load_use & ~mem_redirect;

    wire       ex_alu_src, ex_branch, ex_jal, ex_jalr, ex_sys;
    wire       ex_mem_read, ex_mem_write, ex_reg_write, ex_mem_to_reg;
    wire [1:0] ex_alu_op, ex_alu_a_sel;
    wire [31:0] ex_pc, ex_pc4, ex_rs1_data, ex_rs2_data, ex_imm;
    wire [4:0]  ex_rs1, ex_rs2, ex_rd;
    wire [2:0]  ex_funct3;
    wire [6:0]  ex_funct7;
    wire [1:0]  ex_fwdA, ex_fwdB;

    wire        mem_reg_write;
    wire [4:0]  mem_rd;
    wire [31:0] mem_result;

    // ============ Forwarding tinh truoc o tang ID ============
    // lenh dang o EX  -> se o MEM khi lenh nay vao EX
    // lenh dang o MEM -> se o WB  khi lenh nay vao EX
    wire [1:0] id_fwdA, id_fwdB;

    forwarding_unit forwarding_unit(
        .ex_rs1       (id_rs1),
        .ex_rs2       (id_rs2),
        .mem_rd       (ex_rd),
        .mem_reg_write(ex_reg_write),
        .wb_rd        (mem_rd),
        .wb_reg_write (mem_reg_write),
        .fwdA         (id_fwdA),
        .fwdB         (id_fwdB)
    );

    // ============ Chon san toan hang ALU o tang ID ============
    // Tang EX chi con 1 mux forward (MEM / WB / gia tri chon san) truoc ALU:
    //   A = PC   (AUIPC, JAL, JALR)  |  0 (LUI)  |  rs1
    //   B = 4    (JAL, JALR -> ALU tinh luon PC+4 de ghi rd)  |  imm (ALU_src)  |  rs2
    // Khi toan hang khong phai thanh ghi thi khong forward (fwd = 00).
    // ALU_Control cung giai ma o ID -> EX nhan alu_ctrl tu FF.
    wire        id_link   = id_jal | id_jalr;
    wire        id_opa_pc = (id_alu_a_sel == 2'b01) | id_link;
    wire        id_opa_0  = (id_alu_a_sel == 2'b10);
    wire [31:0] id_opa    = id_opa_pc ? id_pc :
                            id_opa_0  ? 32'd0 : id_rs1_data;
    wire [1:0]  id_fwdA_alu = (id_opa_pc | id_opa_0) ? 2'b00 : id_fwdA;
    wire [31:0] id_opb    = id_link    ? 32'd4  :
                            id_alu_src ? id_imm : id_rs2_data;
    wire [1:0]  id_fwdB_alu = (id_link | id_alu_src) ? 2'b00 : id_fwdB;

    wire [3:0]  id_alu_ctrl;
    ALU_Control ALU_Control(
        .ALUOp_in(id_alu_op),
        .funct7  (id_inst[31:25]),
        .funct3  (id_inst[14:12]),
        .ALU_ctrl(id_alu_ctrl)
    );

    reg  [31:0] ex_opa, ex_opb;
    reg  [1:0]  ex_fwdA_alu, ex_fwdB_alu;
    reg  [3:0]  ex_alu_ctrl;
    always @(posedge clk) begin
        if (reset) begin
            ex_opa      <= 32'd0;  ex_opb      <= 32'd0;
            ex_fwdA_alu <= 2'b00;  ex_fwdB_alu <= 2'b00;
            ex_alu_ctrl <= 4'd0;
        end else begin
            ex_opa      <= id_opa;       ex_opb      <= id_opb;
            ex_fwdA_alu <= id_fwdA_alu;  ex_fwdB_alu <= id_fwdB_alu;
            ex_alu_ctrl <= id_alu_ctrl;
        end
    end

    // ======================= ID/EX =======================
    ID_EX ID_EX(
        .clk          (clk),
        .rst          (reset),
        .flush        (id_ex_flush),
        .id_alu_src   (id_alu_src),
        .id_alu_op    (id_alu_op),
        .id_alu_a_sel (id_alu_a_sel),
        .id_branch    (id_branch_v),
        .id_jal       (id_jal_v),
        .id_jalr      (id_jalr_v),
        .id_sys       (id_sys_v),
        .id_mem_read  (id_mem_read_v),
        .id_mem_write (id_mem_write_v),
        .id_reg_write (id_reg_write_v),
        .id_mem_to_reg(id_mem_to_reg),
        .id_pc        (id_pc),
        .id_pc4       (id_pc4),
        .id_rs1_data  (id_rs1_data),
        .id_rs2_data  (id_rs2_data),
        .id_imm       (id_imm),
        .id_rs1       (id_rs1),
        .id_rs2       (id_rs2),
        .id_rd        (id_rd),
        .id_funct3    (id_inst[14:12]),
        .id_funct7    (id_inst[31:25]),
        .ex_alu_src   (ex_alu_src),
        .ex_alu_op    (ex_alu_op),
        .ex_alu_a_sel (ex_alu_a_sel),
        .ex_branch    (ex_branch),
        .ex_jal       (ex_jal),
        .ex_jalr      (ex_jalr),
        .ex_sys       (ex_sys),
        .ex_mem_read  (ex_mem_read),
        .ex_mem_write (ex_mem_write),
        .ex_reg_write (ex_reg_write),
        .ex_mem_to_reg(ex_mem_to_reg),
        .ex_pc        (ex_pc),
        .ex_pc4       (ex_pc4),
        .ex_rs1_data  (ex_rs1_data),
        .ex_rs2_data  (ex_rs2_data),
        .ex_imm       (ex_imm),
        .ex_rs1       (ex_rs1),
        .ex_rs2       (ex_rs2),
        .ex_rd        (ex_rd),
        .ex_funct3    (ex_funct3),
        .ex_funct7    (ex_funct7),
        .id_fwdA      (id_fwdA),
        .id_fwdB      (id_fwdB),
        .ex_fwdA      (ex_fwdA),
        .ex_fwdB      (ex_fwdB)
    );

    // ======================= EX =======================
    // chan chon mux la FF (ex_fwdA/B) -> khong con so sanh tren duong toi han
    wire [31:0] fwd_a = (ex_fwdA == 2'b10) ? mem_result :
                        (ex_fwdA == 2'b01) ? wb_data    : ex_rs1_data;
    wire [31:0] fwd_b = (ex_fwdB == 2'b10) ? mem_result :
                        (ex_fwdB == 2'b01) ? wb_data    : ex_rs2_data;

    // Toan hang ALU: chi 1 mux forward tren gia tri da chon san o ID
    wire [31:0] alu_a = (ex_fwdA_alu == 2'b10) ? mem_result :
                        (ex_fwdA_alu == 2'b01) ? wb_data    : ex_opa;
    wire [31:0] alu_b = (ex_fwdB_alu == 2'b10) ? mem_result :
                        (ex_fwdB_alu == 2'b01) ? wb_data    : ex_opb;

    wire [31:0] alu_result;
    wire        alu_zero;

    ALU ALU(
        .A         (alu_a),
        .B         (alu_b),
        .zero      (alu_zero),
        .alu_result(alu_result),
        .alu_ctrl  (ex_alu_ctrl)
    );

    // Dich cua JALR = rs1 + imm, bo cong rieng (ALU dang tinh PC+4 cho rd)
    wire [31:0] jalr_target = fwd_a + ex_imm;

    wire ex_branch_take;

    Branch_Comp Branch_Comp(
        .rs1   (fwd_a),
        .rs2   (fwd_b),
        .funct3(ex_funct3),
        .branch(ex_branch),
        .take  (ex_branch_take)
    );

    wire [31:0] ex_target;

    Adder_sum Adder_sum(
        .PC_plus(ex_pc),
        .Shift  (ex_imm),
        .Sum    (ex_target)
    );

    // Du doan cua lenh nhanh nay khi o ID (di kem lenh sang EX)
    reg ex_pred_taken;
    always @(posedge clk)
        if (reset || id_ex_flush) ex_pred_taken <= 1'b0;
        else                      ex_pred_taken <= id_pred_taken;

    // Khi mem_redirect = 1, lenh dang o EX nam tren nhanh sai -> huy (ex_kill):
    // khong ghi thanh ghi / bo nho (chan o EX_MEM), khong redirect, khong halt.
    wire ex_kill = mem_redirect;

    // Redirect quyet dinh o EX:
    //   - nhanh doan sai: thuc te nhay -> ex_target, thuc te khong nhay -> ex_pc4
    //   - JALR: dich = fwd_a + ex_imm, xoa bit 0
    //   - ECALL / EBREAK: nhay ve chinh no (giong "jal x0,0") -> CPU dung tai lenh nay,
    //     cac lenh phia truoc (MEM, WB) van ghi xong, cac lenh phia sau bi xoa
    //   (JAL da nhay o ID, khong redirect lai o EX)
    wire ex_mispredict = ex_branch & (ex_branch_take != ex_pred_taken);
    wire ex_redirect   = (ex_mispredict | ex_jalr | ex_sys) & ~ex_kill;
    wire [31:0] ex_redirect_pc = ex_sys         ? ex_pc :
                                 ex_jalr        ? {jalr_target[31:1], 1'b0} :
                                 ex_branch_take ? ex_target : ex_pc4;

    always @(posedge clk) begin
        if (reset) begin
            mem_redirect    <= 1'b0;
            mem_redirect_pc <= 32'd0;
        end else begin
            mem_redirect    <= ex_redirect;
            mem_redirect_pc <= ex_redirect_pc;
        end
    end

    // jal x0, 0 -> nhay ve chinh no = lenh dung chuong trinh
    assign halt = ((ex_jal & (ex_rd == 5'd0) & (ex_imm == 32'd0)) | ex_sys) & ~ex_kill;

    // JAL / JALR: ALU da tinh PC + 4 (A = PC, B = 4) -> khong can mux ket qua
    wire [31:0] ex_result = alu_result;

    hazzard_unit hazzard_unit(
        .id_rs1        (id_valid ? id_rs1 : 5'd0),
        .id_rs2        (id_valid ? id_rs2 : 5'd0),
        .ex_rd         (ex_rd),
        .ex_mem_read   (ex_mem_read),
        .id_redirect   (id_redirect),
        .mem_redirect  (mem_redirect),
        .load_use      (load_use),
        .pc_stall      (pc_stall),
        .if_id_stall   (if_id_stall),
        .if_id_flush   (if_id_flush),
        .id_ex_flush   (id_ex_flush)
    );

    wire        mem_mem_read, mem_mem_write, mem_mem_to_reg;
    wire [31:0] mem_store_data;
    wire [2:0]  mem_funct3;

    EX_MEM EX_MEM(
        .clk           (clk),
        .rst           (reset),
        // lenh o EX bi huy (ex_kill) -> thanh bubble khi sang MEM
        .ex_mem_read   (ex_mem_read  & ~ex_kill),
        .ex_mem_write  (ex_mem_write & ~ex_kill),
        .ex_mem_to_reg (ex_mem_to_reg),
        .ex_reg_write  (ex_reg_write & ~ex_kill),
        .ex_result     (ex_result),
        .ex_store_data (fwd_b),
        .ex_rd         (ex_rd),
        .ex_funct3     (ex_funct3),
        .mem_mem_read  (mem_mem_read),
        .mem_mem_write (mem_mem_write),
        .mem_reg_write (mem_reg_write),
        .mem_mem_to_reg(mem_mem_to_reg),
        .mem_result    (mem_result),
        .mem_store_data(mem_store_data),
        .mem_rd        (mem_rd),
        .mem_funct3    (mem_funct3)
    );

    wire [31:0] mem_read_data, dmem_read_data;

    // Giai ma dia chi: 0x1xxx_xxxx -> ngoai vi (khi ENABLE_MMIO=1), con lai -> Data_memory
    wire io_sel = (ENABLE_MMIO != 0) && (mem_result[31:28] == 4'h1);

    assign io_wr    = mem_mem_write & io_sel;
    assign io_rd    = mem_mem_read  & io_sel;
    assign io_addr  = mem_result;
    assign io_wdata = mem_store_data;

    assign mem_read_data = io_sel ? io_rdata : dmem_read_data;

    Data_memory #(
        .ADDR_WIDTH(DMEM_AW),
        .MEM_FILE  (DMEM_FILE)
    ) Data_memory (
        .clk       (clk),
        .mem_write (mem_mem_write & ~io_sel),
        .mem_read  (mem_mem_read),
        .funct3    (mem_funct3),
        .address   (mem_result),
        .write_data(mem_store_data),
        .read_data (dmem_read_data)
    );

    // Chon du lieu ghi lai (ALU / bo nho) NGAY O TANG MEM, truoc thanh ghi MEM_WB.
    // wb_data khi do la dau ra FF truc tiep -> duong forward WB->EX khong con mux
    // mem_to_reg (fanout lon) o dau duong toi han. MEM_WB.wb_read_data khong dung,
    // wb_mem_to_reg = 0 co dinh -> Mux_WB luon chon wb_result (Vivado tu bo mux).
    wire [31:0] mem_wb_data = mem_mem_to_reg ? mem_read_data : mem_result;

    wire        wb_mem_to_reg;
    wire [31:0] wb_result, wb_read_data;

    MEM_WB MEM_WB(
        .clk          (clk),
        .rst          (reset),
        .mem_reg_write(mem_reg_write),
        .mem_mem_to_reg(1'b0),
        .mem_result   (mem_wb_data),
        .mem_read_data(32'd0),
        .mem_rd       (mem_rd),
        .wb_reg_write (wb_reg_write),
        .wb_mem_to_reg(wb_mem_to_reg),
        .wb_result    (wb_result),
        .wb_read_data (wb_read_data),
        .wb_rd        (wb_rd)
    );

    Mux_2to1 Mux_WB(
        .d0 (wb_result),
        .d1 (wb_read_data),
        .sel(wb_mem_to_reg),
        .y  (wb_data)
    );

    assign pc_out = if_pc;
    assign wb_en  = wb_reg_write & (wb_rd != 5'd0);

endmodule

`timescale 1ns / 1ps
// =====================================================================
// Testbench: tb_ID_EX
// Kiem tra thanh ghi pipeline ID/EX:
//   1. rst            -> xoa het ve 0
//   2. Binh thuong    -> chot dieu khien + du lieu o canh len clock
//                        (dung lenh that: add, lw, sw, beq, addi, lui)
//   3. Chua toi canh  -> dau ra KHONG doi khi dau vao doi
//   4. flush = 1      -> bubble: CHI xoa 8 tin hieu gay tac dong
//                        (branch, jal, jalr, sys, mem_read, mem_write,
//                         reg_write, mem_to_reg); du lieu, alu_src, alu_op,
//                        alu_a_sel, fwdA/B van chot binh thuong (khong can xoa
//                        vi bubble khong ghi gi, khong nhay)
//   5. Load-use       -> lw, bubble, roi lenh phu thuoc vao lai
//   6. Uu tien        -> rst + flush cung luc, rst thang du lieu moi
//   7. ECALL          -> sys duoc chot, flush xoa sys
// Cach lam: doi dau vao o canh xuong, kiem tra sau canh len 1ns
// =====================================================================

module tb_ID_EX();
    reg clk, rst, flush;

    // ---------- 13 tin hieu dieu khien gom vao 1 bus cho gon ----------
    // thu tu: {alu_src, alu_op[1:0], alu_a_sel[1:0],                 <- [12:8] flush KHONG xoa
    //          branch, jal, jalr, sys,
    //          mem_read, mem_write, reg_write, mem_to_reg}           <- [7:0]  flush xoa
    reg  [12:0] in_ctrl;
    wire [12:0] out_ctrl;

    // ---------- Du lieu dau vao ----------
    reg [31:0] id_pc, id_pc4, id_rs1_data, id_rs2_data, id_imm;
    reg  [4:0] id_rs1, id_rs2, id_rd;
    reg  [2:0] id_funct3;
    reg  [6:0] id_funct7;
    reg  [1:0] id_fwdA, id_fwdB;

    // ---------- Dau ra ----------
    wire       ex_alu_src, ex_branch, ex_jal, ex_jalr, ex_sys;
    wire       ex_mem_read, ex_mem_write, ex_reg_write, ex_mem_to_reg;
    wire [1:0] ex_alu_op, ex_alu_a_sel;
    wire [31:0] ex_pc, ex_pc4, ex_rs1_data, ex_rs2_data, ex_imm;
    wire  [4:0] ex_rs1, ex_rs2, ex_rd;
    wire  [2:0] ex_funct3;
    wire  [6:0] ex_funct7;
    wire  [1:0] ex_fwdA, ex_fwdB;

    // Gia tri dieu khien that do Control_unit sinh ra cho tung loai lenh
    //                        src op  asel b j jr sy mr mw rw m2r
    localparam CTRL_R     = 13'b0_10_00_0_0_0_0_0_0_1_0;   // add, sub...
    localparam CTRL_ADDI  = 13'b1_11_00_0_0_0_0_0_0_1_0;   // addi...
    localparam CTRL_LW    = 13'b1_00_00_0_0_0_0_1_0_1_1;   // lw
    localparam CTRL_SW    = 13'b1_00_00_0_0_0_0_0_1_0_0;   // sw
    localparam CTRL_BEQ   = 13'b0_01_00_1_0_0_0_0_0_0_0;   // beq...
    localparam CTRL_JAL   = 13'b0_00_00_0_1_0_0_0_0_1_0;   // jal
    localparam CTRL_LUI   = 13'b1_00_10_0_0_0_0_0_0_1_0;   // lui
    localparam CTRL_SYS   = 13'b0_00_00_0_0_0_1_0_0_0_0;   // ecall, ebreak

    ID_EX dut(
        .clk(clk),
        .rst(rst),
        .flush(flush),
        // dieu khien: tach bus in_ctrl ra tung chan
        .id_alu_src   (in_ctrl[12]),
        .id_alu_op    (in_ctrl[11:10]),
        .id_alu_a_sel (in_ctrl[9:8]),
        .id_branch    (in_ctrl[7]),
        .id_jal       (in_ctrl[6]),
        .id_jalr      (in_ctrl[5]),
        .id_sys       (in_ctrl[4]),
        .id_mem_read  (in_ctrl[3]),
        .id_mem_write (in_ctrl[2]),
        .id_reg_write (in_ctrl[1]),
        .id_mem_to_reg(in_ctrl[0]),
        // du lieu
        .id_pc(id_pc),
        .id_pc4(id_pc4),
        .id_rs1_data(id_rs1_data),
        .id_rs2_data(id_rs2_data),
        .id_imm(id_imm),
        .id_rs1(id_rs1),
        .id_rs2(id_rs2),
        .id_rd(id_rd),
        .id_funct3(id_funct3),
        .id_funct7(id_funct7),
        .id_fwdA(id_fwdA),
        .id_fwdB(id_fwdB),
        // dau ra
        .ex_alu_src(ex_alu_src),
        .ex_alu_op(ex_alu_op),
        .ex_alu_a_sel(ex_alu_a_sel),
        .ex_branch(ex_branch),
        .ex_jal(ex_jal),
        .ex_jalr(ex_jalr),
        .ex_sys(ex_sys),
        .ex_mem_read(ex_mem_read),
        .ex_mem_write(ex_mem_write),
        .ex_reg_write(ex_reg_write),
        .ex_mem_to_reg(ex_mem_to_reg),
        .ex_pc(ex_pc),
        .ex_pc4(ex_pc4),
        .ex_rs1_data(ex_rs1_data),
        .ex_rs2_data(ex_rs2_data),
        .ex_imm(ex_imm),
        .ex_rs1(ex_rs1),
        .ex_rs2(ex_rs2),
        .ex_rd(ex_rd),
        .ex_funct3(ex_funct3),
        .ex_funct7(ex_funct7),
        .ex_fwdA(ex_fwdA),
        .ex_fwdB(ex_fwdB)
    );

    // gom dau ra dieu khien lai thanh bus cung thu tu voi in_ctrl
    assign out_ctrl = {ex_alu_src, ex_alu_op, ex_alu_a_sel,
                       ex_branch, ex_jal, ex_jalr, ex_sys,
                       ex_mem_read, ex_mem_write, ex_reg_write, ex_mem_to_reg};

    // gom TAT CA dau vao / dau ra thanh 1 vector 202 bit de so sanh 1 lan
    //   13 (ctrl) + 5 x 32 (pc, pc4, rs1_data, rs2_data, imm) + 3 x 5 + 3 + 7 + 2 x 2
    //   ctrl nam o bit [201:189]; 8 bit tac dong ctrl[7:0] = bit [196:189]
    wire [201:0] in_all  = {in_ctrl, id_pc, id_pc4, id_rs1_data, id_rs2_data,
                            id_imm, id_rs1, id_rs2, id_rd, id_funct3, id_funct7,
                            id_fwdA, id_fwdB};
    wire [201:0] out_all = {out_ctrl, ex_pc, ex_pc4, ex_rs1_data, ex_rs2_data,
                            ex_imm, ex_rs1, ex_rs2, ex_rd, ex_funct3, ex_funct7,
                            ex_fwdA, ex_fwdB};

    // dap an khi flush: giong dau vao nhung 8 tin hieu tac dong = 0
    function [201:0] bubble(input [201:0] v);
        bubble = {v[201:197], 8'd0, v[188:0]};
    endfunction

    //clock chu ky 10ns
    integer error_count = 0;
    initial clk = 0;
    always #5 clk = ~clk;

    reg [201:0] latched;   // gia tri dau vao tai canh len vua roi (dap an dung)
    reg [201:0] out_old;    // dau ra truoc khi doi dau vao (cho test 3)

    // --- in dau ra de doc tren console
    task show;
        input [127:0] tag;
        input [127:0] name;
        begin
            $display("%0s [%0s] t=%0t: ctrl=%b pc=%h rs1d=%h rs2d=%h imm=%h rs1=%0d rs2=%0d rd=%0d f3=%b f7=%b",
                tag, name, $time, out_ctrl, ex_pc, ex_rs1_data, ex_rs2_data, ex_imm,
                ex_rs1, ex_rs2, ex_rd, ex_funct3, ex_funct7);
        end
    endtask

    // --- so sanh dau ra voi gia tri mong doi
    task check;
        input [127:0] name;
        input [201:0] expected;
        begin
            if (out_all !== expected) begin
                show("FAIL", name);
                error_count = error_count + 1;
            end
            else show("PASS", name);
        end
    endtask

    // -- dat dau vao o canh xuong, cho qua canh len roi kiem tra dau ra
    task step;
        input r, f;
        input [12:0] ctrl;
        input [31:0] pc, rs1_data, rs2_data, imm;
        input  [4:0] rs1, rs2, rd;
        input  [2:0] funct3;
        input  [6:0] funct7;
        begin
            @(negedge clk);
            rst = r; flush = f;
            in_ctrl = ctrl;
            id_pc = pc; id_pc4 = pc + 4;
            id_rs1_data = rs1_data; id_rs2_data = rs2_data; id_imm = imm;
            id_rs1 = rs1; id_rs2 = rs2; id_rd = rd;
            id_funct3 = funct3; id_funct7 = funct7;
            id_fwdA = funct3[1:0]; id_fwdB = rd[1:0];   // gia tri bat ky, khac nhau
            #0;
            latched = in_all;            // dau ra dung = dau vao vua gan
            @(posedge clk); #1;
        end
    endtask

    initial begin
        error_count = 0;
        rst = 0; flush = 0;
        in_ctrl = 0;
        id_pc = 0; id_pc4 = 0; id_rs1_data = 0; id_rs2_data = 0; id_imm = 0;
        id_rs1 = 0; id_rs2 = 0; id_rd = 0; id_funct3 = 0; id_funct7 = 0;
        id_fwdA = 0; id_fwdB = 0;
        $dumpfile("tb_ID_EX.vcd");
        $dumpvars(0, tb_ID_EX);
        $display("=== Testbench ID_EX ===");

        //1 reset bang 1
        // dau vao khac 0 de chac chan reset da xoa (khong phai chot so 0)
        //    r  f  ctrl     pc            rs1_data      rs2_data      imm       rs1 rs2 rd  f3      f7
        step (1, 0, CTRL_R,  32'h0000_0040, 32'hAAAA_AAAA, 32'hBBBB_BBBB, 32'd0,    6,  7,  5,  3'b000, 7'b0000000);
        check("reset", 202'd0);

        //2 binh thuong: chot lenh moi o moi canh len
        // add x5, x6, x7
        step (0, 0, CTRL_R,  32'h0000_0000, 32'h1111_1111, 32'h2222_2222, 32'd0,    6,  7,  5,  3'b000, 7'b0000000);
        check("add x5,x6,x7", latched);
        // lw x8, 12(x2)
        step (0, 0, CTRL_LW, 32'h0000_0004, 32'h0000_1000, 32'h0000_0000, 32'd12,   2, 12,  8,  3'b010, 7'b0000000);
        check("lw x8,12(x2)", latched);

        //3 doi dau vao giua chu ky -> dau ra chua doi (la thanh ghi)
        out_old = out_all;
        @(negedge clk);
        // sw x8, 8(x2)
        in_ctrl = CTRL_SW; id_pc = 32'h0000_0008; id_pc4 = 32'h0000_000C;
        id_rs1_data = 32'h0000_1000; id_rs2_data = 32'h1234_5678; id_imm = 32'd8;
        id_rs1 = 2; id_rs2 = 8; id_rd = 8; id_funct3 = 3'b010; id_funct7 = 7'b0000000;
        id_fwdA = 2'b10; id_fwdB = 2'b01;
        #0;
        latched = in_all;
        #2;
        check("no edge yet", out_old);
        @(posedge clk); #1;
        check("sw x8,8(x2)", latched);

        // beq x5, x8, +16
        step (0, 0, CTRL_BEQ, 32'h0000_000C, 32'h0000_0005, 32'h0000_0005, 32'd16,  5,  8, 16,  3'b000, 7'b0000000);
        check("beq x5,x8,16", latched);

        //4 flush -> bubble: jal bi xoa (khong nhay, khong ghi x1), du lieu van chot
        step (0, 1, CTRL_JAL, 32'h0000_0010, 32'h0,        32'h0,         32'd64,  0,  0,  1,  3'b000, 7'b0000000);
        check("flush 1", bubble(latched));
        // flush 2 chu ky lien tiep
        step (0, 1, CTRL_ADDI,32'h0000_0014, 32'h0000_0007, 32'h0,        32'd1,   1,  1,  1,  3'b000, 7'b0000000);
        check("flush 2", bubble(latched));
        // het flush -> nhan lenh moi: addi x1, x1, 1
        step (0, 0, CTRL_ADDI,32'h0000_0050, 32'h0000_0007, 32'h0,        32'd1,   1,  1,  1,  3'b000, 7'b0000000);
        check("addi x1,x1,1", latched);

        //5 load-use: lw x9,0(x3) -> bubble -> add x10,x9,x1 vao lai
        step (0, 0, CTRL_LW, 32'h0000_0054, 32'h0000_1004, 32'h0,         32'd0,   3,  0,  9,  3'b010, 7'b0000000);
        check("lw x9,0(x3)", latched);
        // Hazard_Unit phat hien load-use: IF_ID giu add, ID_EX bi flush
        step (0, 1, CTRL_R,  32'h0000_0058, 32'h0,         32'h0000_0001, 32'd0,   9,  1, 10,  3'b000, 7'b0000000);
        check("bubble", bubble(latched));
        // chu ky sau: add (van dang o ID) moi vao EX
        step (0, 0, CTRL_R,  32'h0000_0058, 32'hCAFE_0000, 32'h0000_0001, 32'd0,   9,  1, 10,  3'b000, 7'b0000000);
        check("add x10,x9,x1", latched);

        //6 uu tien: rst + flush cung luc -> 0; rst thang du lieu moi
        step (1, 1, CTRL_SW, 32'h0000_005C, 32'h1,         32'h2,         32'd4,   4,  5,  4,  3'b010, 7'b0000000);
        check("rst+flush", 202'd0);
        // lui x11, 0x12345 de co du lieu khac 0 truoc khi reset
        step (0, 0, CTRL_LUI,32'h0000_0060, 32'h0,         32'h0,         32'h1234_5000, 0, 5, 11, 3'b101, 7'b0001001);
        check("lui x11", latched);
        step (1, 0, CTRL_R,  32'h0000_0064, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'd0,  31, 31, 31,  3'b111, 7'b0100000);
        check("rst > normal", 202'd0);

        //7 ECALL: sys duoc chot sang EX; flush thi sys bi xoa
        step (0, 0, CTRL_SYS, 32'h0000_0068, 32'h0,         32'h0,         32'd0,   0,  0,  0,  3'b000, 7'b0000000);
        check("ecall", latched);
        step (0, 1, CTRL_SYS, 32'h0000_006C, 32'h0,         32'h0,         32'd1,   0,  1,  0,  3'b000, 7'b0000000);
        check("ecall + flush", bubble(latched));

        // tong ket
        if (error_count == 0) $display("=== TAT CA PASS ===");
        else                  $display("=== CO %0d LOI ===", error_count);
        $finish;
    end
endmodule

`timescale 1ns / 1ps
// tb_hazzard_unit - kiem tra hazard unit (ban redirect dang ky + nhay som o ID)
module tb_hazzard_unit();
    reg [4:0] id_rs1, id_rs2, ex_rd;
    reg       ex_mem_read, id_redirect, mem_redirect;
    wire load_use, pc_stall, if_id_stall, if_id_flush, id_ex_flush;

    hazzard_unit dut(
        .id_rs1(id_rs1),               .id_rs2(id_rs2),
        .ex_rd(ex_rd),                 .ex_mem_read(ex_mem_read),
        .id_redirect(id_redirect),     .mem_redirect(mem_redirect),
        .load_use(load_use),
        .pc_stall(pc_stall),           .if_id_stall(if_id_stall),
        .if_id_flush(if_id_flush),     .id_ex_flush(id_ex_flush)
    );

    // {load_use, pc_stall, if_id_stall, if_id_flush, id_ex_flush}
    wire [4:0] out = {load_use, pc_stall, if_id_stall, if_id_flush, id_ex_flush};
    localparam NONE     = 5'b00000;
    localparam STALL    = 5'b11101;   // load-use: dung PC, IF_ID; bubble vao ID_EX
    localparam ID_JUMP  = 5'b00010;   // nhay som o ID: chi bo lenh o IF
    localparam MEM_JUMP = 5'b00011;   // redirect dang ky: bo IF va ID (EX bi huy o pipeline)

    integer error_count = 0;

    task check;
        input [127:0] name;
        input [4:0]   expected;
        begin
            if (out !== expected) begin
                $display("FAIL [%0s]: out=%b mong doi=%b (rs1=%0d rs2=%0d rd=%0d mr=%b idj=%b memj=%b)",
                    name, out, expected, id_rs1, id_rs2, ex_rd,
                    ex_mem_read, id_redirect, mem_redirect);
                error_count = error_count + 1;
            end
            else
                $display("PASS [%0s]: out=%b", name, out);
        end
    endtask

    task apply;
        input [4:0] rs1, rs2, rd;
        input       mr, idj, memj;
        begin
            id_rs1 = rs1; id_rs2 = rs2; ex_rd = rd;
            ex_mem_read = mr; id_redirect = idj; mem_redirect = memj;
            #1;
        end
    endtask

    function [4:0] model;
        input [4:0] rs1, rs2, rd;
        input       mr, idj, memj;
        reg lu;
        begin
            lu = mr && rd != 0 && (rd == rs1 || rd == rs2);
            model = {lu, lu, lu, idj | memj, lu | memj};
        end
    endfunction

    integer a, b, c, k, n, total;
    reg [4:0] v [0:2];

    initial begin
        $display("=== Testbench hazzard_unit ===");
        apply ( 0,  0,  0, 0, 0, 0);   check("khong xung dot",   NONE);
        apply ( 6,  7,  6, 1, 0, 0);   check("load-use rs1",     STALL);
        apply ( 7,  6,  6, 1, 0, 0);   check("load-use rs2",     STALL);
        apply ( 6,  6,  6, 1, 0, 0);   check("load-use ca 2",    STALL);
        apply ( 7,  8,  6, 1, 0, 0);   check("load, rd khac",    NONE);
        apply ( 0,  7,  0, 1, 0, 0);   check("load rd = x0",     NONE);
        apply ( 6,  7,  6, 0, 0, 0);   check("khong phai load",  NONE);
        apply ( 1,  2,  3, 0, 1, 0);   check("nhay som o ID",    ID_JUMP);
        apply ( 1,  2,  3, 0, 0, 1);   check("redirect o MEM",   MEM_JUMP);
        apply ( 6,  7,  6, 1, 0, 1);   check("load-use + redirect MEM", 5'b11111);

        // Vet can. id_redirect = 1 cung luc load_use khong xay ra (pipeline chan
        // id_redirect khi load_use) -> bo qua to hop do.
        v[0] = 0; v[1] = 5; v[2] = 6;
        n = 0; total = 0;
        for (a = 0; a < 3; a = a + 1)
          for (b = 0; b < 3; b = b + 1)
            for (c = 0; c < 3; c = c + 1)
              for (k = 0; k < 8; k = k + 1) begin
                  apply(v[a], v[b], v[c], k[2], k[1], k[0]);
                  if (!(load_use && id_redirect)) begin
                      total = total + 1;
                      if (out !== model(v[a], v[b], v[c], k[2], k[1], k[0])) begin
                          if (n < 5)
                              $display("FAIL [vet can]: rs1=%0d rs2=%0d rd=%0d mr=%b idj=%b memj=%b out=%b mong doi=%b",
                                  v[a], v[b], v[c], k[2], k[1], k[0], out,
                                  model(v[a], v[b], v[c], k[2], k[1], k[0]));
                          n = n + 1;
                      end
                  end
              end
        if (n == 0) $display("PASS [vet can]: %0d/%0d to hop khop mo hinh", total, total);
        else begin
            $display("FAIL [vet can]: %0d/%0d to hop sai", n, total);
            error_count = error_count + 1;
        end

        if (error_count == 0) $display("=== TAT CA PASS ===");
        else                  $display("=== CO %0d LOI ===", error_count);
        $finish;
    end
endmodule

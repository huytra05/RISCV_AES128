`timescale 1ns / 1ps
// ============================================================================
// hazzard_unit - Phat hien xung dot cho pipeline 5 tang (ban co redirect dang ky)
//
//   load_use     : lenh o EX la LOAD va lenh o ID doc dung thanh ghi dich cua no
//                  -> dung PC + IF_ID 1 chu ky, chen bubble vao ID_EX
//   id_redirect  : nhay som o ID (JAL, nhanh lui du doan nhay)
//                  -> bo lenh vua nap o IF (flush IF_ID)
//   mem_redirect : redirect da DANG KY tu EX (du doan sai / JALR / ECALL),
//                  lenh gay ra no dang o MEM -> bo ca 3 lenh tre hon:
//                  IF (flush IF_ID), ID (flush ID_EX), EX (huy o EX_MEM, xem
//                  ex_kill trong RISCV_PIPELINE)
//
//   Uu tien chon PC (trong RISCV_PIPELINE): mem_redirect > id_redirect > stall > PC+4
//   id_redirect da duoc chan khi load_use / mem_redirect nen khong trung voi stall.
// ============================================================================
module hazzard_unit(
    input  [4:0] id_rs1,
    input  [4:0] id_rs2,
    input  [4:0] ex_rd,
    input        ex_mem_read,
    input        id_redirect,
    input        mem_redirect,
    output       load_use,
    output       pc_stall,
    output       if_id_stall,
    output       if_id_flush,
    output       id_ex_flush
);

    // kiem tra xem lenh o EX co phai LOAD ma lenh o ID can ket qua khong
    assign load_use = ex_mem_read && (ex_rd != 5'd0) &&
                      ((ex_rd == id_rs1) || (ex_rd == id_rs2));

    assign pc_stall    = load_use;
    assign if_id_stall = load_use;
    assign if_id_flush = id_redirect | mem_redirect;
    assign id_ex_flush = load_use    | mem_redirect;

endmodule

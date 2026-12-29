`timescale 1ns/1ps
// aes_dec_core.v - Loi giai ma AES-128 lap vong (InvCipher), moi vong 1 chu ky clock
//
// Giao dien giong het aes_enc_core:
//   key_load + key_in   : nap khoa. Loi tu chay 10 chu ky KeyExpansion de tinh khoa vong 10,
//                         key_ready = 0 trong luc tinh, = 1 khi xong (sau 10 chu ky).
//   in_*  : khoi ban ma vao      out_* : khoi ban ro ra (valid/ready)
//
// Khong luu 11 khoa vong. Chi luu khoa vong 10 (dkey), roi moi vong
// dung aes_key_expand_inv de lui tu khoa vong r ve khoa vong r-1.
//
// Hoat dong:
//   Nap khoa  : kx <= key_in, rcon_k <= 01; lap 10 lan kx <= KeyExpand(kx) -> dkey = rk10
//   Nhan khoi : state <= in_data ^ rk10, rk <= rk10, rcon <= 36, round <= 1
//   Vong 1..10: rk_pv = KeyExpandInv(rk, rcon) (= rk9, rk8, ..., rk0)
//               state <= aes_inv_round(state, rk_pv, round==10)
//               rk <= rk_pv, rcon <= inv_xtime(rcon)
// Do tre va thong luong: nhu loi ma hoa (11 chu ky / khoi).
module aes_dec_core (
    input  wire         clk,
    input  wire         rst,
    input  wire         key_load,
    input  wire [127:0] key_in,
    output reg          key_ready,
    input  wire         in_valid,
    output wire         in_ready,
    input  wire [127:0] in_data,
    output reg          out_valid,
    input  wire         out_ready,
    output reg  [127:0] out_data
);
    // --- Tinh khoa vong 10 khi nap khoa ---
    reg  [127:0] kx;          // khoa vong dang tinh
    reg  [7:0]   rcon_k;
    reg  [3:0]   kcnt;        // so vong mo rong khoa con lai
    reg  [127:0] dkey;        // khoa vong 10
    wire [127:0] kx_nx;
    aes_key_expand u_kx (.key_in(kx), .rcon(rcon_k), .key_out(kx_nx));

    // --- Duong du lieu giai ma ---
    reg  [127:0] state, rk;
    reg  [7:0]   rcon;
    reg  [3:0]   round;
    reg          busy;
    wire [127:0] rk_pv, state_nx;
    wire         last = (round == 4'd10);

    aes_key_expand_inv u_kxi (.key_in(rk), .rcon(rcon), .key_out(rk_pv));
    aes_inv_round      u_rnd (.state_in(state), .round_key(rk_pv), .last(last), .state_out(state_nx));

    function [7:0] xtime;  input [7:0] a; xtime  = {a[6:0], 1'b0} ^ (a[7] ? 8'h1b : 8'h00); endfunction
    function [7:0] ixtime; input [7:0] a; ixtime = a[0] ? (((a ^ 8'h1b) >> 1) | 8'h80) : (a >> 1); endfunction

    assign in_ready = key_ready && !busy && (!out_valid || out_ready);
    wire   start    = in_valid && in_ready;

    always @(posedge clk) begin
        if (rst) begin
            kx <= 128'd0; rcon_k <= 8'h01; kcnt <= 4'd0; dkey <= 128'd0; key_ready <= 1'b0;
            state <= 128'd0; rk <= 128'd0; rcon <= 8'h36; round <= 4'd0; busy <= 1'b0;
            out_valid <= 1'b0; out_data <= 128'd0;
        end else begin
            // Mo rong khoa thuan de lay rk10
            if (key_load) begin
                kx <= key_in; rcon_k <= 8'h01; kcnt <= 4'd10; key_ready <= 1'b0;
            end else if (kcnt != 4'd0) begin
                kx     <= kx_nx;
                rcon_k <= xtime(rcon_k);
                kcnt   <= kcnt - 4'd1;
                if (kcnt == 4'd1) begin
                    dkey <= kx_nx; key_ready <= 1'b1;
                end
            end

            if (out_valid && out_ready) out_valid <= 1'b0;

            if (start) begin
                state <= in_data ^ dkey;      // AddRoundKey voi rk10
                rk    <= dkey;
                rcon  <= 8'h36;
                round <= 4'd1;
                busy  <= 1'b1;
            end else if (busy) begin
                state <= state_nx;
                rk    <= rk_pv;
                rcon  <= ixtime(rcon);
                round <= round + 4'd1;
                if (last) begin
                    busy      <= 1'b0;
                    out_valid <= 1'b1;
                    out_data  <= state_nx;
                end
            end
        end
    end
endmodule

`timescale 1ns/1ps
// aes_enc_core.v - Loi ma hoa AES-128 lap vong (iterative): moi vong 1 chu ky clock
//
// Giao dien:
//   key_load (xung 1 chu ky) + key_in : nap khoa. key_ready = 1 tu chu ky sau.
//   in_valid / in_ready / in_data     : nhan khoi ban ro (bat tay valid/ready)
//   out_valid / out_ready / out_data  : tra khoi ban ma, giu nguyen cho den khi out_ready = 1
//
// Do tre: khoi duoc nhan o canh clock T thi ben nhan thay out_valid = 1 tai canh T+11 (11 chu ky).
// Thong luong: 1 khoi / 11 chu ky (ra va vao cung chu ky duoc nho in_ready = !busy && (!out_valid || out_ready)).
//
// Hoat dong:
//   Nhan khoi : state <= in_data ^ key (vong 0), rk <= key, rcon <= 01, round <= 1
//   Vong 1..10: rk_nx = KeyExpand(rk, rcon), state <= aes_round(state, rk_nx, round==10)
//               rk <= rk_nx, rcon <= xtime(rcon), round <= round + 1
// Khoa vong duoc tinh "tren duong di" (on-the-fly) nen khong can luu 11 khoa vong.
// Nap khoa moi trong luc dang ma hoa khong lam hong khoi dang chay (rk da duoc chep rieng).
module aes_enc_core (
    input  wire         clk,
    input  wire         rst,
    // Khoa
    input  wire         key_load,
    input  wire [127:0] key_in,
    output reg          key_ready,
    // Dau vao
    input  wire         in_valid,
    output wire         in_ready,
    input  wire [127:0] in_data,
    // Dau ra
    output reg          out_valid,
    input  wire         out_ready,
    output reg  [127:0] out_data
);
    reg  [127:0] key;        // khoa goc (khoa vong 0)
    reg  [127:0] state;      // thanh ghi State
    reg  [127:0] rk;         // khoa vong hien tai
    reg  [7:0]   rcon;
    reg  [3:0]   round;      // 1..10
    reg          busy;

    wire [127:0] rk_nx, state_nx;
    wire         last = (round == 4'd10);

    aes_key_expand u_kx  (.key_in(rk),    .rcon(rcon),      .key_out(rk_nx));
    aes_round      u_rnd (.state_in(state), .round_key(rk_nx), .last(last), .state_out(state_nx));

    function [7:0] xtime; input [7:0] a; xtime = {a[6:0], 1'b0} ^ (a[7] ? 8'h1b : 8'h00); endfunction

    assign in_ready = key_ready && !busy && (!out_valid || out_ready);
    wire   start    = in_valid && in_ready;

    always @(posedge clk) begin
        if (rst) begin
            key <= 128'd0; key_ready <= 1'b0;
            state <= 128'd0; rk <= 128'd0; rcon <= 8'h01; round <= 4'd0; busy <= 1'b0;
            out_valid <= 1'b0; out_data <= 128'd0;
        end else begin
            if (key_load) begin
                key <= key_in; key_ready <= 1'b1;
            end

            if (out_valid && out_ready) out_valid <= 1'b0;

            if (start) begin
                state <= in_data ^ key;          // AddRoundKey vong 0
                rk    <= key;
                rcon  <= 8'h01;
                round <= 4'd1;
                busy  <= 1'b1;
            end else if (busy) begin
                state <= state_nx;
                rk    <= rk_nx;
                rcon  <= xtime(rcon);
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

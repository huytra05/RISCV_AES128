`timescale 1ns/1ps
// aes_key_expand_inv.v - Tinh khoa vong TRUOC tu khoa vong hien tai (mach to hop)
// Dung cho loi giai ma: chi can luu khoa vong 10, roi lui dan ve khoa vong 0.
//   key_in  = {w4, w5, w6, w7}  (khoa vong r)
//   key_out = {w0, w1, w2, w3}  (khoa vong r-1)
//   rcon    = Rcon cua vong r (vong 10 -> 36, vong 9 -> 1b, ..., vong 1 -> 01)
// Dao nguoc cong thuc mo rong khoa:
//   w3 = w7 ^ w6,  w2 = w6 ^ w5,  w1 = w5 ^ w4
//   w0 = w4 ^ SubWord(RotWord(w3)) ^ {rcon, 24'h0}
module aes_key_expand_inv (
    input  wire [127:0] key_in,
    input  wire [7:0]   rcon,
    output wire [127:0] key_out
);
    wire [31:0] w4 = key_in[127:96];
    wire [31:0] w5 = key_in[95:64];
    wire [31:0] w6 = key_in[63:32];
    wire [31:0] w7 = key_in[31:0];

    wire [31:0] w3 = w7 ^ w6;
    wire [31:0] w2 = w6 ^ w5;
    wire [31:0] w1 = w5 ^ w4;

    wire [31:0] rot = {w3[23:0], w3[31:24]};
    wire [31:0] sub;
    aes_sbox u_s0 (.in(rot[31:24]), .out(sub[31:24]));
    aes_sbox u_s1 (.in(rot[23:16]), .out(sub[23:16]));
    aes_sbox u_s2 (.in(rot[15:8]),  .out(sub[15:8]));
    aes_sbox u_s3 (.in(rot[7:0]),   .out(sub[7:0]));

    wire [31:0] w0 = w4 ^ sub ^ {rcon, 24'h000000};

    assign key_out = {w0, w1, w2, w3};
endmodule

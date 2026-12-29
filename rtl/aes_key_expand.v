`timescale 1ns/1ps
// aes_key_expand.v - Tinh khoa vong KE TIEP tu khoa vong hien tai (mach to hop)
//   key_in  = {w0, w1, w2, w3}  (khoa vong r-1)
//   key_out = {w4, w5, w6, w7}  (khoa vong r)
//   t  = SubWord(RotWord(w3)) ^ {rcon, 24'h0}
//   w4 = w0 ^ t,  w5 = w1 ^ w4,  w6 = w2 ^ w5,  w7 = w3 ^ w6
// rcon cua vong r: 01 02 04 08 10 20 40 80 1b 36 (vong 1..10), tao bang xtime lien tiep.
module aes_key_expand (
    input  wire [127:0] key_in,
    input  wire [7:0]   rcon,
    output wire [127:0] key_out
);
    wire [31:0] w0 = key_in[127:96];
    wire [31:0] w1 = key_in[95:64];
    wire [31:0] w2 = key_in[63:32];
    wire [31:0] w3 = key_in[31:0];

    // RotWord([a0,a1,a2,a3]) = [a1,a2,a3,a0]
    wire [31:0] rot = {w3[23:0], w3[31:24]};

    // SubWord: 4 S-box
    wire [31:0] sub;
    aes_sbox u_s0 (.in(rot[31:24]), .out(sub[31:24]));
    aes_sbox u_s1 (.in(rot[23:16]), .out(sub[23:16]));
    aes_sbox u_s2 (.in(rot[15:8]),  .out(sub[15:8]));
    aes_sbox u_s3 (.in(rot[7:0]),   .out(sub[7:0]));

    wire [31:0] t  = sub ^ {rcon, 24'h000000};
    wire [31:0] w4 = w0 ^ t;
    wire [31:0] w5 = w1 ^ w4;
    wire [31:0] w6 = w2 ^ w5;
    wire [31:0] w7 = w3 ^ w6;

    assign key_out = {w4, w5, w6, w7};
endmodule

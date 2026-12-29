`timescale 1ns/1ps
// aes_inv_round.v - Mot vong giai ma AES theo InvCipher cua FIPS-197 (mach to hop)
//   t   = InvSubBytes(InvShiftRows(s)) ^ round_key
//   out = last ? t : InvMixColumns(t)
// Thu tu khoa vong khi giai ma: 9, 8, ..., 1, 0; last = 1 khi dung khoa vong 0.
module aes_inv_round (
    input  wire [127:0] state_in,
    input  wire [127:0] round_key,
    input  wire         last,
    output wire [127:0] state_out
);
    wire [127:0] isr, isb, imc;
    wire [127:0] t;

    aes_shift_rows  #(.INV(1)) u_isr (.in(state_in), .out(isr));
    aes_sub_bytes   #(.INV(1)) u_isb (.in(isr),      .out(isb));
    assign t = isb ^ round_key;
    aes_mix_columns #(.INV(1)) u_imc (.in(t),        .out(imc));

    assign state_out = last ? t : imc;
endmodule

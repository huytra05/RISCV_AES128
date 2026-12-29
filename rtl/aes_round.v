`timescale 1ns/1ps
// aes_round.v - Mot vong ma hoa AES (mach to hop)
//   out = AddRoundKey( last ? ShiftRows(SubBytes(s))
//                           : MixColumns(ShiftRows(SubBytes(s))), round_key )
// last = 1 o vong 10 (vong cuoi khong co MixColumns).
module aes_round (
    input  wire [127:0] state_in,
    input  wire [127:0] round_key,
    input  wire         last,
    output wire [127:0] state_out
);
    wire [127:0] sb, sr, mc;

    aes_sub_bytes   #(.INV(0)) u_sb (.in(state_in), .out(sb));
    aes_shift_rows  #(.INV(0)) u_sr (.in(sb),       .out(sr));
    aes_mix_columns #(.INV(0)) u_mc (.in(sr),       .out(mc));

    assign state_out = (last ? sr : mc) ^ round_key;
endmodule

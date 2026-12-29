`timescale 1ns/1ps
// aes_mix_columns.v - MixColumns / InvMixColumns cho ca state 128 bit (mach to hop)
// Moi cot gom 4 byte lien tiep: cot c = byte 4c..4c+3 = bit [127-32c -: 32]
// MixColumns    : [02 03 01 01; 01 02 03 01; 01 01 02 03; 03 01 01 02]
// InvMixColumns : [0e 0b 0d 09; 09 0e 0b 0d; 0d 09 0e 0b; 0b 0d 09 0e]
module aes_mix_columns #(
    parameter INV = 0                    // 0 = MixColumns, 1 = InvMixColumns
)(
    input  wire [127:0] in,
    output wire [127:0] out
);
    // xtime(a) = a * 2 trong GF(2^8): dich trai, neu bit 7 = 1 thi XOR 0x1B
    function [7:0] xtime;
        input [7:0] a;
        xtime = {a[6:0], 1'b0} ^ (a[7] ? 8'h1b : 8'h00);
    endfunction

    // Nhan voi cac he so can dung, chi bang xtime va XOR
    function [7:0] mul2;  input [7:0] a; mul2  = xtime(a);                         endfunction
    function [7:0] mul3;  input [7:0] a; mul3  = xtime(a) ^ a;                     endfunction
    function [7:0] mul9;  input [7:0] a; mul9  = xtime(xtime(xtime(a))) ^ a;       endfunction
    function [7:0] mul11; input [7:0] a; mul11 = xtime(xtime(xtime(a)) ^ a) ^ a;   endfunction
    function [7:0] mul13; input [7:0] a; mul13 = xtime(xtime(xtime(a) ^ a)) ^ a;   endfunction
    function [7:0] mul14; input [7:0] a; mul14 = xtime(xtime(xtime(a) ^ a) ^ a);   endfunction

    genvar c;
    generate
        for (c = 0; c < 4; c = c + 1) begin : g_col
            wire [7:0] a0 = in[127-32*c      -: 8];
            wire [7:0] a1 = in[127-32*c - 8  -: 8];
            wire [7:0] a2 = in[127-32*c - 16 -: 8];
            wire [7:0] a3 = in[127-32*c - 24 -: 8];
            if (INV == 0) begin : g_fwd
                assign out[127-32*c -: 32] = {
                    mul2(a0) ^ mul3(a1) ^ a2       ^ a3,
                    a0       ^ mul2(a1) ^ mul3(a2) ^ a3,
                    a0       ^ a1       ^ mul2(a2) ^ mul3(a3),
                    mul3(a0) ^ a1       ^ a2       ^ mul2(a3) };
            end else begin : g_inv
                assign out[127-32*c -: 32] = {
                    mul14(a0) ^ mul11(a1) ^ mul13(a2) ^ mul9(a3),
                    mul9(a0)  ^ mul14(a1) ^ mul11(a2) ^ mul13(a3),
                    mul13(a0) ^ mul9(a1)  ^ mul14(a2) ^ mul11(a3),
                    mul11(a0) ^ mul13(a1) ^ mul9(a2)  ^ mul14(a3) };
            end
        end
    endgenerate
endmodule

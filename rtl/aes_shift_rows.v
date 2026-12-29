`timescale 1ns/1ps
// aes_shift_rows.v - ShiftRows / InvShiftRows: chi la di day, khong ton logic
// State xep theo cot: byte k = s[r][c] voi r = k % 4, c = k / 4
// ShiftRows   : s'[r][c] = s[r][(c + r) % 4]
// InvShiftRows: s'[r][c] = s[r][(c - r + 4) % 4]
module aes_shift_rows #(
    parameter INV = 0
)(
    input  wire [127:0] in,
    output wire [127:0] out
);
    genvar r, c;
    generate
        for (c = 0; c < 4; c = c + 1) begin : g_col
            for (r = 0; r < 4; r = r + 1) begin : g_row
                localparam integer SRC_C = (INV == 0) ? ((c + r) % 4) : ((c - r + 4) % 4);
                assign out[127-8*(r+4*c) -: 8] = in[127-8*(r+4*SRC_C) -: 8];
            end
        end
    endgenerate
endmodule

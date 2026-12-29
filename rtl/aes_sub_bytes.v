`timescale 1ns/1ps
// aes_sub_bytes.v - SubBytes / InvSubBytes: 16 S-box chay song song (mach to hop)
// Quy uoc: byte k (k = 0..15) nam o bit [127-8k -: 8]  (byte 0 = bit [127:120])
module aes_sub_bytes #(
    parameter INV = 0                    // 0 = SubBytes, 1 = InvSubBytes
)(
    input  wire [127:0] in,
    output wire [127:0] out
);
    genvar k;
    generate
        for (k = 0; k < 16; k = k + 1) begin : g_sbox
            if (INV == 0) begin : g_fwd
                aes_sbox     u (.in(in[127-8*k -: 8]), .out(out[127-8*k -: 8]));
            end else begin : g_inv
                aes_inv_sbox u (.in(in[127-8*k -: 8]), .out(out[127-8*k -: 8]));
            end
        end
    endgenerate
endmodule

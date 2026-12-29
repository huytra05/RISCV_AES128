`timescale 1ns/1ps
// aes_mode.v - Lop che do hoat dong cho luong du lieu (NIST SP 800-38A)
//
// mode[2:0]:  0 = ECB ma hoa      1 = ECB giai ma
//             2 = CBC ma hoa      3 = CBC giai ma
//             4 = CTR (ma hoa va giai ma la cung mot phep toan)
//
// Thanh ghi iv dung chung:  CBC -> khoi chuoi (C_{i-1}),  CTR -> bo dem.
//   iv_load (xung) nap iv_in = IV (CBC) hoac bo dem ban dau (CTR). Day cung la lenh "bat dau luong moi".
//
//   CBC ma hoa : C_i = E(P_i ^ iv),  iv <= C_i
//   CBC giai ma: P_i = D(C_i) ^ iv,  iv <= C_i
//   CTR        : O_i = I_i ^ E(iv),  iv <= iv + 1 (mod 2^128)
//
// Giao dien du lieu valid/ready nhu loi AES. Moi lan chi co 1 khoi trong mach
// (CBC ma hoa von khong the song song vi khoi sau can ket qua khoi truoc).
// Tu accept den out_valid: 11 chu ky. Tu START den DONE tai MMIO: 13 chu ky. Chi doi mode, nap khoa, nap IV khi busy = 0.
module aes_mode (
    input  wire         clk,
    input  wire         rst,
    // Cau hinh
    input  wire         key_load,
    input  wire [127:0] key_in,
    output wire         key_ready,
    input  wire         iv_load,
    input  wire [127:0] iv_in,
    input  wire [2:0]   mode,
    output wire         busy,
    // Luong vao
    input  wire         in_valid,
    output wire         in_ready,
    input  wire [127:0] in_data,
    // Luong ra
    output reg          out_valid,
    input  wire         out_ready,
    output reg  [127:0] out_data
);
    localparam ECB_ENC = 3'd0, ECB_DEC = 3'd1, CBC_ENC = 3'd2, CBC_DEC = 3'd3, CTR = 3'd4;
    localparam S_IDLE = 2'd0, S_WAIT = 2'd1, S_OUT = 2'd2;

    reg  [1:0]   st;
    reg  [2:0]   mode_r;      // mode cua khoi dang xu ly
    reg  [127:0] iv;          // khoi chuoi / bo dem
    reg  [127:0] blk;         // khoi dau vao dang xu ly

    // Loi nao xu ly che do nao
    wire use_dec_in  = (mode == ECB_DEC) || (mode == CBC_DEC);

    // ---- Hai loi AES ----
    wire         e_key_ready, d_key_ready;
    wire         e_in_ready,  d_in_ready;
    wire         e_out_valid, d_out_valid;
    wire [127:0] e_out, d_out;
    reg  [127:0] e_in;

    always @(*) begin
        case (mode)
            CBC_ENC: e_in = in_data ^ iv;   // P ^ C_{i-1}
            CTR:     e_in = iv;             // ma hoa bo dem
            default: e_in = in_data;        // ECB
        endcase
    end

    assign key_ready = e_key_ready && d_key_ready;
    assign in_ready  = (st == S_IDLE) && key_ready && !key_load && !iv_load;
    wire   accept    = in_valid && in_ready;

    aes_enc_core u_enc (
        .clk(clk), .rst(rst),
        .key_load(key_load), .key_in(key_in), .key_ready(e_key_ready),
        .in_valid(accept && !use_dec_in), .in_ready(e_in_ready), .in_data(e_in),
        .out_valid(e_out_valid), .out_ready(st == S_WAIT), .out_data(e_out));

    aes_dec_core u_dec (
        .clk(clk), .rst(rst),
        .key_load(key_load), .key_in(key_in), .key_ready(d_key_ready),
        .in_valid(accept && use_dec_in), .in_ready(d_in_ready), .in_data(in_data),
        .out_valid(d_out_valid), .out_ready(st == S_WAIT), .out_data(d_out));

    // ---- Ghep ket qua ----
    wire core_done = (mode_r == ECB_DEC || mode_r == CBC_DEC) ? d_out_valid : e_out_valid;
    reg  [127:0] result;
    always @(*) begin
        case (mode_r)
            ECB_DEC: result = d_out;
            CBC_DEC: result = d_out ^ iv;   // D(C) ^ C_{i-1}
            CTR:     result = e_out ^ blk;  // I ^ E(ctr)
            default: result = e_out;        // ECB_ENC, CBC_ENC
        endcase
    end

    assign busy = (st != S_IDLE);

    always @(posedge clk) begin
        if (rst) begin
            st <= S_IDLE; mode_r <= ECB_ENC; iv <= 128'd0; blk <= 128'd0;
            out_valid <= 1'b0; out_data <= 128'd0;
        end else begin
            case (st)
                S_IDLE: begin
                    if (iv_load) iv <= iv_in;
                    if (accept) begin
                        mode_r <= mode;
                        blk    <= in_data;
                        st     <= S_WAIT;
                    end
                end
                S_WAIT: if (core_done) begin
                    out_data  <= result;
                    out_valid <= 1'b1;
                    case (mode_r)
                        CBC_ENC: iv <= result;          // C_i
                        CBC_DEC: iv <= blk;             // C_i
                        CTR:     iv <= iv + 128'd1;     // tran ff..ff -> 00..00
                        default: ;
                    endcase
                    st <= S_OUT;
                end
                S_OUT: if (out_ready) begin
                    out_valid <= 1'b0;
                    st <= S_IDLE;
                end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule

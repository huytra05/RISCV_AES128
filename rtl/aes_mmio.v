`timescale 1ns / 1ps
// ============================================================================
// aes_mmio - Bo tang toc phan cung AES-128 gan vao bus MMIO cua CPU RISC-V
//            (boc aes_mode: ECB / CBC / CTR, ma hoa + giai ma)
//
//   Dia chi goc 0x1001_0000 (io_bus chon bang io_addr[19:16] = 1).
//   Khoi 128 bit chia thanh 4 word, word 0 = byte 0..3 (byte 0 o bit [31:24]),
//   dung quy uoc cua loi AES: byte 0 cua khoi nam o bit [127:120].
//
//     0x00..0x0C  KEY0..3   (ghi/doc) khoa 128 bit
//     0x10..0x1C  IV0..3    (ghi/doc) IV (CBC) hoac bo dem ban dau (CTR)
//     0x20..0x2C  DIN0..3   (ghi/doc) khoi du lieu vao
//     0x30..0x3C  DOUT0..3  (doc)     khoi ket qua
//     0x40        CTRL      (ghi)     bit0 KEY_LOAD : nap khoa tu KEY0..3
//                                     bit1 IV_LOAD  : nap IV tu IV0..3 (bat dau luong moi)
//                                     bit2 START    : xu ly khoi DIN0..3
//                                     bit[6:4] MODE : 0 ECB ma hoa  1 ECB giai ma
//                                                     2 CBC ma hoa  3 CBC giai ma  4 CTR
//                           (doc)     bit[6:4] = MODE hien tai
//     0x44        STATUS    (doc)     bit0 BUSY      : dang xu ly (gom ca START dang cho)
//                                     bit1 KEY_READY : khoa san sang (giai ma can 10 chu ky
//                                                      tinh khoa vong 10 sau KEY_LOAD)
//                                     bit2 DONE      : DOUT co ket qua moi (START xoa bit nay)
//
//   Cach dung (xem sw/aes_hw.h):
//     ghi KEY0..3, IV0..3 -> CTRL = MODE<<4 | KEY_LOAD | IV_LOAD -> cho KEY_READY
//     moi khoi: ghi DIN0..3 -> CTRL = MODE<<4 | START -> cho DONE -> doc DOUT0..3
//   START co the ghi ngay sau KEY_LOAD: khoi se tu doi den khi khoa san sang.
//
//   Chay cung clock voi CPU (cpu_clk) -> khong can dong bo hoa giua 2 mien clock.
//   Doc thanh ghi la mach to hop (CPU doc o tang MEM giong Data_memory).
// ============================================================================
module aes_mmio (
    input             clk,          // = cpu_clk
    input             rst,          // muc cao, dong bo voi clk
    input             sel,          // io_addr nam trong vung AES
    input             io_wr,
    input             io_rd,
    input      [31:0] io_addr,
    input      [31:0] io_wdata,
    output reg [31:0] io_rdata
);
    localparam A_CTRL = 5'd16, A_STATUS = 5'd17;

    wire [4:0] widx = io_addr[6:2];           // chi so word 0..17
    wire       wr   = sel & io_wr;

    reg  [127:0] key, iv_in, din, dout;
    reg  [2:0]   mode;
    reg          key_load, iv_load;           // xung 1 chu ky
    reg          in_valid;                    // START dang cho loi AES nhan
    reg          done;

    wire         key_ready, busy, in_ready, out_valid;
    wire [127:0] out_data;

    // ---- Ghi thanh ghi ----
    always @(posedge clk) begin
        if (rst) begin
            key <= 128'd0; iv_in <= 128'd0; din <= 128'd0; dout <= 128'd0;
            mode <= 3'd0; key_load <= 1'b0; iv_load <= 1'b0;
            in_valid <= 1'b0; done <= 1'b0;
        end else begin
            key_load <= 1'b0;
            iv_load  <= 1'b0;

            if (wr) begin
                case (widx)
                    5'd0:  key[127:96]   <= io_wdata;
                    5'd1:  key[95:64]    <= io_wdata;
                    5'd2:  key[63:32]    <= io_wdata;
                    5'd3:  key[31:0]     <= io_wdata;
                    5'd4:  iv_in[127:96] <= io_wdata;
                    5'd5:  iv_in[95:64]  <= io_wdata;
                    5'd6:  iv_in[63:32]  <= io_wdata;
                    5'd7:  iv_in[31:0]   <= io_wdata;
                    5'd8:  din[127:96]   <= io_wdata;
                    5'd9:  din[95:64]    <= io_wdata;
                    5'd10: din[63:32]    <= io_wdata;
                    5'd11: din[31:0]     <= io_wdata;
                    A_CTRL: begin
                        mode     <= io_wdata[6:4];
                        key_load <= io_wdata[0];
                        iv_load  <= io_wdata[1];
                        if (io_wdata[2]) begin
                            in_valid <= 1'b1;
                            done     <= 1'b0;
                        end
                    end
                    default: ;
                endcase
            end

            if (in_valid && in_ready) in_valid <= 1'b0;   // loi AES da nhan khoi
            if (out_valid) begin                          // out_ready = 1 luon
                dout <= out_data;
                done <= 1'b1;
            end
        end
    end

    // ---- Loi AES ----
    aes_mode u_aes (
        .clk      (clk),
        .rst      (rst),
        .key_load (key_load),
        .key_in   (key),
        .key_ready(key_ready),
        .iv_load  (iv_load),
        .iv_in    (iv_in),
        .mode     (mode),
        .busy     (busy),
        .in_valid (in_valid),
        .in_ready (in_ready),
        .in_data  (din),
        .out_valid(out_valid),
        .out_ready(1'b1),
        .out_data (out_data)
    );

    // ---- Doc thanh ghi (to hop) ----
    always @(*) begin
        case (widx)
            5'd0:  io_rdata = key[127:96];
            5'd1:  io_rdata = key[95:64];
            5'd2:  io_rdata = key[63:32];
            5'd3:  io_rdata = key[31:0];
            5'd4:  io_rdata = iv_in[127:96];
            5'd5:  io_rdata = iv_in[95:64];
            5'd6:  io_rdata = iv_in[63:32];
            5'd7:  io_rdata = iv_in[31:0];
            5'd8:  io_rdata = din[127:96];
            5'd9:  io_rdata = din[95:64];
            5'd10: io_rdata = din[63:32];
            5'd11: io_rdata = din[31:0];
            5'd12: io_rdata = dout[127:96];
            5'd13: io_rdata = dout[95:64];
            5'd14: io_rdata = dout[63:32];
            5'd15: io_rdata = dout[31:0];
            A_CTRL:   io_rdata = {25'd0, mode, 4'd0};
            A_STATUS: io_rdata = {29'd0, done, key_ready & ~key_load, busy | in_valid};
            default:  io_rdata = 32'd0;
        endcase
    end

    // io_rd khong co tac dung phu (doc khong xoa co)
    wire unused_rd = io_rd;
endmodule

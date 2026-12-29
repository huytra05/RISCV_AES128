`timescale 1ns / 1ps
// ============================================================================
// tb_aes_edge - Kiem thu cac truong hop bien cua aes_mmio + aes_mode:
//   TC1: Nap khoa lien tiep va doc STATUS ngay chu ky ke tiep (KEY_READY phai = 0)
//   TC2: Gop KEY_LOAD | IV_LOAD | START trong cung 1 lenh ghi CTRL
//   TC3: CTR counter wrap-around (FFFF...FFFF -> 0000...0000) tren 2 khoi lien tiep
//   TC4: Reset dong bo giua chung khi dang chay AES, sau do khoi phuc dung
// ============================================================================
module tb_aes_edge;

    reg clk = 1'b0, rst = 1'b1;
    always #5 clk = ~clk;

    reg         wr = 1'b0, rd = 1'b0;
    reg  [31:0] addr = 32'd0, wdata = 32'd0;
    wire [31:0] rdata;

    aes_mmio dut (
        .clk(clk), .rst(rst), .sel(1'b1),
        .io_wr(wr), .io_rd(rd), .io_addr(addr), .io_wdata(wdata), .io_rdata(rdata)
    );

    localparam KEY = 8'h00, IV = 8'h10, DIN = 8'h20, DOUT = 8'h30, CTRL = 8'h40, STATUS = 8'h44;
    localparam [2:0] ECB_ENC = 3'd0, ECB_DEC = 3'd1, CBC_DEC = 3'd3, CTR = 3'd4;

    integer errors = 0;

    task bus_wr(input [7:0] off, input [31:0] d);
        begin
            @(negedge clk); wr = 1'b1; addr = {24'h100100, off}; wdata = d;
            @(posedge clk); #1 wr = 1'b0;
        end
    endtask

    task bus_rd(input [7:0] off, output [31:0] d);
        begin
            @(negedge clk); rd = 1'b1; addr = {24'h100100, off};
            #1 d = rdata;
            @(posedge clk); #1 rd = 1'b0;
        end
    endtask

    task wr128(input [7:0] off, input [127:0] v);
        begin
            bus_wr(off,      v[127:96]);
            bus_wr(off + 4,  v[95:64]);
            bus_wr(off + 8,  v[63:32]);
            bus_wr(off + 12, v[31:0]);
        end
    endtask

    task rd128(input [7:0] off, output [127:0] v);
        reg [31:0] w0, w1, w2, w3;
        begin
            bus_rd(off, w0); bus_rd(off + 4, w1); bus_rd(off + 8, w2); bus_rd(off + 12, w3);
            v = {w0, w1, w2, w3};
        end
    endtask

    task wait_bit(input [31:0] mask, output integer polls);
        reg [31:0] s;
        begin
            polls = 0;
            bus_rd(STATUS, s);
            while (!(s & mask)) begin
                polls = polls + 1;
                if (polls > 200) begin
                    $display("  [FAIL] TIMEOUT cho STATUS & %h", mask);
                    errors = errors + 1;
                    $finish;
                end
                bus_rd(STATUS, s);
            end
        end
    endtask

    task check128(input [127:0] got, input [127:0] exp, input [8*48-1:0] name);
        begin
            if (got === exp)
                $display("  PASS  %0s", name);
            else begin
                $display("  FAIL  %0s: ra %h, mong doi %h", name, got, exp);
                errors = errors + 1;
            end
        end
    endtask

    // Vector chuan FIPS-197 C.1 va NIST SP 800-38A
    localparam [127:0] K1  = 128'h00010203_04050607_08090a0b_0c0d0e0f;
    localparam [127:0] P1  = 128'h00112233_44556677_8899aabb_ccddeeff;
    localparam [127:0] C1  = 128'h69c4e0d8_6a7b0430_d8cdb780_70b4c55a;

    localparam [127:0] K2  = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
    localparam [127:0] P2  = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a;
    localparam [127:0] C2  = 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97; // SP 800-38A F.1.1

    localparam [127:0] IV2 = 128'h00010203_04050607_08090a0b_0c0d0e0f;
    localparam [127:0] CBC_C1 = 128'h7649abac_8119b246_cee98e9b_12e9197d; // SP 800-38A F.2.1

    reg [31:0] st;
    reg [127:0] out, ref_ff, ref_00;
    integer polls;

    initial begin
        repeat (3) @(posedge clk);
        @(negedge clk) rst = 1'b0;

        $display("=== tb_aes_edge ===");

        // ---- TC1: Nap khoa lien tiep, doc STATUS ngay chu ky ke tiep ----
        wr128(KEY, K1);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0001});             // KEY_LOAD K1
        wait_bit(32'h2, polls);
        wr128(DIN, P1);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, out);
        check128(out, C1, "TC1a: K1 ECB enc");

        // Nap ngay K2 va doc STATUS o chu ky ke tiep (0 chu ky dem)
        wr128(KEY, K2);
        bus_wr(CTRL, {25'd0, ECB_DEC, 4'b0001});             // KEY_LOAD K2
        bus_rd(STATUS, st);
        if (st[1] !== 1'b0) begin
            $display("  FAIL  TC1b: KEY_READY van = 1 ngay sau khi ghi KEY_LOAD (STATUS=%h)", st);
            errors = errors + 1;
        end else begin
            $display("  PASS  TC1b: KEY_READY = 0 ngay chu ky ke tiep khi nap khoa moi");
        end
        wait_bit(32'h2, polls);
        $display("  INFO  TC1b: KEY_READY len 1 sau them %0d chu ky doc", polls);

        wr128(DIN, P2);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, out);
        check128(out, C2, "TC1c: K2 ECB enc");

        wr128(DIN, C2);
        bus_wr(CTRL, {25'd0, ECB_DEC, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, out);
        check128(out, P2, "TC1d: K2 ECB dec");

        // ---- TC2: Gop KEY_LOAD | IV_LOAD | START trong 1 lan ghi CTRL ----
        wr128(KEY, K2);
        wr128(IV,  IV2);
        wr128(DIN, CBC_C1);
        bus_wr(CTRL, {25'd0, CBC_DEC, 4'b0111});             // KEY_LOAD | IV_LOAD | START
        bus_rd(STATUS, st);
        if (st[1] !== 1'b0 || st[0] !== 1'b1 || st[2] !== 1'b0) begin
            $display("  FAIL  TC2a: STATUS sau lenh gop khong dung (%h)", st);
            errors = errors + 1;
        end else begin
            $display("  PASS  TC2a: STATUS = BUSY & ~KEY_READY & ~DONE khi gop 3 co");
        end
        wait_bit(32'h4, polls);
        rd128(DOUT, out);
        check128(out, P2, "TC2b: CBC dec gop KEY_LOAD|IV_LOAD|START");

        // ---- TC3: CTR wrap-around FFFF...FFFF -> 0000...0000 ----
        wr128(KEY, K1);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0001});
        wait_bit(32'h2, polls);
        wr128(DIN, 128'hFFFFFFFF_FFFFFFFF_FFFFFFFF_FFFFFFFF);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, ref_ff);

        wr128(DIN, 128'd0);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, ref_00);

        wr128(IV, 128'hFFFFFFFF_FFFFFFFF_FFFFFFFF_FFFFFFFF);
        bus_wr(CTRL, {25'd0, CTR, 4'b0010});                 // IV_LOAD
        wr128(DIN, 128'hA5A5A5A5_5A5A5A5A_12345678_9ABCDEF0);
        bus_wr(CTRL, {25'd0, CTR, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, out);
        check128(out, ref_ff ^ 128'hA5A5A5A5_5A5A5A5A_12345678_9ABCDEF0, "TC3a: CTR tai FFFF...FFFF");

        wr128(DIN, 128'h0F0E0D0C_0B0A0908_07060504_03020100);
        bus_wr(CTRL, {25'd0, CTR, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, out);
        check128(out, ref_00 ^ 128'h0F0E0D0C_0B0A0908_07060504_03020100, "TC3b: CTR tran ve 0000...0000");

        // ---- TC4: Reset dong bo giua chung khi dang xu ly AES ----
        wr128(DIN, C1);
        bus_wr(CTRL, {25'd0, CBC_DEC, 4'b0100});
        repeat (4) @(posedge clk);
        bus_rd(STATUS, st);
        if (st[0] !== 1'b1) begin
            $display("  FAIL  TC4a: BUSY khong bang 1 giua chung (%h)", st);
            errors = errors + 1;
        end
        @(negedge clk) rst = 1'b1;
        repeat (2) @(posedge clk);
        #1;
        bus_rd(STATUS, st);
        rd128(DOUT, out);
        if (st !== 32'd0 || out !== 128'd0) begin
            $display("  FAIL  TC4b: khong xoa STATUS/DOUT sau reset dong bo (st=%h, out=%h)", st, out);
            errors = errors + 1;
        end else begin
            $display("  PASS  TC4b: Reset dong bo xoa sach STATUS va DOUT");
        end
        @(negedge clk) rst = 1'b0;

        wr128(KEY, K1);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0001});
        wait_bit(32'h2, polls);
        wr128(DIN, P1);
        bus_wr(CTRL, {25'd0, ECB_ENC, 4'b0100});
        wait_bit(32'h4, polls);
        rd128(DOUT, out);
        check128(out, C1, "TC4c: Khoi phuc AES dung sau reset dong bo");

        $display("------------------------------------------");
        if (errors == 0) $display(">>> TAT CA TEST PASS <<<");
        else             $display(">>> CO %0d TEST FAIL <<<", errors);
        $finish;
    end
endmodule

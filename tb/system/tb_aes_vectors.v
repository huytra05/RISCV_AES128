`timescale 1ns / 1ps
// ============================================================================
// tb_aes_vectors - Kiem tra bo tang toc aes_mmio bang file vector (NIST CAVP, SP 800-38A,
//                  ngau nhien OpenSSL). Dieu khien aes_mmio qua bus giong het CPU:
//                  ghi KEY/IV/DIN, ghi CTRL, doc STATUS/DOUT.
//
//   +VEC=<file.vec>
//     # <ten nhom>
//     T <mode> <key> <iv> <n>  + n dong  B <in> <out>
//     M <mode> <key> <iv> <in> <out>      Monte Carlo AESAVS 6.4 (1000 khoi):
//         ECB : in[j+1] = out[j]
//         CBC : in[1] = IV, in[j+1] = out[j-1]   (CBC chain trong phan cung)
//         mong doi out[999] = <out>
//   In ket qua tung nhom, ket luan "TAT CA TEST PASS" neu khong co khoi nao sai.
// ============================================================================
module tb_aes_vectors;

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

    // ---------------- Bus (giong lenh sw / lw cua CPU) ----------------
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
            bus_wr(off,      v[127:96]); bus_wr(off + 4, v[95:64]);
            bus_wr(off + 8,  v[63:32]);  bus_wr(off + 12, v[31:0]);
        end
    endtask

    task wait_bit(input [31:0] mask);
        reg [31:0] s;
        integer guard;
        begin
            guard = 0;
            bus_rd(STATUS, s);
            while (!(s & mask)) begin
                bus_rd(STATUS, s);
                guard = guard + 1;
                if (guard > 1000) begin
                    $display("[LOI] TIMEOUT cho STATUS & %h", mask);
                    $finish;
                end
            end
        end
    endtask

    task aes_init(input [2:0] mode, input [127:0] k, input [127:0] v);
        begin
            wr128(KEY, k);
            wr128(IV,  v);
            bus_wr(CTRL, {25'd0, mode, 4'b0011});        // KEY_LOAD | IV_LOAD
            wait_bit(32'h2);                            // KEY_READY
        end
    endtask

    integer cyc = 0;
    always @(posedge clk) cyc <= cyc + 1;

    integer blk_cyc_sum = 0, n_blk = 0, t0;
    task aes_block(input [2:0] mode, input [127:0] din, output [127:0] dout);
        reg [31:0] w0, w1, w2, w3;
        begin
            t0 = cyc;
            wr128(DIN, din);
            bus_wr(CTRL, {25'd0, mode, 4'b0100});        // START
            wait_bit(32'h4);                            // DONE
            bus_rd(DOUT, w0); bus_rd(DOUT + 4, w1); bus_rd(DOUT + 8, w2); bus_rd(DOUT + 12, w3);
            dout = {w0, w1, w2, w3};
            blk_cyc_sum = blk_cyc_sum + (cyc - t0);
            n_blk = n_blk + 1;
        end
    endtask

    // ---------------- Doc file vector ----------------
    reg [8*256-1:0] vec_file;
    reg [8*200-1:0] line;
    reg [8*200-1:0] group;
    integer fd, r, n, j, k;
    integer mode;
    reg [127:0] key, iv, din, dexp, dout, prev1, prev2, nxt;
    reg [7:0]   c;

    integer g_pass = 0, g_fail = 0, t_pass = 0, t_fail = 0, n_groups = 0, shown = 0;
    integer g_blk0 = 0;

    task end_group;
        begin
            if (g_pass + g_fail > 0) begin
                $display("  %-46s %5d phep thu  %5d khoi  %s",
                         group, g_pass + g_fail, n_blk - g_blk0, (g_fail == 0) ? "PASS" : "FAIL");
                if (g_fail) $display("    -> %0d phep thu SAI", g_fail);
            end
            t_pass = t_pass + g_pass; t_fail = t_fail + g_fail;
            g_pass = 0; g_fail = 0; g_blk0 = n_blk;
        end
    endtask

    task check(input [127:0] got, input [127:0] exp, input [8*16-1:0] tag);
        begin
            if (got === exp) g_pass = g_pass + 1;
            else begin
                g_fail = g_fail + 1;
                if (shown < 10) begin
                    $display("    [FAIL] %0s mode %0d key %h: ra %h, mong doi %h", tag, mode, key, got, exp);
                    shown = shown + 1;
                end
            end
        end
    endtask

    initial begin
        if (!$value$plusargs("VEC=%s", vec_file)) $fatal(1, "thieu +VEC=<file.vec>");
        fd = $fopen(vec_file, "r");
        if (fd == 0) $fatal(1, "khong mo duoc %0s", vec_file);
        group = "(khong ten)";

        repeat (3) @(posedge clk);
        @(negedge clk) rst = 1'b0;
        $display("=== tb_aes_vectors: %0s ===", vec_file);

        while (!$feof(fd)) begin
            line = 0;
            r = $fgets(line, fd);
            if (r > 0) begin
                r = $sscanf(line, "%c", c);
                if (c == "#") begin
                    end_group;
                    group = line >> 8;                     // bo ky tu xuong dong
                    n_groups = n_groups + 1;
                end else if (c == "T") begin
                    r = $sscanf(line, "T %d %h %h %d", mode, key, iv, n);
                    aes_init(mode, key, iv);
                    for (j = 0; j < n; j = j + 1) begin
                        line = 0;
                        r = $fgets(line, fd);
                        r = $sscanf(line, "B %h %h", din, dexp);
                        aes_block(mode, din, dout);
                        check(dout, dexp, "KAT");
                    end
                end else if (c == "M") begin
                    r = $sscanf(line, "M %d %h %h %h %h", mode, key, iv, din, dexp);
                    aes_init(mode, key, iv);
                    nxt = din;
                    prev1 = 128'd0;
                    for (k = 0; k < 1000; k = k + 1) begin
                        prev2 = prev1;
                        aes_block(mode, nxt, dout);
                        prev1 = dout;
                        if (mode <= 1) nxt = dout;                    // ECB
                        else           nxt = (k == 0) ? iv : prev2;   // CBC
                    end
                    check(dout, dexp, "MCT");
                end
            end
        end
        end_group;
        $fclose(fd);

        $display("------------------------------------------------------------------");
        $display("  Tong: %0d phep thu, %0d khoi AES, %0d SAI", t_pass + t_fail, n_blk, t_fail);
        if (n_blk > 0)
            $display("  Trung binh %0d chu ky / khoi (ghi DIN + START + cho DONE + doc DOUT)",
                     blk_cyc_sum / n_blk);
        if (t_fail == 0 && t_pass > 0) $display(">>> TAT CA TEST PASS <<<");
        else                           $display(">>> CO %0d TEST FAIL <<<", t_fail);
        $finish;
    end
endmodule

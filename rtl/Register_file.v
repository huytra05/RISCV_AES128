`timescale 1ns / 1ps
module Register_file (
    input  wire        clk,
    input  wire        rst,          // reset dong bo, muc cao

    input  wire [4:0]  read_reg1,
    input  wire [4:0]  read_reg2,
    input  wire [4:0]  write_reg,

    input  wire [31:0] write_data,
    input  wire         reg_write,

    output wire [31:0] read_data1,
    output wire [31:0] read_data2,

    // Cong doc thu 3 de in thanh ghi ra UART (khong dung thi bo trong)
    input  wire [4:0]  dbg_reg,
    output wire [31:0] dbg_data
);

    reg [31:0] registers [0:31];

    integer i;

    assign dbg_data = (dbg_reg == 5'd0) ? 32'd0 : registers[dbg_reg];

    assign read_data1 = (read_reg1 == 5'd0) ? 32'd0 : registers[read_reg1];
    assign read_data2 = (read_reg2 == 5'd0) ? 32'd0 : registers[read_reg2];

    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 32; i = i + 1)
                registers[i] <= 32'd0;
        end
        else if (reg_write && (write_reg != 5'd0)) begin
            registers[write_reg] <= write_data;
        end
    end

endmodule

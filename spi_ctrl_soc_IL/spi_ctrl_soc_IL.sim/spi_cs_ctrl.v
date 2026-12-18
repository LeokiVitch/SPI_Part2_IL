`timescale 1ns/1ps

module spi_cs_ctrl (
    input  wire sys_clk,
    input  wire sys_rst_n,
    input  wire assert_cs,
    input  wire deassert_cs,
    output reg  cs_n
);
    always @(posedge sys_clk) begin
        if (!sys_rst_n || deassert_cs)
            cs_n <= 1'b1;
        else if (assert_cs)
            cs_n <= 1'b0;
    end
endmodule

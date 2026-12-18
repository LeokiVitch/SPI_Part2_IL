`timescale 1ns/1ps

module spi_clk_div (
    input  wire       sys_clk,
    input  wire       sys_rst_n,
    input  wire [7:0] clk_div,
    input  wire       en,
    output wire       fall_en,
    output wire       rise_en
);
    reg [7:0] counter;
    reg       phase;
    reg       fall_pulse;
    reg       rise_pulse;

    // Drop any pending pulse as soon as the FSM disables the divider.
    assign fall_en = en & fall_pulse;
    assign rise_en = en & rise_pulse;

    always @(posedge sys_clk) begin
        if (!sys_rst_n || !en) begin
            counter    <= 8'd0;
            phase      <= 1'b0;
            fall_pulse <= 1'b0;
            rise_pulse <= 1'b0;
        end else if (counter >= clk_div) begin
            counter    <= 8'd0;
            phase      <= ~phase;
            fall_pulse <= ~phase;
            rise_pulse <= phase;
        end else begin
            counter    <= counter + 8'd1;
            fall_pulse <= 1'b0;
            rise_pulse <= 1'b0;
        end
    end
endmodule

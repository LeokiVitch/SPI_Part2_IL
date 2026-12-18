`timescale 1ns/1ps

module spi_fsm (
    input  wire sys_clk,
    input  wire sys_rst_n,
    input  wire spi_en,
    input  wire start,
    input  wire fall_en,
    input  wire rise_en,
    output reg  sclk,
    output wire clk_div_en,
    output reg  load,
    output wire latch_rx,
    output reg  assert_cs,
    output wire deassert_cs,
    output wire busy,
    output wire done
);
    localparam [1:0] IDLE     = 2'd0;
    localparam [1:0] TRANSFER = 2'd1;
    localparam [1:0] DONE     = 2'd2;

    reg [1:0] state;
    reg [4:0] bit_count;

    assign clk_div_en  = (state == TRANSFER);
    assign busy        = clk_div_en || done;
    assign done        = (state == DONE);
    assign deassert_cs = done;
    assign latch_rx    = done;

    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            state     <= IDLE;
            bit_count <= 5'd0;
            sclk      <= 1'b1;
            load      <= 1'b0;
            assert_cs <= 1'b0;
        end else begin
            load      <= 1'b0;
            assert_cs <= 1'b0;

            case (state)
                IDLE: begin
                    sclk <= 1'b1;
                    if (start && spi_en) begin
                        bit_count <= 5'd0;
                        load      <= 1'b1;
                        assert_cs <= 1'b1;
                        state     <= TRANSFER;
                    end
                end

                TRANSFER: begin
                    if (rise_en) begin
                        sclk      <= 1'b1;
                        bit_count <= bit_count + 5'd1;
                        // The 16th sample arrives when 15 bits have been counted.
                        // DONE issues latch_rx for the following sys_clk edge.
                        if (bit_count == 5'd15)
                            state <= DONE;
                    end else if (fall_en) begin
                        sclk <= 1'b0;
                    end
                end

                DONE: begin
                    sclk  <= 1'b1;
                    state <= IDLE;
                end

                default: begin
                    state     <= IDLE;
                    bit_count <= 5'd0;
                    sclk      <= 1'b1;
                end
            endcase
        end
    end
endmodule

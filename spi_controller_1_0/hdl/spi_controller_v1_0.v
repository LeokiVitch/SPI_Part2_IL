`timescale 1ns/1ps

module spi_controller_v1_0 #(
    parameter integer C_S00_AXI_DATA_WIDTH = 32,
    parameter integer C_S00_AXI_ADDR_WIDTH = 5,
    // The lab's verification section specifies this revision.
    parameter [31:0] FPGA_REV_VALUE = 32'h5200_0006
) (
    output wire sclk,
    output wire cs_n,
    output wire mosi,
    input  wire miso,

    input  wire                               s00_axi_aclk,
    input  wire                               s00_axi_aresetn,
    input  wire [C_S00_AXI_ADDR_WIDTH-1:0]     s00_axi_awaddr,
    input  wire [2:0]                         s00_axi_awprot,
    input  wire                               s00_axi_awvalid,
    output wire                               s00_axi_awready,
    input  wire [C_S00_AXI_DATA_WIDTH-1:0]     s00_axi_wdata,
    input  wire [(C_S00_AXI_DATA_WIDTH/8)-1:0] s00_axi_wstrb,
    input  wire                               s00_axi_wvalid,
    output wire                               s00_axi_wready,
    output wire [1:0]                         s00_axi_bresp,
    output wire                               s00_axi_bvalid,
    input  wire                               s00_axi_bready,
    input  wire [C_S00_AXI_ADDR_WIDTH-1:0]     s00_axi_araddr,
    input  wire [2:0]                         s00_axi_arprot,
    input  wire                               s00_axi_arvalid,
    output wire                               s00_axi_arready,
    output wire [C_S00_AXI_DATA_WIDTH-1:0]     s00_axi_rdata,
    output wire [1:0]                         s00_axi_rresp,
    output wire                               s00_axi_rvalid,
    input  wire                               s00_axi_rready
);
    spi_controller_v1_0_S00_AXI #(
        .C_S_AXI_DATA_WIDTH(C_S00_AXI_DATA_WIDTH),
        .C_S_AXI_ADDR_WIDTH(C_S00_AXI_ADDR_WIDTH),
        .FPGA_REV_VALUE(FPGA_REV_VALUE)
    ) spi_controller_v1_0_S00_AXI_inst (
        .sclk(sclk), .cs_n(cs_n), .mosi(mosi), .miso(miso),
        .S_AXI_ACLK(s00_axi_aclk),
        .S_AXI_ARESETN(s00_axi_aresetn),
        .S_AXI_AWADDR(s00_axi_awaddr), .S_AXI_AWPROT(s00_axi_awprot),
        .S_AXI_AWVALID(s00_axi_awvalid), .S_AXI_AWREADY(s00_axi_awready),
        .S_AXI_WDATA(s00_axi_wdata), .S_AXI_WSTRB(s00_axi_wstrb),
        .S_AXI_WVALID(s00_axi_wvalid), .S_AXI_WREADY(s00_axi_wready),
        .S_AXI_BRESP(s00_axi_bresp), .S_AXI_BVALID(s00_axi_bvalid),
        .S_AXI_BREADY(s00_axi_bready),
        .S_AXI_ARADDR(s00_axi_araddr), .S_AXI_ARPROT(s00_axi_arprot),
        .S_AXI_ARVALID(s00_axi_arvalid), .S_AXI_ARREADY(s00_axi_arready),
        .S_AXI_RDATA(s00_axi_rdata), .S_AXI_RRESP(s00_axi_rresp),
        .S_AXI_RVALID(s00_axi_rvalid), .S_AXI_RREADY(s00_axi_rready)
    );
endmodule

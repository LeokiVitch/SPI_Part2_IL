`timescale 1ns/1ps

module spi_controller_v1_0_S00_AXI #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 5,
    parameter [31:0] FPGA_REV_VALUE = 32'h5200_0006
) (
    output wire sclk,
    output wire cs_n,
    output wire mosi,
    input  wire miso,

    input  wire                             S_AXI_ACLK,
    input  wire                             S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]     S_AXI_AWADDR,
    input  wire [2:0]                       S_AXI_AWPROT,
    input  wire                             S_AXI_AWVALID,
    output wire                             S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0]     S_AXI_WDATA,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input  wire                             S_AXI_WVALID,
    output wire                             S_AXI_WREADY,
    output wire [1:0]                       S_AXI_BRESP,
    output reg                              S_AXI_BVALID,
    input  wire                             S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]     S_AXI_ARADDR,
    input  wire [2:0]                       S_AXI_ARPROT,
    input  wire                             S_AXI_ARVALID,
    output wire                             S_AXI_ARREADY,
    output reg  [C_S_AXI_DATA_WIDTH-1:0]     S_AXI_RDATA,
    output wire [1:0]                       S_AXI_RRESP,
    output reg                              S_AXI_RVALID,
    input  wire                             S_AXI_RREADY
);
    localparam [C_S_AXI_ADDR_WIDTH-1:0] FPGA_REV_REG    = 'h00;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] SW_RST_REG      = 'h04;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] SPI_CTRL_REG    = 'h08;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] SPI_STATUS_REG  = 'h0C;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] SPI_TX_REG      = 'h10;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] SPI_RX_REG      = 'h14;
    localparam [C_S_AXI_ADDR_WIDTH-1:0] SPI_CLK_DIV_REG = 'h18;

    reg aw_pending;
    reg w_pending;
    reg [C_S_AXI_ADDR_WIDTH-1:0] awaddr;
    reg [C_S_AXI_DATA_WIDTH-1:0] wdata;
    reg [(C_S_AXI_DATA_WIDTH/8)-1:0] wstrb;
    wire write_commit;
    wire slv_reg_rden;

    reg        spi_en;
    reg [7:0]  clk_div;
    reg        start;
    reg        sw_rst;
    wire       spi_rst_n;
    reg [15:0] tx_data;
    wire       busy;
    wire       done;
    reg        capture_rx;
    reg        done_latched;
    wire [15:0] rx_data_wire;
    reg  [15:0] rx_data_latched;

    // AXI address and data channels can arrive in either order.
    assign S_AXI_AWREADY = S_AXI_ARESETN && !aw_pending && !S_AXI_BVALID;
    assign S_AXI_WREADY  = S_AXI_ARESETN && !w_pending && !S_AXI_BVALID;
    assign S_AXI_BRESP   = 2'b00;
    assign write_commit  = aw_pending && w_pending;

    assign S_AXI_ARREADY = S_AXI_ARESETN && !S_AXI_RVALID;
    assign S_AXI_RRESP   = 2'b00;
    assign slv_reg_rden  = S_AXI_ARVALID && S_AXI_ARREADY;
    assign spi_rst_n     = S_AXI_ARESETN && !sw_rst;

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            aw_pending   <= 1'b0;
            w_pending    <= 1'b0;
            awaddr       <= 0;
            wdata        <= 0;
            wstrb        <= 0;
            S_AXI_BVALID <= 1'b0;
            spi_en       <= 1'b0;
            clk_div      <= 8'h00;
            start        <= 1'b0;
            sw_rst       <= 1'b0;
            tx_data      <= 16'h0000;
        end else begin
            start  <= 1'b0;
            sw_rst <= 1'b0;

            if (S_AXI_AWREADY && S_AXI_AWVALID) begin
                aw_pending <= 1'b1;
                awaddr     <= S_AXI_AWADDR;
            end
            if (S_AXI_WREADY && S_AXI_WVALID) begin
                w_pending <= 1'b1;
                wdata     <= S_AXI_WDATA;
                wstrb     <= S_AXI_WSTRB;
            end
            if (S_AXI_BVALID && S_AXI_BREADY)
                S_AXI_BVALID <= 1'b0;

            if (write_commit) begin
                aw_pending   <= 1'b0;
                w_pending    <= 1'b0;
                S_AXI_BVALID <= 1'b1;
                case (awaddr)
                    SW_RST_REG: begin
                        if (wstrb[0])
                            sw_rst <= wdata[0];
                    end
                    SPI_CTRL_REG: begin
                        if (wstrb[0]) begin
                            spi_en <= wdata[1];
                            // Drop requests written during BUSY, even on its last cycle.
                            start  <= wdata[0] && !busy;
                        end
                    end
                    SPI_TX_REG: begin
                        if (wstrb[0])
                            tx_data[7:0] <= wdata[7:0];
                        if (wstrb[1])
                            tx_data[15:8] <= wdata[15:8];
                    end
                    SPI_CLK_DIV_REG: begin
                        if (wstrb[0])
                            clk_div <= wdata[7:0];
                    end
                    default: begin end
                endcase
            end
        end
    end

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_RVALID <= 1'b0;
            S_AXI_RDATA  <= 0;
        end else if (slv_reg_rden) begin
            S_AXI_RVALID <= 1'b1;
            case (S_AXI_ARADDR)
                FPGA_REV_REG:    S_AXI_RDATA <= FPGA_REV_VALUE;
                SW_RST_REG:      S_AXI_RDATA <= 32'h0000_0000;
                SPI_CTRL_REG:    S_AXI_RDATA <= {30'b0, spi_en, 1'b0};
                SPI_STATUS_REG:  S_AXI_RDATA <= {30'b0, done_latched, busy};
                SPI_TX_REG:      S_AXI_RDATA <= {16'b0, tx_data};
                SPI_RX_REG:      S_AXI_RDATA <= {16'b0, rx_data_latched};
                SPI_CLK_DIV_REG: S_AXI_RDATA <= {24'b0, clk_div};
                default:         S_AXI_RDATA <= 32'h0000_0000;
            endcase
        end else if (S_AXI_RVALID && S_AXI_RREADY) begin
            S_AXI_RVALID <= 1'b0;
        end
    end

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN || sw_rst) begin
            capture_rx      <= 1'b0;
            done_latched    <= 1'b0;
            rx_data_latched <= 16'h0000;
        end else begin
            // The Part 1 shift register updates rx_data as DONE ends.
            capture_rx <= done;
            if (capture_rx) begin
                rx_data_latched <= rx_data_wire;
                done_latched    <= 1'b1;
            end else if (slv_reg_rden && S_AXI_ARADDR == SPI_STATUS_REG) begin
                done_latched <= 1'b0;
            end
        end
    end

    spi_master master (
        .sys_clk(S_AXI_ACLK), .sys_rst_n(spi_rst_n),
        .spi_en(spi_en), .clk_div(clk_div), .start(start),
        .tx_data(tx_data), .miso(miso), .cs_n(cs_n),
        .sclk(sclk), .mosi(mosi), .rx_data(rx_data_wire),
        .busy(busy), .done(done)
    );
endmodule

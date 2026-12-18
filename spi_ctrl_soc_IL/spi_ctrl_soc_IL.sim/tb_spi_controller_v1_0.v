`timescale 1ns/1ps

module tb_spi_controller_v1_0;
    localparam [4:0] REV_REG    = 5'h00;
    localparam [4:0] SW_RST_REG = 5'h04;
    localparam [4:0] CTRL_REG   = 5'h08;
    localparam [4:0] STATUS_REG = 5'h0C;
    localparam [4:0] TX_REG     = 5'h10;
    localparam [4:0] RX_REG     = 5'h14;
    localparam [4:0] DIV_REG    = 5'h18;
    localparam [31:0] EXPECTED_REVISION = 32'h5200_0006;

    reg aclk = 1'b0;
    reg aresetn = 1'b0;
    reg [4:0] awaddr = 0;
    reg awvalid = 1'b0;
    wire awready;
    reg [31:0] wdata = 0;
    reg [3:0] wstrb = 0;
    reg wvalid = 1'b0;
    wire wready;
    wire [1:0] bresp;
    wire bvalid;
    reg bready = 1'b0;
    reg [4:0] araddr = 0;
    reg arvalid = 1'b0;
    wire arready;
    wire [31:0] rdata;
    wire [1:0] rresp;
    wire rvalid;
    reg rready = 1'b0;

    wire sclk;
    wire cs_n;
    wire mosi;
    reg miso = 1'b0;

    reg [15:0] peripheral_word = 16'h1940;
    reg [15:0] expected_mosi = 16'h0000;
    integer frame_count = 0;
    integer falling_edges = 0;
    integer sampled_bits = 0;
    time cs_asserted_at;
    time last_sclk_edge;
    reg previous_start = 1'b0;
    reg previous_sw_rst = 1'b0;

    spi_controller_v1_0 dut (
        .sclk(sclk), .cs_n(cs_n), .mosi(mosi), .miso(miso),
        .s00_axi_aclk(aclk), .s00_axi_aresetn(aresetn),
        .s00_axi_awaddr(awaddr), .s00_axi_awprot(3'b000),
        .s00_axi_awvalid(awvalid), .s00_axi_awready(awready),
        .s00_axi_wdata(wdata), .s00_axi_wstrb(wstrb),
        .s00_axi_wvalid(wvalid), .s00_axi_wready(wready),
        .s00_axi_bresp(bresp), .s00_axi_bvalid(bvalid), .s00_axi_bready(bready),
        .s00_axi_araddr(araddr), .s00_axi_arprot(3'b000),
        .s00_axi_arvalid(arvalid), .s00_axi_arready(arready),
        .s00_axi_rdata(rdata), .s00_axi_rresp(rresp),
        .s00_axi_rvalid(rvalid), .s00_axi_rready(rready)
    );

    wire busy    = dut.spi_controller_v1_0_S00_AXI_inst.busy;
    wire start   = dut.spi_controller_v1_0_S00_AXI_inst.start;
    wire sw_rst  = dut.spi_controller_v1_0_S00_AXI_inst.sw_rst;
    wire done_latched = dut.spi_controller_v1_0_S00_AXI_inst.done_latched;

    always #10 aclk = ~aclk;

    task check;
        input condition;
        input [8*112-1:0] message;
        begin
            if (condition !== 1'b1) begin
                $display("FAIL tb_spi_controller_v1_0 @ %0t: %0s", $time, message);
                $finish;
            end
        end
    endtask

    task tick;
        begin
            @(posedge aclk);
            #1;
        end
    endtask

    task send_write_address;
        input [4:0] address;
        begin
            @(negedge aclk);
            awaddr = address;
            awvalid = 1'b1;
            @(posedge aclk);
            while (awready !== 1'b1)
                @(posedge aclk);
            @(negedge aclk);
            awvalid = 1'b0;
        end
    endtask

    task send_write_data;
        input [31:0] data;
        input [3:0] strobes;
        begin
            @(negedge aclk);
            wdata = data;
            wstrb = strobes;
            wvalid = 1'b1;
            @(posedge aclk);
            while (wready !== 1'b1)
                @(posedge aclk);
            @(negedge aclk);
            wvalid = 1'b0;
        end
    endtask

    task axi_write;
        input [4:0] address;
        input [31:0] data;
        input [3:0] strobes;
        input data_first;
        begin
            // Exercise independent address and data handshakes.
            if (data_first) begin
                send_write_data(data, strobes);
                send_write_address(address);
            end else begin
                send_write_address(address);
                send_write_data(data, strobes);
            end

            // Leave BREADY low temporarily to test response backpressure.
            wait (bvalid === 1'b1);
            repeat (2) begin
                tick;
                check(bvalid && bresp == 2'b00, "Write response must hold until BREADY");
            end
            @(negedge aclk);
            bready = 1'b1;
            tick;
            check(!bvalid, "Write response must retire on a handshake");
            @(negedge aclk);
            bready = 1'b0;
        end
    endtask

    task axi_read_expect;
        input [4:0] address;
        input [31:0] expected;
        begin
            @(negedge aclk);
            araddr = address;
            arvalid = 1'b1;
            @(posedge aclk);
            while (arready !== 1'b1)
                @(posedge aclk);
            @(negedge aclk);
            arvalid = 1'b0;

            wait (rvalid === 1'b1);
            repeat (2) begin
                tick;
                if (rdata !== expected)
                    $display("  offset 0x%02h: expected 0x%08h, got 0x%08h",
                             address, expected, rdata);
                check(rvalid && rresp == 2'b00 && rdata === expected,
                      "Incorrect AXI read or response changed before RREADY");
            end
            @(negedge aclk);
            rready = 1'b1;
            tick;
            check(!rvalid, "Read response must retire on a handshake");
            @(negedge aclk);
            rready = 1'b0;
        end
    endtask

    always @(posedge aclk) begin
        if (aresetn) begin
            check(!(start && previous_start), "START must be a one-cycle pulse");
            check(!(sw_rst && previous_sw_rst), "SW_RST must be a one-cycle pulse");
        end
        previous_start <= start && aresetn;
        previous_sw_rst <= sw_rst && aresetn;
    end

    always @(negedge cs_n) begin
        if (aresetn) begin
            check(sclk && busy, "CS must assert with SCLK idle high");
            cs_asserted_at = $time;
            falling_edges = 0;
            sampled_bits = 0;
            frame_count = frame_count + 1;
        end
    end

    always @(negedge sclk) begin
        if (aresetn) begin
            check(!cs_n && $time > cs_asserted_at && falling_edges < 16,
                  "Unexpected falling edge or insufficient CS setup");
            if (falling_edges > 0)
                check($time - last_sclk_edge == 140, "SCLK high phase must be 140 ns");
            miso = peripheral_word[15 - falling_edges];
            falling_edges = falling_edges + 1;
            last_sclk_edge = $time;
        end
    end

    always @(posedge sclk) begin
        if (aresetn) begin
            check(!cs_n && falling_edges == sampled_bits + 1 && sampled_bits < 16,
                  "Unexpected rising edge or wrong edge order");
            check($time - last_sclk_edge == 140, "SCLK low phase must be 140 ns");
            check(mosi == expected_mosi[15 - sampled_bits], "Wrong MOSI bit or bit order");
            sampled_bits = sampled_bits + 1;
            last_sclk_edge = $time;
        end
    end

    always @(posedge cs_n) begin
        if (aresetn)
            check(sclk && falling_edges == 16 && sampled_bits == 16 && $time > last_sclk_edge,
                  "CS must release after the 16th rising edge");
    end

    initial begin
        repeat (5) tick;
        @(negedge aclk);
        aresetn = 1'b1;
        tick;
        check(cs_n && sclk && !busy, "SPI must be idle after hardware reset");

        axi_read_expect(REV_REG, EXPECTED_REVISION);
        axi_read_expect(SW_RST_REG, 0);
        axi_read_expect(CTRL_REG, 0);
        axi_read_expect(STATUS_REG, 0);
        axi_read_expect(TX_REG, 0);
        axi_read_expect(RX_REG, 0);
        axi_read_expect(DIV_REG, 0);

        axi_write(REV_REG, 32'hFFFF_FFFF, 4'hF, 1'b0);
        axi_write(STATUS_REG, 32'hFFFF_FFFF, 4'hF, 1'b0);
        axi_write(RX_REG, 32'hFFFF_FFFF, 4'hF, 1'b0);
        axi_read_expect(REV_REG, EXPECTED_REVISION);
        axi_read_expect(STATUS_REG, 0);
        axi_read_expect(RX_REG, 0);

        axi_write(DIV_REG, 32'hFFFF_FF06, 4'hF, 1'b1);
        axi_read_expect(DIV_REG, 32'h0000_0006);
        axi_write(TX_REG, 32'hFFFF_A500, 4'hF, 1'b0);
        axi_write(TX_REG, 32'hFFFF_00C3, 4'h1, 1'b1);
        axi_read_expect(TX_REG, 32'h0000_A5C3);
        axi_write(TX_REG, 0, 4'hF, 1'b0);
        axi_read_expect(TX_REG, 0);

        axi_write(CTRL_REG, 32'hFFFF_FFFF, 4'hF, 1'b0);
        axi_read_expect(STATUS_REG, 32'h0000_0001);
        axi_read_expect(CTRL_REG, 32'h0000_0002);
        // A second START during this frame must be ignored.
        axi_write(CTRL_REG, 32'h0000_0003, 4'hF, 1'b1);
        @(posedge cs_n);
        repeat (2) tick;
        check(!busy && frame_count == 1, "Expected one completed frame");
        axi_read_expect(RX_REG, 32'h0000_1940);
        axi_read_expect(STATUS_REG, 32'h0000_0002);
        axi_read_expect(STATUS_REG, 32'h0000_0000);

        axi_write(CTRL_REG, 0, 4'hF, 1'b0);
        axi_write(CTRL_REG, 1, 4'hF, 1'b0);
        repeat (20) begin
            tick;
            check(!busy && cs_n && sclk && frame_count == 1,
                  "START while disabled must leave the bus idle");
        end
        axi_read_expect(STATUS_REG, 0);

        // Use a frame with bit 0 set to catch latching the receive data early.
        peripheral_word = 16'h963B;
        expected_mosi = 16'hA5C3;
        axi_write(TX_REG, 32'h0000_A5C3, 4'hF, 1'b0);
        axi_write(CTRL_REG, 32'h0000_0003, 4'hF, 1'b0);
        @(posedge cs_n);
        // Read status on the RX capture edge. Completion wins over the clear.
        axi_read_expect(STATUS_REG, 0);
        check(done_latched && frame_count == 2, "Second frame must leave DONE latched");
        axi_read_expect(RX_REG, 32'h0000_963B);

        axi_write(SW_RST_REG, 32'hFFFF_FFFF, 4'hF, 1'b1);
        axi_read_expect(SW_RST_REG, 0);
        axi_read_expect(STATUS_REG, 0);
        axi_read_expect(RX_REG, 0);
        axi_read_expect(CTRL_REG, 32'h0000_0002);
        axi_read_expect(DIV_REG, 32'h0000_0006);
        axi_read_expect(TX_REG, 32'h0000_A5C3);
        check(cs_n && sclk, "SPI must be idle after software reset");

        $display("PASS tb_spi_controller_v1_0");
        $finish;
    end

    initial begin
        #50000;
        check(1'b0, "Timed out waiting for an AXI or SPI event");
    end
endmodule

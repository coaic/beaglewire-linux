// SPDX-License-Identifier: GPL-2.0-only
// BeagleWire self-test: the LEDs count until word 0 is written over GPMC,
// then show its low four bits. 32 words of 16-bit memory at the bus base.
`default_nettype none

module selftest_ram #(parameter TARGET = "ICE40") (
    input  wire        clk,
    output wire [3:0]  led,
    inout  wire [15:0] gpmc_ad,
    input  wire gpmc_advn, gpmc_csn1, gpmc_wein, gpmc_oen, gpmc_clk
);
    wire [4:0]  addr;
    wire [15:0] wdata;
    reg  [15:0] rdata = 0;
    wire        wr, stb, cyc;

    gpmc_to_wishbone #(.ADDR_WIDTH(5), .DATA_WIDTH(16), .TARGET(TARGET)) bridge (
        .clk(clk), .reset(1'b1),
        .gpmc_ad(gpmc_ad), .gpmc_clk(gpmc_clk), .gpmc_advn(gpmc_advn),
        .gpmc_csn1(gpmc_csn1), .gpmc_wein(gpmc_wein), .gpmc_oen(gpmc_oen),
        .wbm_readdata(rdata), .wbm_writedata(wdata), .wbm_address(addr),
        .wbm_write(wr), .wbm_strobe(stb), .wbm_cycle(cyc), .wbm_ack(cyc));

    // Address and data cross clock domains bit by bit, so write once, two
    // clocks after the strobe, when they have settled.
    reg [2:0]  wr_d = 0;
    reg [15:0] mem [0:31];
    reg [3:0]  word0 = 0;
    reg        written = 0;
    reg [27:0] count = 0;

    always @(posedge clk) begin
        count <= count + 1;
        wr_d  <= {wr_d[1:0], wr & stb};
        if (wr_d[1] & ~wr_d[2]) begin
            mem[addr] <= wdata;
            if (addr == 0) begin
                word0   <= wdata[3:0];
                written <= 1;
            end
        end
        rdata <= mem[addr];
    end

    assign led = written ? word0 : count[27:24];
endmodule

module top (
    input  wire        clk,
    output wire [3:0]  led,
    inout  wire [15:0] gpmc_ad,
    input  wire gpmc_advn, gpmc_csn1, gpmc_wein, gpmc_oen, gpmc_clk
);
    selftest_ram ram (.clk(clk), .led(led), .gpmc_ad(gpmc_ad),
        .gpmc_advn(gpmc_advn), .gpmc_csn1(gpmc_csn1), .gpmc_wein(gpmc_wein),
        .gpmc_oen(gpmc_oen), .gpmc_clk(gpmc_clk));
endmodule

// SPDX-License-Identifier: GPL-2.0-only
// BeagleBone memory bus -> Wishbone -> ID register and 7-segment display.
`default_nettype none

module top #(parameter TARGET = "ICE40", SCAN = 15, STEP = 50_000_000) (
    input  wire        clk,
    output wire [3:0]  led,
    output wire [6:0]  seg,
    output wire        digit,
    inout  wire [15:0] gpmc_ad,
    input  wire gpmc_advn, gpmc_csn1, gpmc_wein, gpmc_oen, gpmc_clk
);
    localparam N = 2, AW = 8;

    wire [AW-1:0] b_adr, adr;
    wire [15:0]   b_wdata, b_rdata, wdata, rdata;
    wire          b_we, b_stb, stb, we, ack;

    gpmc_to_wishbone #(.ADDR_WIDTH(AW), .DATA_WIDTH(16), .TARGET(TARGET)) bridge (
        .clk(clk), .reset(1'b1),
        .gpmc_ad(gpmc_ad), .gpmc_clk(gpmc_clk), .gpmc_advn(gpmc_advn),
        .gpmc_csn1(gpmc_csn1), .gpmc_wein(gpmc_wein), .gpmc_oen(gpmc_oen),
        .wbm_readdata(b_rdata), .wbm_writedata(b_wdata), .wbm_address(b_adr),
        .wbm_write(b_we), .wbm_strobe(b_stb), .wbm_cycle(), .wbm_ack(1'b1));

    wb_single #(.AW(AW)) single (.clk(clk),
        .b_stb(b_stb), .b_we(b_we), .b_adr(b_adr), .b_wdata(b_wdata), .b_rdata(b_rdata),
        .stb(stb), .we(we), .adr(adr), .wdata(wdata), .rdata(rdata), .ack(ack));

    wire [N-1:0]    s_stb, s_ack;
    wire [N*16-1:0] s_rdata;
    wb_intercon #(.N(N), .AW(AW)) bus (.stb(stb), .adr(adr), .rdata(rdata),
        .ack(ack), .s_stb(s_stb), .s_rdata(s_rdata), .s_ack(s_ack));

    // Peripheral 0: the ID, at address 0.
    assign s_ack[0]      = s_stb[0];
    assign s_rdata[15:0] = adr[3:0] == 0 ? 16'hBE41 : 16'h0;

    wire [7:0] value;
    wire [6:0] seg_out;
    wire       digit_out, drive;
    wb_seven_segment #(.SCAN(SCAN), .STEP(STEP)) display (
        .clk(clk), .stb(s_stb[1]), .we(we), .adr(adr[3:0]),
        .wdata(wdata), .rdata(s_rdata[16 +: 16]), .ack(s_ack[1]),
        .value(value), .drive(drive), .seg(seg_out), .digit(digit_out));

    // Undriven until software asks for it, in case the module is in the wrong
    // way up and these pins are connected to its supply.
    assign seg   = drive ? seg_out   : 7'bz;
    assign digit = drive ? digit_out : 1'bz;
    assign led   = value[3:0];
endmodule

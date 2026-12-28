// SPDX-License-Identifier: GPL-2.0-only
// BeagleBone memory bus -> Wishbone -> ID register and HDMI test patterns.
`default_nettype none

module top #(parameter TARGET = "ICE40") (
    input  wire        clk,
    output wire [3:0]  led,
    output wire [3:0]  red, green, blue,
    output wire        hdmi_clk, hdmi_de, hdmi_hsync, hdmi_vsync,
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
    assign s_rdata[15:0] = adr[3:0] == 0 ? 16'hBE42 : 16'h0;

    wire [11:0] rgb;
    wire [15:0] frames;
    wire drive, pclk, de, hsync, vsync;
    wb_video video (.clk(clk), .stb(s_stb[1]), .we(we), .adr(adr[3:0]),
        .wdata(wdata), .rdata(s_rdata[16 +: 16]), .ack(s_ack[1]),
        .drive(drive), .rgb(rgb), .pclk(pclk), .de(de), .hsync(hsync), .vsync(vsync),
        .frames(frames));

    // Undriven until software asks for it, in case the module is in the wrong
    // way up and these pins are connected to its supply.
    assign {red, green, blue} = drive ? rgb : 12'bz;
    assign {hdmi_clk, hdmi_de, hdmi_hsync, hdmi_vsync} =
        drive ? {pclk, de, hsync, vsync} : 4'bz;

    // Counts frames, about one step every half second.
    assign led = frames[8:5];
endmodule

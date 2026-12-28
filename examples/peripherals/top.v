// SPDX-License-Identifier: GPL-2.0-only
// BeagleBone memory bus -> Wishbone -> system, GPIO, PWM and UART.
// To add a peripheral: raise N, and connect it as number N-1.
`default_nettype none

module top #(parameter TARGET = "ICE40") (
    input  wire        clk,
    output wire [3:0]  led,
    input  wire [1:0]  btn, sw,
    output wire        uart_tx,
    input  wire        uart_rx,
    inout  wire [15:0] gpmc_ad,
    input  wire gpmc_advn, gpmc_csn1, gpmc_wein, gpmc_oen, gpmc_clk
);
    localparam N = 4, AW = 8;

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

    wire [3:0] pwm;
    wire tx, tx_enable;

    wb_system system (.clk(clk), .stb(s_stb[0]), .we(we), .adr(adr[3:0]),
        .wdata(wdata), .rdata(s_rdata[0*16 +: 16]), .ack(s_ack[0]));
    wb_gpio gpio (.clk(clk), .stb(s_stb[1]), .we(we), .adr(adr[3:0]),
        .wdata(wdata), .rdata(s_rdata[1*16 +: 16]), .ack(s_ack[1]),
        .pwm(pwm), .in({sw, btn}), .led(led));
    wb_pwm pwms (.clk(clk), .stb(s_stb[2]), .we(we), .adr(adr[3:0]),
        .wdata(wdata), .rdata(s_rdata[2*16 +: 16]), .ack(s_ack[2]), .pwm(pwm));
    wb_uart uart (.clk(clk), .stb(s_stb[3]), .we(we), .adr(adr[3:0]),
        .wdata(wdata), .rdata(s_rdata[3*16 +: 16]), .ack(s_ack[3]),
        .rx_pin(uart_rx), .tx(tx), .tx_enable(tx_enable));

    // Undriven until software asks for it.
    assign uart_tx = tx_enable ? tx : 1'bz;
endmodule

// SPDX-License-Identifier: GPL-2.0-only
// The two pieces between gpmc_to_wishbone and a set of peripherals.
`default_nettype none

// The bridge holds its strobe for many clocks, and its address and data can
// settle a clock after it. This turns each GPMC access into exactly one
// Wishbone cycle, so that a read can safely have a side effect (such as taking
// a byte from a FIFO). GPMC cannot be made to wait: peripherals must
// acknowledge within 4 clocks.
module wb_single #(parameter AW = 8) (
    input  wire          clk,
    input  wire          b_stb, b_we,       // from the bridge
    input  wire [AW-1:0] b_adr,
    input  wire [15:0]   b_wdata,
    output reg  [15:0]   b_rdata = 0,
    output reg           stb = 0,           // to the peripherals
    output reg           we = 0,
    output reg  [AW-1:0] adr = 0,
    output reg  [15:0]   wdata = 0,
    input  wire [15:0]   rdata,
    input  wire          ack
);
    reg settled = 0, done = 0;
    always @(posedge clk) begin
        settled <= b_stb;
        if (!b_stb) done <= 0;
        else if (settled && !done) begin
            stb <= 1; we <= b_we; adr <= b_adr; wdata <= b_wdata;
            done <= 1;
        end
        if (stb && ack) begin
            stb <= 0;
            if (!we) b_rdata <= rdata;
        end
    end
endmodule

// One master, N peripherals of 16 words each. Peripheral n is at word address
// n*16. Addresses nobody owns read as 0 and ignore writes.
module wb_intercon #(parameter N = 4, AW = 8) (
    input  wire            stb,
    input  wire [AW-1:0]   adr,
    output reg  [15:0]     rdata,
    output reg             ack,
    output reg  [N-1:0]    s_stb,
    input  wire [N*16-1:0] s_rdata,
    input  wire [N-1:0]    s_ack
);
    integer i;
    always @* begin
        s_stb = 0; rdata = 0; ack = stb;
        for (i = 0; i < N; i = i + 1)
            if (adr[AW-1:4] == i) begin
                s_stb[i] = stb;
                rdata    = s_rdata[i*16 +: 16];
                ack      = s_ack[i];
            end
    end
endmodule

// SPDX-License-Identifier: GPL-2.0-only
// 640x480 test patterns for a DVI/HDMI transmitter chip, 12-bit colour.
`default_nettype none

// 0: control: bit 0 drive the pins
// 1: pattern: 0 colour bars, 1 one colour, 2 ramps, 3 grid
// 2: the colour for pattern 1, as RGB, 4 bits each
// 3: frames shown so far (read only)
// A new pattern or colour takes effect at the next frame, so nothing tears.
module wb_video (
    input  wire clk, stb, we, input wire [3:0] adr, input wire [15:0] wdata,
    output reg [15:0] rdata, output wire ack,
    output reg         drive,
    output reg  [11:0] rgb,
    output reg         pclk, de, hsync, vsync,
    output reg  [15:0] frames
);
    reg [1:0]  pattern = 0, pattern_now = 0;
    reg [11:0] colour = 0, colour_now = 0;
    initial begin drive = 0; rgb = 0; pclk = 0; de = 0; hsync = 1; vsync = 1; frames = 0; end

    assign ack = stb;
    always @(posedge clk) if (stb && we) case (adr)
        0: drive   <= wdata[0];
        1: pattern <= wdata[1:0];
        2: colour  <= wdata[11:0];
    endcase
    always @* case (adr)
        0: rdata = drive;
        1: rdata = pattern;
        2: rdata = colour;
        3: rdata = frames;
        default: rdata = 0;
    endcase

    // One pixel is four clocks. The outputs change as pclk falls, and the
    // transmitter reads them as it rises, 20 ns later.
    reg [1:0] phase = 0;
    wire next = phase == 3;
    always @(posedge clk) begin
        phase <= phase + 1;
        pclk  <= phase == 1 || phase == 2;
    end

    // Position. The picture is 640 x 480 of 800 x 525.
    reg [9:0] x = 0, y = 0;
    reg [5:0] x40 = 0;      // x = step * 40 + x40
    reg [3:0] step = 0;
    reg [6:0] y120 = 0;     // y = band * 120 + y120
    reg [1:0] band = 0;
    always @(posedge clk) if (next) begin
        x <= x + 1;
        if (x40 == 39) begin x40 <= 0; step <= step + 1; end
        else x40 <= x40 + 1;
        if (x == 799) begin
            x <= 0; x40 <= 0; step <= 0;
            y <= y + 1;
            if (y120 == 119) begin y120 <= 0; band <= band + 1; end
            else y120 <= y120 + 1;
            if (y == 524) begin
                y <= 0; y120 <= 0; band <= 0;
                pattern_now <= pattern;
                colour_now  <= colour;
                frames      <= frames + 1;
            end
        end
    end

    // White, yellow, cyan, green, magenta, red, blue, black
    wire [2:0]  bar  = ~step[3:1];
    wire        line = x[4:0] == 0 || y[4:0] == 0 || x == 639 || y == 479;
    reg  [11:0] pixel;
    always @* case (pattern_now)
        0: pixel = {{4{bar[1]}}, {4{bar[2]}}, {4{bar[0]}}};
        1: pixel = colour_now;
        2: pixel = {band == 0 || band == 3 ? step : 4'd0,
                    band == 1 || band == 3 ? step : 4'd0,
                    band == 2 || band == 3 ? step : 4'd0};
        3: pixel = {12{line}};
    endcase

    // Both syncs are active low, and vsync changes as hsync starts.
    wire visible = x < 640 && y < 480;
    always @(posedge clk) if (next) begin
        de    <= visible;
        rgb   <= visible ? pixel : 12'd0;
        hsync <= !(x >= 656 && x < 752);
        vsync <= !((y == 490 && x >= 656) || y == 491 || (y == 492 && x < 656));
    end
endmodule

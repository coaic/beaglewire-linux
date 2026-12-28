// SPDX-License-Identifier: GPL-2.0-only
// Two-digit 7-segment display on the Wishbone bus of ../peripherals.
`default_nettype none

// 0: value; two 4-bit digits, left digit in bits 7-4
// 1: control: 0 drive the pins, 1 count by itself, 2 raw segments,
//    3 segments light when high, 4 swap the digits
// 2: raw segments, A in the lowest bit: right digit in bits 6-0, left in 14-8
// SCAN: each digit is lit for 2^(SCAN+1) clocks in every 2^(SCAN+3).
module wb_seven_segment #(parameter SCAN = 15, STEP = 50_000_000) (
    input  wire clk, stb, we, input wire [3:0] adr, input wire [15:0] wdata,
    output reg [15:0] rdata, output wire ack,
    output reg  [7:0] value,
    output wire       drive,
    output reg  [6:0] seg,          // G..A
    output reg        digit         // 1 = right
);
    reg [4:0]  ctrl = 0;
    reg [14:0] raw = 0;
    reg [31:0] timer = 0;
    reg [SCAN+2:0] scan = 0;
    initial begin value = 0; seg = 7'h7F; digit = 1; end

    assign ack   = stb;
    assign drive = ctrl[0];

    // Counts 00 to 99, in decimal.
    always @(posedge clk) begin
        timer <= timer + 1;
        if (!ctrl[1]) timer <= 0;
        else if (timer == STEP - 1) begin
            timer <= 0;
            if (value[3:0] < 9) value[3:0] <= value[3:0] + 1;
            else begin
                value[3:0] <= 0;
                value[7:4] <= value[7:4] < 9 ? value[7:4] + 1 : 0;
            end
        end
        if (stb && we) case (adr)
            0: value <= wdata[7:0];
            1: ctrl  <= wdata[4:0];
            2: raw   <= wdata[14:0] & 15'h7F7F;
        endcase
    end
    always @* case (adr)
        0: rdata = value;
        1: rdata = ctrl;
        2: rdata = raw;
        default: rdata = 0;
    endcase

    function [6:0] font(input [3:0] d);
        case (d)            // GFEDCBA
            4'h0: font = 7'b0111111;  4'h1: font = 7'b0000110;
            4'h2: font = 7'b1011011;  4'h3: font = 7'b1001111;
            4'h4: font = 7'b1100110;  4'h5: font = 7'b1101101;
            4'h6: font = 7'b1111101;  4'h7: font = 7'b0000111;
            4'h8: font = 7'b1111111;  4'h9: font = 7'b1101111;
            4'hA: font = 7'b1110111;  4'hB: font = 7'b1111100;
            4'hC: font = 7'b0111001;  4'hD: font = 7'b1011110;
            4'hE: font = 7'b1111001;  4'hF: font = 7'b1110001;
        endcase
    endfunction

    // The digits share their segment pins, so they take turns: dark, change
    // digit while dark, then lit for two quarters.
    wire       left    = scan[SCAN+2];
    wire [1:0] quarter = scan[SCAN+1:SCAN];
    wire [6:0] want    = ctrl[2] ? (left ? raw[14:8] : raw[6:0])
                                 : font(left ? value[7:4] : value[3:0]);
    always @(posedge clk) begin
        scan <= scan + 1;
        if (quarter == 1) digit <= ~left ^ ctrl[4];
        seg <= (quarter[1] ? want : 7'd0) ^ {7{~ctrl[3]}};
    end
endmodule

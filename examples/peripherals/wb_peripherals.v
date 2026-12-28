// SPDX-License-Identifier: GPL-2.0-only
// Four small peripherals. Each has 16 words and answers in the same clock.
`default_nettype none

// 0: ID (read only)   1: scratch   2: clocks since power-up, in units of 2^16
module wb_system (
    input  wire clk, stb, we, input wire [3:0] adr, input wire [15:0] wdata,
    output reg [15:0] rdata, output wire ack
);
    reg [15:0] scratch = 0;
    reg [31:0] count = 0;
    assign ack = stb;
    always @(posedge clk) begin
        count <= count + 1;
        if (stb && we && adr == 1) scratch <= wdata;
    end
    always @* case (adr)
        0: rdata = 16'hBE40;
        1: rdata = scratch;
        2: rdata = count[31:16];
        default: rdata = 0;
    endcase
endmodule

// 0: LEDs   1: per LED, 1 = follow the PWM channel instead   2: inputs (read only)
module wb_gpio (
    input  wire clk, stb, we, input wire [3:0] adr, input wire [15:0] wdata,
    output reg [15:0] rdata, output wire ack,
    input  wire [3:0] pwm, in, output wire [3:0] led
);
    reg [3:0] out = 0, from_pwm = 0, in_a = 0, in_b = 0;
    assign ack = stb;
    assign led = (from_pwm & pwm) | (~from_pwm & out);
    always @(posedge clk) begin
        in_a <= in; in_b <= in_a;           // synchronise to our clock
        if (stb && we) case (adr)
            0: out      <= wdata[3:0];
            1: from_pwm <= wdata[3:0];
        endcase
    end
    always @* case (adr)
        0: rdata = out;
        1: rdata = from_pwm;
        2: rdata = in_b;
        default: rdata = 0;
    endcase
endmodule

// 0: TOP; one PWM cycle is TOP+1 clocks   4-7: clocks on per cycle, channels 0-3
// New values take effect at the start of a cycle, so there are no glitches.
module wb_pwm (
    input  wire clk, stb, we, input wire [3:0] adr, input wire [15:0] wdata,
    output reg [15:0] rdata, output wire ack,
    output reg [3:0] pwm
);
    reg [15:0] top = 16'hFFFF, top_now = 16'hFFFF, count = 0;
    reg [15:0] duty [0:3], duty_now [0:3];
    integer i;
    initial begin
        pwm = 0;
        for (i = 0; i < 4; i = i + 1) begin duty[i] = 0; duty_now[i] = 0; end
    end
    assign ack = stb;
    always @(posedge clk) begin
        if (stb && we && adr == 0) top <= wdata;
        if (stb && we && adr[3:2] == 2'b01) duty[adr[1:0]] <= wdata;
        count <= count + 1;
        if (count == top_now) begin
            count   <= 0;
            top_now <= top;
            for (i = 0; i < 4; i = i + 1) duty_now[i] <= duty[i];
        end
        for (i = 0; i < 4; i = i + 1) pwm[i] <= count < duty_now[i];
    end
    always @* begin
        rdata = 0;
        if (adr == 0) rdata = top;
        if (adr[3:2] == 2'b01) rdata = duty[adr[1:0]];
    end
endmodule

// 8N1 UART with a 255-byte FIFO each way.
// 0: write = send a byte; read = take a byte, bit 15 set if there was one
// 1: status: 0 send FIFO full, 1 all sent, 2 byte waiting, 3 byte lost, 4 framing
//    error. Writing anything clears bits 3 and 4.
// 2: clocks per bit (default 868 = 115200 baud), at least 8
// 3: control: bit 0 loopback, bit 1 drive the TX pin
module wb_uart (
    input  wire clk, stb, we, input wire [3:0] adr, input wire [15:0] wdata,
    output reg [15:0] rdata, output wire ack,
    input  wire rx_pin, output wire tx, output wire tx_enable
);
    reg [15:0] div = 868;
    reg [1:0]  control = 0;
    reg        lost = 0, framing = 0;
    assign ack = stb;
    assign tx_enable = control[1];

    wire [7:0] tq, rq;
    wire t_valid, t_full, r_valid, r_full;
    reg  t_pop = 0, r_push = 0;
    reg  [7:0] r_byte = 0;
    fifo tf (.clk(clk), .push(stb && we && adr == 0), .d(wdata[7:0]),
             .pop(t_pop), .q(tq), .valid(t_valid), .full(t_full));
    fifo rf (.clk(clk), .push(r_push), .d(r_byte),
             .pop(stb && !we && adr == 0), .q(rq), .valid(r_valid), .full(r_full));

    // Send: start bit, 8 data bits (lowest first), stop bit
    reg [9:0]  t_shift = 10'h3FF;
    reg [3:0]  t_bits = 0;
    reg [15:0] t_count = 0;
    assign tx = t_shift[0];
    always @(posedge clk) begin
        t_pop <= 0;
        if (t_bits == 0) begin
            if (t_valid && !t_pop) begin
                t_shift <= {1'b1, tq, 1'b0};
                t_bits  <= 10;
                t_count <= div - 1;
                t_pop   <= 1;
            end
        end else if (t_count == 0) begin
            t_shift <= {1'b1, t_shift[9:1]};
            t_bits  <= t_bits - 1;
            t_count <= div - 1;
        end else t_count <= t_count - 1;
    end

    // Receive: find the start bit's edge, then sample the middle of each bit
    reg [2:0]  r_sync = 3'b111;
    reg [3:0]  r_bits = 0;
    reg [15:0] r_count = 0;
    wire rx = r_sync[2];
    always @(posedge clk) begin
        r_sync <= {r_sync[1:0], control[0] ? tx : rx_pin};
        r_push <= 0;
        if (stb && we) case (adr)
            1: begin lost <= 0; framing <= 0; end
            2: div     <= wdata;
            3: control <= wdata[1:0];
        endcase
        if (r_bits == 0) begin
            if (rx && !r_sync[1]) begin
                r_bits  <= 10;
                r_count <= {1'b0, div[15:1]};
            end
        end else if (r_count == 0) begin
            r_bits  <= r_bits - 1;
            r_count <= div - 1;
            if (r_bits == 10) begin
                if (rx) r_bits <= 0;                    // noise, not a start bit
            end else if (r_bits > 1) r_byte <= {rx, r_byte[7:1]};
            else if (!rx) framing <= 1;
            else if (r_full) lost <= 1;
            else r_push <= 1;
        end else r_count <= r_count - 1;
    end

    always @* case (adr)
        0: rdata = r_valid ? {8'h80, rq} : 16'h0;
        1: rdata = {framing, lost, r_valid, !t_valid && !t_pop && t_bits == 0, t_full};
        2: rdata = div;
        3: rdata = control;
        default: rdata = 0;
    endcase
endmodule

module fifo (
    input  wire clk, push, pop, input wire [7:0] d,
    output reg [7:0] q, output reg valid, output wire full
);
    reg [7:0] mem [0:255];
    reg [7:0] w = 0, r = 0;
    wire [7:0] w_next = w + 1;
    initial valid = 0;
    assign full = w_next == r;
    always @(posedge clk) begin
        if (push && !full) begin mem[w] <= d; w <= w_next; end
        if (pop && valid) r <= r + 1;
        q     <= mem[r];
        valid <= w != r && !(pop && valid);
    end
endmodule

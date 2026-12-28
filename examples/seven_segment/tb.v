// SPDX-License-Identifier: GPL-2.0-only
// Drives the whole design with the bus timing from BB-BEAGLEWIRE-GPMC-00A0.dtso
// and reads the digits back from the pins, as an eye would.
`timescale 1ns/1ps
`default_nettype none
module tb;
  localparam SCAN=4, FRAME=8<<SCAN, STEP=3000;
  reg clk=0; real ph=0; always begin #5 clk=1; #5 clk=0; #(ph); ph=0; end
  reg gclk=0,advn=1,csn=1,wen=1,oen=1,drv=0; reg [15:0] ado=0, got=0; reg short=0;
  wire [15:0] ad = drv ? ado : 16'bz; wire [3:0] led; wire [6:0] seg; wire digit;
  top #(.TARGET("GENERAL"),.SCAN(SCAN),.STEP(STEP)) dut(.clk(clk),.led(led),.seg(seg),.digit(digit),
    .gpmc_ad(ad),.gpmc_advn(advn),.gpmc_csn1(csn),.gpmc_wein(wen),.gpmc_oen(oen),.gpmc_clk(gclk));
  integer bad=0,n=0,i,k,p,on_l,on_r; reg [15:0] v; reg [6:0] left,right;
  task gck; begin for(k=0;k<(short?5:7);k=k+1) begin gclk=1; #20; gclk=0; #20; end end endtask
  task wr(input [7:0] x,input [15:0] d); begin fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 wen=0; ado=d; #40 advn=1; #120 csn=1; wen=1; #80 drv=0; end join end endtask
  task rd(input [7:0] x); begin fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 oen=0; drv=0; #40 advn=1; #119 got=ad; #1 csn=1; oen=1; #80; end join ph=0.7; short=~short; end endtask
  task yes(input c,input [255:0] what); begin n=n+1; if (c!==1) begin bad=bad+1; if (bad<10) $display("FAILED at %0t: %0s",$time,what); end end endtask
  task ck(input [7:0] x,input [15:0] d); begin rd(x); yes(got===d,"register"); end endtask

  // The segments of each hex digit, by name rather than by bit.
  function [6:0] glyph(input [3:0] d); reg [55:0] s; integer q; begin
    case (d) 0:s="ABCDEF"; 1:s="BC"; 2:s="ABDEG"; 3:s="ABCDG"; 4:s="BCFG"; 5:s="ACDFG"; 6:s="ACDEFG"; 7:s="ABC";
      8:s="ABCDEFG"; 9:s="ABCDFG"; 10:s="ABCEFG"; 11:s="CDEFG"; 12:s="ADEF"; 13:s="BCDEG"; 14:s="ADEFG"; 15:s="AEFG"; endcase
    glyph=0; for(q=0;q<7;q=q+1) if (s[q*8+:8]!=0) glyph[s[q*8+:8]-"A"]=1; end endfunction

  // Watch one full frame. `high`: segments light when high.
  task look(input high,input swap); reg [6:0] lit; begin
    repeat(4) @(negedge clk); left=0; right=0; on_l=0; on_r=0;
    for(i=0;i<FRAME;i=i+1) begin @(negedge clk); lit = high ? seg : ~seg;
      if (lit!=0) begin if (digit^swap) begin right=right|lit; on_r=on_r+1; end else begin left=left|lit; on_l=on_l+1; end end end
  end endtask

  // Ghosting: the digit may only change while every segment is dark.
  reg was=1; reg [6:0] seg_was=0; reg watch=0, high_now=0; integer ghosts=0, changes=0;
  always @(negedge clk) begin
    if (watch && digit!==was) begin changes=changes+1;
      if ((seg ^ {7{~high_now}})!==7'd0 || (seg_was ^ {7{~high_now}})!==7'd0) ghosts=ghosts+1; end
    was=digit; seg_was=seg; end

  initial begin #20000000 $display("%0d checks, %0d errors, then stuck",n,bad); $fatal; end
  // In the FPGA, registers without an initial value start at 0. Do the same here.
  initial #0.001 begin
    if (dut.bridge.csn_first_stage===1'bx) dut.bridge.csn_first_stage=0;
    if (dut.bridge.wen_first_stage===1'bx) dut.bridge.wen_first_stage=0;
    if (dut.bridge.oen_first_stage===1'bx) dut.bridge.oen_first_stage=0;
    if (dut.bridge.csn_final===1'bx) dut.bridge.csn_final=0;
    if (dut.bridge.wen_final===1'bx) dut.bridge.wen_final=0;
    if (dut.bridge.oen_final===1'bx) dut.bridge.oen_final=0;
  end
  initial begin #205;
    yes(seg===7'bz && digit===1'bz,"pins undriven at power-up");
    ck(8'h00,16'hBE41); ck(8'h10,0); ck(8'h11,0); ck(8'h12,0);
    wr(8'h10,16'hFFFF); ck(8'h10,16'h00FF); wr(8'h12,16'hFFFF); ck(8'h12,16'h7F7F);
    wr(8'h00,16'h1234); ck(8'h00,16'hBE41); ck(8'h01,0); ck(8'h13,0); ck(8'h20,0); ck(8'hFF,0);
    yes(seg===7'bz && digit===1'bz,"pins still undriven");
    // Every value, for each kind of module and digit order.
    for(p=0;p<4;p=p+1) begin
      watch=0; wr(8'h11,1|(p<<3)); high_now=p[0]; repeat(FRAME) @(negedge clk); watch=1;
      for(v=0;v<256;v=v+1) begin wr(8'h10,v); look(p[0],p[1]);
        yes(right===glyph(v[3:0]),"right digit"); yes(left===glyph(v[7:4]),"left digit");
        yes(led===v[3:0],"LEDs");
        yes(on_l==FRAME/4 && on_r==FRAME/4,"both digits equally bright"); end
      yes(changes>0 && ghosts==0,"digit changed while lit"); end
    // Raw segments, one at a time
    watch=0; wr(8'h11,5); for(p=0;p<15;p=p+1) if (p!=7) begin wr(8'h12,1<<p); look(0,0); yes({left,1'b0,right}===(1<<p),"one segment"); end
    // Counting, in decimal, with the wrap from 99 to 00
    wr(8'h11,0); wr(8'h10,16'h0000); wr(8'h11,3);
    for(p=1;p<=205;p=p+1) begin @(dut.value); #1 yes(dut.value===((p/10%10)*16+p%10),"count"); end
    wr(8'h11,1); rd(8'h10); v=got; repeat(3*STEP) @(negedge clk); ck(8'h10,v);
    wr(8'h11,0); #50 yes(seg===7'bz && digit===1'bz,"pins released");
    $display("%0d checks, %0d errors",n,bad); if (bad) $fatal; $finish; end
endmodule

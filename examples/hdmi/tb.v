// SPDX-License-Identifier: GPL-2.0-only
// Drives the whole design with the bus timing from BB-BEAGLEWIRE-GPMC-00A0.dtso
// and watches the video pins as a monitor would, checking every pixel of one
// frame. +pattern=0 to 3 picks the pattern, so that four can run at once.
`timescale 1ns/1ps
`default_nettype none
module tb;
  reg clk=0; real ph=0; always begin #5 clk=1; #5 clk=0; #(ph); ph=0; end
  reg gclk=0,advn=1,csn=1,wen=1,oen=1,drv=0; reg [15:0] ado=0, got=0; reg short=0;
  wire [15:0] ad = drv ? ado : 16'bz; wire [3:0] led,r,g,b; wire pclk,de,hs,vs;
  top #(.TARGET("GENERAL")) dut(.clk(clk),.led(led),.red(r),.green(g),.blue(b),
    .hdmi_clk(pclk),.hdmi_de(de),.hdmi_hsync(hs),.hdmi_vsync(vs),
    .gpmc_ad(ad),.gpmc_advn(advn),.gpmc_csn1(csn),.gpmc_wein(wen),.gpmc_oen(oen),.gpmc_clk(gclk));
  integer bad=0,n=0,k; reg [15:0] f;
  task gck; begin for(k=0;k<(short?5:7);k=k+1) begin gclk=1; #20; gclk=0; #20; end end endtask
  task wr(input [7:0] x,input [15:0] d); begin fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 wen=0; ado=d; #40 advn=1; #120 csn=1; wen=1; #80 drv=0; end join end endtask
  task rd(input [7:0] x); begin fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 oen=0; drv=0; #40 advn=1; #119 got=ad; #1 csn=1; oen=1; #80; end join ph=0.7; short=~short; end endtask
  task yes(input c,input [255:0] what); begin n=n+1; if (c!==1) begin bad=bad+1; if (bad<10) $display("FAILED at %0t: %0s",$time,what); end end endtask
  task ck(input [7:0] x,input [15:0] d); begin rd(x); yes(got===d,"register"); end endtask

  wire [15:0] pins={r,g,b,pclk,de,hs,vs};

  // What the picture should be, from its description rather than from counters.
  reg [1:0] pat=0; reg [11:0] col=0; reg [11:0] bars[0:7];
  initial begin bars[0]=12'hfff; bars[1]=12'hff0; bars[2]=12'h0ff; bars[3]=12'h0f0;
                bars[4]=12'hf0f; bars[5]=12'hf00; bars[6]=12'h00f; bars[7]=12'h000; end
  function [11:0] want(input integer x,input integer y); integer s; begin s=x/40; case (pat)
    0: want=bars[x/80];
    1: want=col;
    2: case (y/120) 0:want=s*256; 1:want=s*16; 2:want=s; default:want=s*273; endcase
    3: want=(x%32==0 || y%32==0 || x==639 || y==479) ? 12'hfff : 0;
  endcase end endfunction

  // The monitor. `at` counts pixels from the start of vsync.
  integer at=-1,pos,seen=0,wrong=0,visible=0; reg vs_was=1, w_de; real edge_at=0, changed=0;
  // Data must hold still for 15 ns either side of the rising clock edge.
  always @({r,g,b,de,hs,vs}) begin changed=$realtime; if (at>=0 && $realtime-edge_at<15) wrong=wrong+1; end
  always @(posedge pclk) if (dut.drive) begin
    if (vs_was && !vs) begin
      if (at>=0) begin seen=seen+1; yes(at==419999,"frame length"); yes(visible==307200,"visible pixels"); yes(wrong==0,"picture and syncs"); end
      at=0; wrong=0; visible=0;
    end else if (at>=0) at=at+1;
    vs_was=vs;
    if (at>=0) begin
      pos=at-27344; w_de = pos>=0 && pos%800<640 && pos/800<480;
      if (vs!==(at>=1600) || hs!==(at%800>=96) || de!==w_de) wrong=wrong+1;
      else if ({r,g,b}!==(w_de ? want(pos%800,pos/800) : 12'd0)) wrong=wrong+1;
      visible=visible+w_de;
      if ($realtime-changed<15 || (edge_at>0 && $realtime-edge_at<39)) wrong=wrong+1;
    end
    edge_at=$realtime;
  end
  initial begin #40000000 $display("%0d checks, %0d errors, then stuck",n,bad); $fatal; end
  // In the FPGA, registers without an initial value start at 0. Do the same here.
  initial #0.001 begin
    if (dut.bridge.csn_first_stage===1'bx) dut.bridge.csn_first_stage=0;
    if (dut.bridge.wen_first_stage===1'bx) dut.bridge.wen_first_stage=0;
    if (dut.bridge.oen_first_stage===1'bx) dut.bridge.oen_first_stage=0;
    if (dut.bridge.csn_final===1'bx) dut.bridge.csn_final=0;
    if (dut.bridge.wen_final===1'bx) dut.bridge.wen_final=0;
    if (dut.bridge.oen_final===1'bx) dut.bridge.oen_final=0;
    dut.video.y=489; dut.video.frames=16'h003F;       // skip most of the first frame
  end
  initial begin #205;
    yes(pins===16'bz,"pins undriven at power-up");
    ck(8'h00,16'hBE42); ck(8'h10,0); ck(8'h11,0); ck(8'h12,0); ck(8'h13,16'h3F);
    wr(8'h12,16'hFFFF); ck(8'h12,16'h0FFF); wr(8'h11,16'hFFFF); ck(8'h11,3); wr(8'h11,0);
    wr(8'h13,5); ck(8'h13,16'h3F); wr(8'h00,1); ck(8'h00,16'hBE42); ck(8'h01,0); ck(8'h14,0); ck(8'h20,0); ck(8'hFF,0);
    yes(pins===16'bz,"pins still undriven");
    wr(8'h10,16'hFFFF); ck(8'h10,1); yes(^pins!==1'bx,"pins driven");
    if (!$value$plusargs("pattern=%d",pat)) pat=0;
    col=12'h5A3; wr(8'h12,col); wr(8'h11,pat); yes(at<27000,"asked before the frame began");
    // Ask for something else half way down. This frame must finish as it was.
    wait(at>200000); yes(seen==0,"half way"); wr(8'h12,~col); wr(8'h11,pat+2'd1); ck(8'h13,16'h40); yes(led===2,"LEDs");
    wait(seen==1);
    wr(8'h10,0); #50 yes(pins===16'bz,"pins released");
    $display("pattern %0d: %0d checks, %0d errors",pat,n,bad); if (bad) $fatal; $finish; end
endmodule

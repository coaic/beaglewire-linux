// SPDX-License-Identifier: GPL-2.0-only
// Drives the whole design with the bus timing from BB-BEAGLEWIRE-GPMC-00A0.dtso,
// shifting the phase between the FPGA and GPMC clocks as it goes.
`timescale 1ns/1ps
`default_nettype none
module tb;
  reg clk=0; real ph=0; always begin #5 clk=1; #5 clk=0; #(ph); ph=0; end
  reg gclk=0,advn=1,csn=1,wen=1,oen=1,drv=0; reg [15:0] ado=0, got=0; reg short=0;
  wire [15:0] ad = drv ? ado : 16'bz; wire [3:0] led; reg [3:0] in=0; wire txp; reg rxp=1;
  top #(.TARGET("GENERAL")) dut(.clk(clk),.led(led),.btn(in[1:0]),.sw(in[3:2]),.uart_tx(txp),.uart_rx(rxp),
    .gpmc_ad(ad),.gpmc_advn(advn),.gpmc_csn1(csn),.gpmc_wein(wen),.gpmc_oen(oen),.gpmc_clk(gclk));
  integer bad=0,n=0,i,j,k,p,on; reg [15:0] m[0:255]; reg [7:0] a;
  task gck; begin for(k=0;k<(short?5:7);k=k+1) begin gclk=1; #20; gclk=0; #20; end end endtask
  task wr(input [7:0] x,input [15:0] v); begin fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 wen=0; ado=v; #40 advn=1; #120 csn=1; wen=1; #80 drv=0; end join end endtask
  task rd(input [7:0] x); begin fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 oen=0; drv=0; #40 advn=1; #119 got=ad; #1 csn=1; oen=1; #80; end join ph=0.7; short=~short; end endtask
  task ck(input [7:0] x,input [15:0] v); begin rd(x); n=n+1; if (got!==v) begin bad=bad+1; if (bad<10) $display("addr %h: got %h, expected %h",x,got,v); end end endtask
  task yes(input c,input [255:0] what); begin n=n+1; if (c!==1) begin bad=bad+1; $display("FAILED: %0s",what); end end endtask
  // Which bits of each address can be written; the rest must read as 0.
  function [15:0] mask(input [7:0] x); case (x)
    8'h01,8'h20,8'h24,8'h25,8'h26,8'h27,8'h32: mask=16'hffff; 8'h10,8'h11: mask=16'h000f; 8'h33: mask=16'h0003; default: mask=0; endcase endfunction
  task serial(input [7:0] v,input stop); begin rxp=0; #640; for(j=0;j<8;j=j+1) begin rxp=v[j]; #640; end rxp=stop; #640 rxp=1; #640; end endtask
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
  // The bus is idle, so nothing may reach the peripherals yet.
  reg early=0; always @(posedge clk) if ($time<200 && dut.stb!==0) early=1;
  initial begin #205; yes(!early && dut.single.settled===0,"no bus access at start-up");
    ck(8'h00,16'hBE40); yes(txp===1'bz,"TX pin undriven at power-up"); ck(8'h32,868); ck(8'h20,16'hffff);
    // Every address, first and last of each peripheral included: writes land
    // where they should and nowhere else.
    for(p=0;p<6;p=p+1) begin
      for(i=0;i<256;i=i+1) if (i!=8'h30) begin m[i]=$random; m[i]=m[i]&mask(i); wr(i,m[i] | ($random & ~mask(i))); end
      for(i=0;i<256;i=i+1) if (i!=0 && i!=2 && i!=8'h12 && i!=8'h30 && i!=8'h31) ck(i,m[i]);
      ck(8'h00,16'hBE40);
      for(i=0;i<300;i=i+1) begin a=$random; if (mask(a)!=0) begin if ($random&1) begin m[a]=$random&mask(a); wr(a,m[a]); end else ck(a,m[a]); end end
    end
    // GPIO
    wr(8'h11,0); for(i=0;i<16;i=i+1) begin in=i; wr(8'h10,i); #50 yes(led===i[3:0],"LEDs"); ck(8'h12,i); end
    // PWM: count the clocks each LED is on in one cycle of 100
    wr(8'h20,99); wr(8'h24,0); wr(8'h25,1); wr(8'h26,37); wr(8'h27,100); wr(8'h11,15); #1500000;
    for(p=0;p<4;p=p+1) begin on=0; for(i=0;i<100;i=i+1) begin @(negedge clk) on=on+led[p]; end
      yes(on==(p==0?0:p==1?1:p==2?37:100),"PWM on-time"); end
    // UART loopback: order, count, and exactly one byte per read
    wr(8'h32,16); wr(8'h33,1); wr(8'h31,0); #400; ck(8'h30,0);
    for(p=0;p<4;p=p+1) begin
      for(i=0;i<200;i=i+1) wr(8'h30,(i*7+p)&255);
      #330000; ck(8'h31,16'h6);
      for(i=0;i<200;i=i+1) ck(8'h30,16'h8000|((i*7+p)&255)); ck(8'h30,0); ck(8'h31,16'h2);
    end
    for(i=0;i<300;i=i+1) begin wr(8'h30,i&255); #1500; end #5000 ck(8'h31,16'hE);  // 255 kept, the rest lost
    for(i=0;i<255;i=i+1) ck(8'h30,16'h8000|i); ck(8'h30,0); wr(8'h31,0); ck(8'h31,16'h2);
    yes(txp===1'bz,"TX pin undriven in loopback");
    // UART pins, at 64 clocks per bit
    wr(8'h32,64); wr(8'h33,2); #50 yes(txp===1,"TX idles high");
    serial(8'hA5,1); serial(8'h3C,1); ck(8'h30,16'h80A5); ck(8'h30,16'h803C);
    serial(8'h55,0); ck(8'h30,0); ck(8'h31,16'h12); wr(8'h31,0);
    rxp=0; #100 rxp=1; #8000 ck(8'h30,0); ck(8'h31,16'h2);              // a glitch is not a byte
    fork wr(8'h30,16'h96); begin @(negedge txp); #320 yes(txp===0,"start bit");
      for(i=0;i<8;i=i+1) begin #640 yes(txp===((8'h96>>i)&1),"TX bit"); end #640 yes(txp===1,"stop bit"); end join
    $display("%0d checks, %0d errors",n,bad); if (bad) $fatal; $finish; end
endmodule

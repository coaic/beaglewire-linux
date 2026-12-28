// SPDX-License-Identifier: GPL-2.0-only
// Drives selftest_ram with the bus timing from BB-BEAGLEWIRE-GPMC-00A0.dtso,
// sweeping the phase between the FPGA and GPMC clocks.
`timescale 1ns/1ps
`default_nettype none
module tb;
  reg clk=0, stop=0; real ph=0; always begin #5 clk=1; #5 clk=0; #(ph); ph=0; end
  reg gclk=0,advn=1,csn=1,wen=1,oen=1,drv=0; reg [15:0] ado=0, got=0; reg clkstop=0;
  wire [15:0] ad = drv ? ado : 16'bz; wire [3:0] led;
  selftest_ram #(.TARGET("GENERAL")) dut(.clk(clk),.led(led),.gpmc_ad(ad),.gpmc_advn(advn),.gpmc_csn1(csn),.gpmc_wein(wen),.gpmc_oen(oen),.gpmc_clk(gclk));
  integer bad=0,n=0,i,k,s; reg [15:0] shadow[0:31]; reg [4:0] a;
  task gck; begin for(k=0;k<(clkstop?5:7);k=k+1) begin gclk=1; #20; gclk=0; #20; end end endtask
  task wr(input [4:0] x,input [15:0] v); fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 wen=0; ado=v; #40 advn=1; #120 csn=1; wen=1; #80 drv=0; end join endtask
  task rd(input [4:0] x); fork gck; begin csn=0; advn=0; drv=1; ado=x; #40 oen=0; drv=0; #40 advn=1; #119 got=ad; #1 csn=1; oen=1; #80; end join endtask
  // In the FPGA, registers without an initial value start at 0. Do the same here.
  initial #0.001 begin
    if (dut.bridge.csn_first_stage===1'bx) dut.bridge.csn_first_stage=0;
    if (dut.bridge.wen_first_stage===1'bx) dut.bridge.wen_first_stage=0;
    if (dut.bridge.oen_first_stage===1'bx) dut.bridge.oen_first_stage=0;
    if (dut.bridge.csn_final===1'bx) dut.bridge.csn_final=0;
    if (dut.bridge.wen_final===1'bx) dut.bridge.wen_final=0;
    if (dut.bridge.oen_final===1'bx) dut.bridge.oen_final=0;
  end
  initial begin #200;
    if (dut.written !== 0) begin bad=bad+1; $display("a write happened at start-up"); end
    for(s=0;s<20;s=s+1) begin
      ph=0.7; clkstop=s[0]; #30;
      for(i=0;i<32;i=i+1) begin shadow[i]=$random; wr(i[4:0],shadow[i]); end
      for(i=0;i<300;i=i+1) begin a=$random;
        if ($random & 1) begin shadow[a]=$random; wr(a,shadow[a]); end
        else begin rd(a); n=n+1; if (got!==shadow[a]) bad=bad+1; end end
      for(i=0;i<32;i=i+1) begin rd(i[4:0]); n=n+1; if (got!==shadow[i]) bad=bad+1; end
      if (led!==shadow[0][3:0]) bad=bad+1;
    end
    $display("%0d checked reads, %0d errors",n,bad); if (bad) $fatal; $finish; end
endmodule

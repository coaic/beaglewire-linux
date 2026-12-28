# Needs yosys, nextpnr-ice40 and icestorm. `make sim` needs iverilog.
all: selftest.bin

selftest.json: selftest.v gpmc_to_wishbone.v
	yosys -q -p "read_verilog -sv $^; synth_ice40 -top top -json $@"

selftest.asc: selftest.json pinmap.pcf
	nextpnr-ice40 -q --hx4k --package tq144 --freq 100 --seed 1 --json $< --pcf pinmap.pcf --asc $@

# The iCE40 needs extra clocks after the image; ice40-spi sends them itself.
selftest.bin: selftest.asc
	icepack $< $@

sim: selftest.v gpmc_to_wishbone.v selftest_tb.v
	iverilog -g2012 -o selftest.vvp selftest_tb.v selftest.v gpmc_to_wishbone.v cells.v
	vvp -n selftest.vvp

clean:
	$(RM) *.json *.asc *.vvp
.PHONY: all sim clean

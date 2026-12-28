# Needs yosys, nextpnr-ice40 and icestorm. `make sim` needs iverilog.
SRC = top.v wb_bus.v wb_peripherals.v ../../gateware/gpmc_to_wishbone.v

all: peripherals.bin

peripherals.json: $(SRC)
	yosys -q -p "read_verilog -sv $^; synth_ice40 -top top -json $@"

peripherals.asc: peripherals.json pinmap.pcf
	nextpnr-ice40 -q --hx4k --package tq144 --freq 100 --seed 1 --json $< --pcf pinmap.pcf --asc $@

peripherals.bin: peripherals.asc
	icepack $< $@

sim: $(SRC) tb.v
	iverilog -g2012 -o peripherals.vvp tb.v $(SRC) ../../gateware/cells.v
	vvp -n peripherals.vvp

clean:
	$(RM) *.json *.asc *.vvp
.PHONY: all sim clean

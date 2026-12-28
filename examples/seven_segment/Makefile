# Needs yosys, nextpnr-ice40 and icestorm. `make sim` needs iverilog.
SRC = top.v seven_segment.v ../peripherals/wb_bus.v ../../gateware/gpmc_to_wishbone.v

all: seven_segment.bin

seven_segment.json: $(SRC)
	yosys -q -p "read_verilog -sv $^; synth_ice40 -top top -json $@"

seven_segment.asc: seven_segment.json pinmap.pcf
	nextpnr-ice40 -q --hx4k --package tq144 --freq 100 --seed 1 --json $< --pcf pinmap.pcf --asc $@

seven_segment.bin: seven_segment.asc
	icepack $< $@

sim: $(SRC) tb.v
	iverilog -g2012 -o seven_segment.vvp tb.v $(SRC) ../../gateware/cells.v
	vvp -n seven_segment.vvp

clean:
	$(RM) *.json *.asc *.vvp
.PHONY: all sim clean

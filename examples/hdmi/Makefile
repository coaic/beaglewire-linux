# Needs yosys, nextpnr-ice40 and icestorm. `make sim` needs iverilog.
SRC = top.v video.v ../peripherals/wb_bus.v ../../gateware/gpmc_to_wishbone.v

all: hdmi.bin

hdmi.json: $(SRC)
	yosys -q -p "read_verilog -sv $^; synth_ice40 -top top -json $@"

hdmi.asc: hdmi.json pinmap.pcf
	nextpnr-ice40 -q --hx4k --package tq144 --freq 100 --seed 1 --json $< --pcf pinmap.pcf --asc $@

hdmi.bin: hdmi.asc
	icepack $< $@

sim: $(SRC) tb.v
	iverilog -g2012 -o hdmi.vvp tb.v $(SRC) ../../gateware/cells.v
	printf '%s\n' 0 1 2 3 | xargs -P 4 -I N vvp -n hdmi.vvp +pattern=N

clean:
	$(RM) *.json *.asc *.vvp
.PHONY: all sim clean

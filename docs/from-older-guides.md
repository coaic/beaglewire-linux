# Coming from an older BeagleWire guide?

Most BeagleWire instructions online date from 2017 to 2021 and were written for
the kernels of the time. The hardware has not changed, and the Verilog still
works. What changed is how Linux on the BeagleBone sets up pins and loads
drivers, so many of the *commands* in those guides now fail.

## What to do instead

| The older guide says | On current Debian |
|----------------------|-------------------|
| Flash Debian 10.3 (2020-04-06), kernel 4.19 | Use current Debian 13 and its stock kernel |
| `config-pin P9_25 gpio_pu` and similar | Not needed; the overlays set the pins |
| `enable_uboot_cape_universal=1` | Not needed |
| `BW-ICE40Cape-00A0.dtbo`, `BW-ICE40CapeV2-00A0.dtbo` | `BB-BEAGLEWIRE-ICE40-00A0.dtbo` and `BB-BEAGLEWIRE-GPMC-00A0.dtbo` |
| Replace `am335x-boneblack-uboot-univ.dtb` | Not needed |
| `make load_spi`, or `flashrom` then the RST button | `sudo beaglewire load design.bin`, or [write the flash](../README.md#load-a-design-at-power-on-from-the-flash) |
| Build and `insmod` the FPGA loader module | `ice40-spi` from this package |
| Build a kernel with `CONFIG_FPGA_MGR_ICE40_SPI` | Not needed; see [`kernel/`](../kernel) if you want one anyway |
| `bridge_lib/memmap -a 00 -w 0005` | Still the same bus and address, `0x01000000`. Not retested here. |

`beaglewire load` programs the FPGA directly and does not touch the flash, so
the design is lost at power-off. Set `BITSTREAM` in `/etc/default/beaglewire`
to load one at boot.

## Error messages you may have searched for

```
ERROR: open() for /sys/devices/platform/ocp/ocp:P9_25_pinmux/state failed, No such file or directory
```
`config-pin` needs the "Cape Universal" device tree, which is not loaded. You
do not need either with this package.

```
modprobe: FATAL: Module ice40-spi not found
```
BeagleBoard.org kernels are built without `CONFIG_FPGA`. This package builds
the driver for you.

**`flashrom` finds no chip, or the flash ID is all `0xFF`.** The stock
`BB-SPIDEV1` overlay sends data on P9_30, which is the flash's *output*. See
[Wiring](../README.md#wiring).

## Which older material is still useful

| Repository | What it is | Still useful for |
|------------|------------|------------------|
| [mwelling/beagle-wire](https://github.com/mwelling/beagle-wire) | Michael Welling's hardware design | Schematic, board layout, pinout |
| [pmezydlo/BeagleWire](https://github.com/pmezydlo/BeagleWire) | Patryk Mężydło's software, Google Summer of Code 2017 | GPMC timings (used here), Verilog components, examples |
| [BeagleWire/BeagleWire](https://github.com/BeagleWire/BeagleWire) | The above plus Omkar Bhilare's GSoC 2021 work | GPMC to Wishbone bridge (used here), Wishbone and LiteX examples |
| [beaglewire.github.io](https://beaglewire.github.io) | Documentation for the 2021 work | Explanations of the examples and components |

Rebuild the examples before using them: some of the `.bin` files are older than
the source next to them.

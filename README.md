# beaglewire-linux

Use the [BeagleWire](https://github.com/BeagleWire/BeagleWire) iCE40HX4K FPGA
cape on a BeagleBone Black with current Debian and the **stock** BeagleBoard.org
kernel. No custom kernel, `config-pin` or cape manager.

You get:

- the mainline `ice40-spi` driver, built for your kernel by DKMS, which
  programs the FPGA directly over SPI1
- U-Boot overlays to program the FPGA, to talk to it over the GPMC bus, and to
  write the cape's flash
- a `beaglewire` command to load designs, find problems and test the bus

**Status: 0.2.0, early release, tested on one board.** See [Tested](#tested).

**Following a guide from 2017 to 2021**, or stuck on `config-pin`, `flashrom` or
`BW-ICE40Cape`? Start with [Coming from an older guide](docs/from-older-guides.md).

## Install

You need a BeagleBone Black booting Debian 13 from SD card (the bus shares its
pins with the onboard eMMC), and the cape with jumpers **JP1 and JP2** fitted.

```bash
sudo apt install bbb.io-headers-6.18-bone      # match your kernel series
wget https://github.com/coaic/beaglewire-linux/releases/download/v0.2.0/beaglewire_0.2.0_all.deb
sudo apt install ./beaglewire_0.2.0_all.deb
```

The headers package keeps headers in step with kernel updates, so DKMS can
rebuild the driver each time.

Edit `/boot/uEnv.txt` so it contains these lines, then reboot:

```
enable_uboot_overlays=1
uboot_overlay_addr0=BB-BEAGLEWIRE-ICE40-00A0.dtbo
uboot_overlay_addr1=BB-BEAGLEWIRE-GPMC-00A0.dtbo
disable_uboot_overlay_emmc=1
disable_uboot_overlay_video=1
disable_uboot_overlay_audio=1
```

## Use

```bash
beaglewire check                   # what is missing, and how to fix it
sudo beaglewire test               # load the self-test and exercise the bus
sudo beaglewire load mydesign.bin  # program your own design
```

The FPGA forgets its design at power-off. To load one at every boot, set
`BITSTREAM=mydesign.bin` in `/etc/default/beaglewire`. It loads late in the boot,
about 46 seconds after the kernel starts on our board; until then the FPGA is
not programmed.

The FPGA appears as 16-bit words at physical address `0x01000000`. The FPGA
side of the bus is `gateware/gpmc_to_wishbone.v`, which gives your design a
[Wishbone](https://en.wikipedia.org/wiki/Wishbone_(computer_bus)) bus to attach
peripherals to. `gateware/selftest.v` is a
small complete example, and [`examples/peripherals`](examples/peripherals) has
LEDs, PWM and a UART on one bus, ready to extend.
[`examples/seven_segment`](examples/seven_segment) drives a 7-segment PMOD, and
[`examples/hdmi`](examples/hdmi) puts test patterns on an HDMI display.

> **Do not press SW3.** It is the FPGA's reset button. After a reset the FPGA
> tries to load a design from the flash, over SPI lines the BeagleBone is also
> using. `beaglewire load` resets the FPGA for you. (SW1 and SW2 are user buttons, and
> SW4 is two user DIP switches.)

## If it does not work

| You see | It means |
|---------|----------|
| Flash ID reads as all `0xFF` or all `0x00` | Stock `BB-SPIDEV1` sends data on the flash's *output* pin. Use `BB-BEAGLEWIRE-FLASH-00A0`. The flash may also be asleep: the FPGA can leave it that way after power-on, and `beaglewire flash` wakes it. |
| SPI `CH0CTRL` shows EN = 0 | Normal. The driver clears it after every transfer. |
| Not sure SPI1 works at all | Remove the cape, load `BB-SPIDEV1-00A0.dtbo`, wire P9_29 to P9_30 and run `tests/spi_loopback.py`. |
| "programming failed" | CDONE did not go high. Check JP1 and JP2, and that the design is for the HX4K in the TQ144 package. |
| No FPGA found after a kernel update | Headers are missing: `sudo apt install linux-headers-$(uname -r) && sudo dkms autoinstall` |
| Old `.bin` files behave unlike their source | Some prebuilt files in the BeagleWire repo are older than the source beside them. Rebuild them. |

## Load a design at power-on, from the flash

The FPGA can load a design from the cape's flash as soon as it has power,
instead of late in the boot. Writing the flash takes its own overlay, so there
are two reboots.

1. In `/boot/uEnv.txt`, change the programming overlay to the flash overlay, and
   reboot:

   ```
   uboot_overlay_addr0=BB-BEAGLEWIRE-FLASH-00A0.dtbo
   ```

2. Write your design:

   ```bash
   sudo beaglewire flash info                 # what is there now
   sudo beaglewire flash save old-flash.bin   # keep a copy
   sudo beaglewire flash write mydesign.bin   # write and verify
   ```

3. Comment out the `uboot_overlay_addr0` line and reboot. Keep
   `uboot_overlay_addr1`, which is the bus.

With no overlay on the SPI pins, you cannot program the FPGA from Linux. To go
back, set `uboot_overlay_addr0=BB-BEAGLEWIRE-ICE40-00A0.dtbo` and reboot; Linux
then resets the FPGA as it starts, whatever is in the flash.

## Build your own kernel on a Mac

Optional: the stock kernel is all you need to use the cape. To change the kernel
config, apply a patch or build the FPGA driver in, with
[Homebrew](https://brew.sh) installed:

```zsh
brew install colima docker
colima start --cpu 8 --memory 16 --disk 60    # choose what your Mac can spare
./kernel/build.sh                             # package appears in kernel/out/
```

No case-sensitive disk image or shared folder is needed. The
[kernel guide](kernel/README.md) covers choosing a version, adding options and
patches, installing the result and going back.

## Wiring

| BeagleBone | Signal | FPGA | Flash |
|------------|--------|------|-------|
| P9_21 (gpio0_3) | CDONE, via JP1 | CDONE | |
| P9_25 (gpio3_21) | CRESET, via JP2 | CRESET_B | |
| P9_28 (spi1_cs0) | SPI_SS | SS | S# |
| P9_29 (spi1_d0) | SPI_MISO | SDO | DQ0, data **in** |
| P9_30 (spi1_d1) | SPI_MOSI | SDI | DQ1, data **out** |
| P9_31 (spi1_sclk) | SPI_SCK | SCK | C |

The FPGA and the flash take their data on opposite pins, and the direction is
one setting for the whole SPI controller. That is why each has its own overlay.

## Why there is a patched driver

Mainline can program the FPGA but offers no way to ask for it from the command
line. `dkms/fpga-mgr.c` is the Linux 6.18.70 file plus
`dkms/fpga-mgr-firmware.patch`, which adds one write-only file,
`/sys/class/fpga_manager/<fpga>/firmware`. `dkms/ice40-spi.c` is unmodified.

BeagleBoard.org kernels do not currently enable `CONFIG_FPGA`. If yours does,
DKMS skips this build so as not to replace the kernel's own module.

## Tested

| What | Kernel | Result |
|------|--------|--------|
| Driver compiles, no warnings | stock 6.18.6, 6.18.39, 6.18.53, 6.18.70, 7.3.10, 7.4.0 | 6 of 6 |
| Same driver source and overlays, on the cape | custom 6.18.70 build | programs the FPGA; 0 errors in 533,620 bus reads |
| Flash (Macronix, 4 MB) | stock 6.18.70-bone69 | wrote and verified a design; the FPGA loaded it by itself after a reboot and at a cold power-on; 0 errors in 668,987 bus reads |
| Loading a design at boot | stock 6.18.70-bone69 | programmed about 46 s after the kernel starts; 0 errors in 653,667 bus reads |
| `kernel/build.sh`, Mac with Colima | 6.18.70-bone69 | builds; same files as the stock package plus the FPGA modules. Boots; programs the FPGA; 0 errors in 658,162 bus reads |
| Self-test design | simulation | 0 errors in 3,592 reads |
| This package, on the cape | stock 6.18.70-bone69 | programs the FPGA; 0 errors in 667,375 bus reads |

## Building

`make` builds the overlays, `make -C gateware` the self-test design, and
`dpkg-buildpackage -us -uc -b` the Debian package.

GitHub checks every pull request: the package, the driver against the newest
stock kernels, the FPGA designs and the scripts. To run the quick ones before
each commit:

```bash
git config core.hooksPath .githooks
```

## Credits and licence

GPL-2.0-only. This builds on the work of Michael Welling (BeagleWire hardware),
Patryk Mężydło (GSoC 2017 software and bus timings) and Omkar Bhilare (GSoC
2021, GPMC to Wishbone bridge). The drivers are from the Linux kernel, by Alan
Tull and Joel Holdsworth.

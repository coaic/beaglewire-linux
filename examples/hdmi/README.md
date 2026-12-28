# Colour bars on an HDMI display

Drives the iCEBreaker 12-bit DVI PMOD (the one with two connectors and an HDMI
socket) at 640x480, with test patterns chosen from the BeagleBone.

> **Plug the module in upside down, component side down, with the power off.** The
> BeagleWire's PMOD sockets are mirrored against the standard. The right way up,
> the module's supply pins meet FPGA pins, and its signal pins meet 3.3 V and
> ground. Before you power up, check with a multimeter that the module's 3.3 V and
> GND connect to the cape's.

It goes in **PMOD3 and PMOD4** together. The 24-bit version of the module looks
similar but has a different pinout, and does not work with this design.

## Try it

With the `beaglewire` package installed, copy `hdmi.bin` and `demo.py` to the
BeagleBone:

```bash
sudo beaglewire load ./hdmi.bin
sudo ./demo.py test          # check the registers and frame rate; no picture yet
sudo ./demo.py bars
sudo ./demo.py tour          # every pattern, then each bit of each colour
sudo ./demo.py colour F80    # red, green and blue, one hex digit each
sudo ./demo.py off
```

The pins are not driven until you ask for a picture. The cape's four LEDs count
frames, one step about every half second, with or without the module.

| Pattern | What to look for |
|---------|------------------|
| `bars` | White, yellow, cyan, green, magenta, red, blue, black. In another order, colours are swapped |
| `ramps` | 16 even steps from black in red, green, blue and grey. Uneven steps mean a bad data pin |
| `grid` | A white line along all four edges. Many televisions crop them |
| `tour` | Ends with one colour bit at a time, bright to very dim. A black screen for bit 3, 2 or 1 names the bad pin |

## Registers

All are 16 bits. The byte address is `0x01000000` + 2 x the word address.

| Word | Name | Use |
|------|------|-----|
| `0x00` | ID | Always `0xBE42` |
| `0x10` | CONTROL | Bit 0 drives the pins |
| `0x11` | PATTERN | 0 bars, 1 one colour, 2 ramps, 3 grid |
| `0x12` | COLOUR | The colour for pattern 1: red in bits 8-11, green 4-7, blue 0-3 |
| `0x13` | FRAMES | Frames so far, read only |

A new pattern or colour starts with the next frame, so the picture never tears.

## How it works

The module's own chip makes the HDMI signal. The FPGA gives it colour, sync, "data
enable" (this pixel is visible) and a clock.

- **Clock:** one pixel is four 100 MHz clocks, which gives 25 MHz. The standard
  says 25.175 MHz, so the picture runs at 59.5 frames per second rather than 59.9.
  Displays normally accept that.
- **Position:** `x` and `y` count through 800 x 525 pixels, of which 640 x 480 are
  visible. The rest is the gap in which the sync pulses fall.
- **To draw something else,** change `pixel` in `video.v`. It is worked out afresh
  for every pixel from `x` and `y`; there is no picture memory.

There is no sound: this is DVI over an HDMI connector.

## Tested

| What | Result |
|------|--------|
| Simulation (`make sim`): every pixel and sync pulse of a frame of each pattern | 0 errors |
| Timing | 140 MHz possible, 100 MHz needed |
| On the cape, with the module and a display | **not tested** |

The pin map comes from the published board designs of the cape and the module.

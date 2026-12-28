# A number on a 7-segment display

Shows two digits on the iCEBreaker 7-segment PMOD, either counting by itself or
written from the BeagleBone.

> **Plug the module in upside down, component side down, with the power off.** The
> BeagleWire's PMOD sockets are mirrored against the standard. The right way up,
> the module's supply pins meet FPGA pins, and its signal pins meet 3.3 V and
> ground. Before you power up, check with a multimeter that the module's 3.3 V and
> GND connect to the cape's.

It goes in **PMOD1**. The digits then face the table; a 12-wire, pin-to-pin PMOD
extension cable lets you turn them up. The cable still goes into the cape upside
down.

## Try it

With the `beaglewire` package installed, copy `seven_segment.bin` and `demo.py` to
the BeagleBone:

```bash
sudo beaglewire load ./seven_segment.bin
sudo ./demo.py test        # check the registers; the display stays off
sudo ./demo.py segments    # light one segment at a time, naming its pin
sudo ./demo.py count       # 00 to 99, twice a second
sudo ./demo.py show 42     # or hex, such as 4F
sudo ./demo.py off
```

The pins are not driven until `segments`, `count` or `show` turns them on. The
cape's four LEDs show the right-hand digit in binary, with or without the module.

**If the lit and dark segments are the wrong way round,** add `--active-high`
before the command: `sudo ./demo.py --active-high count`. Versions 1.0 and 1.1 of
the module need it, going by their published designs. `--swap` exchanges the
digits.

## Registers

All are 16 bits. The byte address is `0x01000000` + 2 x the word address.

| Word | Name | Use |
|------|------|-----|
| `0x00` | ID | Always `0xBE41` |
| `0x10` | VALUE | Two 4-bit digits, left one in bits 4-7 |
| `0x11` | CONTROL | 0 drive the pins, 1 count, 2 raw segments, 3 segments light when high, 4 swap digits |
| `0x12` | RAW | Segments A-G: right digit in bits 0-6, left in bits 8-14 |

## How it works

Both digits share the same seven segment pins, and an eighth pin picks which digit
is lit. The FPGA switches between them 381 times a second, too fast to see. It
turns the segments off around each switch; otherwise each digit would show a faint
ghost of the other.

`seven_segment.v` is the display, and `../peripherals/wb_bus.v` connects it to the
bus. To use it in the peripherals example, add it as peripheral 4.

## Tested

| What | Result |
|------|--------|
| Simulation (`make sim`): every value, both polarities, both digit orders | 0 errors in 4,334 checks |
| Timing | 136 MHz possible, 100 MHz needed |
| On the cape, with the module | **not tested** |

The pin map comes from the published board designs of the cape and the module.

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Show test patterns on an HDMI display. Load the design first:

  sudo beaglewire load ./hdmi.bin
"""
import argparse, ctypes, mmap, os, random, sys, time

# Word addresses. The byte address is 0x01000000 + 2 * word.
ID, CONTROL, PATTERN, COLOUR, FRAMES = 0x00, 0x10, 0x11, 0x12, 0x13
PATTERNS = {"bars": 0, "colour": 1, "ramps": 2, "grid": 3}


def open_bus():
    if os.geteuid():
        sys.exit("run this with sudo")
    if not os.path.exists("/proc/device-tree/chosen/overlays/BB-BEAGLEWIRE-GPMC-00A0.kernel"):
        sys.exit("the bus overlay is not loaded; run 'beaglewire check'")
    fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
    bus = (ctypes.c_uint16 * 256).from_buffer(mmap.mmap(fd, 4096, offset=0x01000000))
    if bus[ID] != 0xBE42:
        sys.exit(f"ID is {bus[ID]:#06x}, not 0xbe42: load hdmi.bin first")
    return bus


def rgb(text):
    try:
        if len(text) != 3:
            raise ValueError
        return int(text, 16)
    except ValueError:
        raise argparse.ArgumentTypeError("give three hex digits: red, green, blue, such as F80")


def show(bus, pattern, colour=0):
    bus[COLOUR] = colour
    bus[PATTERN] = PATTERNS[pattern]
    bus[CONTROL] = 1


def test(bus):
    """Check the registers and the frame rate, without driving the pins."""
    checks = errors = 0
    saved = bus[CONTROL], bus[PATTERN], bus[COLOUR]
    bus[CONTROL] = 0
    for _ in range(20000):
        pattern, colour = random.randrange(65536), random.randrange(65536)
        bus[PATTERN], bus[COLOUR] = pattern, colour
        for got, want in ((bus[PATTERN], pattern & 3), (bus[COLOUR], colour & 0xFFF),
                          (bus[ID], 0xBE42), (bus[0x20], 0)):
            checks += 1
            errors += got != want
    first, start = bus[FRAMES], time.monotonic()
    time.sleep(5)
    rate = ((bus[FRAMES] - first) & 0xFFFF) / (time.monotonic() - start)
    checks += 1
    errors += not 59 < rate < 60
    bus[PATTERN], bus[COLOUR], bus[CONTROL] = saved[1], saved[2], saved[0]
    print(f"{rate:.1f} frames per second (59.5 expected)")
    print(f"{checks} checks, {errors} errors")
    return errors


def tour(bus):
    """Every pattern in turn, then each bit of each colour."""
    for name in ("bars", "ramps", "grid"):
        print(name, flush=True)
        show(bus, name)
        time.sleep(4)
    for shift, name in ((8, "red"), (4, "green"), (0, "blue")):
        for bit in (3, 2, 1, 0):
            print(f"{name}, bit {bit} only", flush=True)
            show(bus, "colour", 1 << shift + bit)
            time.sleep(1)
    show(bus, "bars")


p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
sub = p.add_subparsers(dest="what", required=True)
sub.add_parser("test", help="check the registers and frame rate, with the pins off")
sub.add_parser("bars", help="eight colour bars")
sub.add_parser("ramps", help="16 steps each of red, green, blue and grey")
sub.add_parser("grid", help="white lines, including the outermost pixels")
sub.add_parser("colour", help="fill the screen").add_argument("rgb", type=rgb, metavar="F80")
sub.add_parser("tour", help="everything in turn")
sub.add_parser("off", help="stop driving the pins")
args = p.parse_args()

bus = open_bus()
if args.what == "test":
    sys.exit(bool(test(bus)))
elif args.what == "tour":
    tour(bus)
elif args.what == "off":
    bus[CONTROL] = 0
else:
    show(bus, args.what, getattr(args, "rgb", 0))

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Drive the 7-segment display. Load the design first:

  sudo beaglewire load ./seven_segment.bin
"""
import argparse, ctypes, mmap, os, random, sys, time

# Word addresses. The byte address is 0x01000000 + 2 * word.
ID, VALUE, CONTROL, RAW = 0x00, 0x10, 0x11, 0x12
DRIVE, COUNT, RAW_MODE, ACTIVE_HIGH, SWAP = 1, 2, 4, 8, 16
# Segment, cape pin, FPGA pin
SEGMENTS = (("A top", "B1", 37), ("B upper right", "B2", 39), ("C lower right", "B3", 42),
            ("D bottom", "B4", 44), ("E lower left", "A1", 38), ("F upper left", "A2", 41),
            ("G middle", "A3", 43))


def open_bus():
    if os.geteuid():
        sys.exit("run this with sudo")
    if not os.path.exists("/proc/device-tree/chosen/overlays/BB-BEAGLEWIRE-GPMC-00A0.kernel"):
        sys.exit("the bus overlay is not loaded; run 'beaglewire check'")
    fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
    bus = (ctypes.c_uint16 * 256).from_buffer(mmap.mmap(fd, 4096, offset=0x01000000))
    if bus[ID] != 0xBE41:
        sys.exit(f"ID is {bus[ID]:#06x}, not 0xbe41: load seven_segment.bin first")
    return bus


def digits(text):
    try:
        if len(text) > 2:
            raise ValueError
        return int(text, 16)
    except ValueError:
        raise argparse.ArgumentTypeError("give one or two digits, 0-9 or A-F")


def test(bus):
    """Check the registers. The display stays off."""
    checks = errors = 0
    saved = bus[VALUE], bus[RAW], bus[CONTROL]
    bus[CONTROL] = 0
    for _ in range(20000):
        value, raw = random.randrange(65536), random.randrange(65536)
        bus[VALUE], bus[RAW] = value, raw
        for got, want in ((bus[VALUE], value & 0xFF), (bus[RAW], raw & 0x7F7F),
                          (bus[ID], 0xBE41), (bus[0x20], 0)):
            checks += 1
            errors += got != want
    bus[VALUE], bus[RAW], bus[CONTROL] = saved
    print(f"{checks} checks, {errors} errors")
    return errors


def segments(bus, kind):
    """Light one segment at a time, to check the wiring."""
    bus[RAW] = 0
    bus[CONTROL] = DRIVE | RAW_MODE | kind
    try:
        for shift, side in ((8, "left"), (0, "right")):
            for i, (name, cape, fpga) in enumerate(SEGMENTS):
                bus[RAW] = 1 << i + shift
                print(f"{side:5}  {name:14} PMOD1 {cape}, FPGA pin {fpga}", flush=True)
                time.sleep(1)
    finally:
        bus[CONTROL] = 0


p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
p.add_argument("--active-high", action="store_true", help="for module versions 1.0 and 1.1")
p.add_argument("--swap", action="store_true", help="swap the two digits")
sub = p.add_subparsers(dest="what", required=True)
sub.add_parser("test", help="check the registers, with the display off")
sub.add_parser("segments", help="light one segment at a time")
sub.add_parser("count", help="count from 00 to 99, twice a second")
sub.add_parser("show", help="show two digits").add_argument("digits", type=digits, metavar="42")
sub.add_parser("off", help="stop driving the pins")
args = p.parse_args()

bus = open_bus()
kind = ACTIVE_HIGH * args.active_high | SWAP * args.swap
if args.what == "test":
    sys.exit(bool(test(bus)))
elif args.what == "segments":
    segments(bus, kind)
elif args.what == "count":
    bus[VALUE] = 0
    bus[CONTROL] = DRIVE | COUNT | kind
elif args.what == "show":
    bus[CONTROL] = DRIVE | kind
    bus[VALUE] = args.digits
else:
    bus[CONTROL] = 0

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Try the peripherals example. Load it first:

  sudo beaglewire load ./peripherals.bin
"""
import argparse, ctypes, math, mmap, os, random, sys, time

# Word addresses. The byte address is 0x01000000 + 2 * word.
ID, SCRATCH, UPTIME = 0x00, 0x01, 0x02
LED, LED_PWM, INPUTS = 0x10, 0x11, 0x12
PWM_TOP, PWM_DUTY = 0x20, 0x24
UART_DATA, UART_STATUS, UART_DIV, UART_CTRL = 0x30, 0x31, 0x32, 0x33
SENT, WAITING, LOST, FRAMING = 2, 4, 8, 16
CLOCK = 100_000_000


def open_bus():
    if os.geteuid():
        sys.exit("run this with sudo")
    if not os.path.exists("/proc/device-tree/chosen/overlays/BB-BEAGLEWIRE-GPMC-00A0.kernel"):
        sys.exit("the bus overlay is not loaded; run 'beaglewire check'")
    fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
    bus = (ctypes.c_uint16 * 256).from_buffer(mmap.mmap(fd, 4096, offset=0x01000000))
    if bus[ID] != 0xBE40:
        sys.exit(f"ID is {bus[ID]:#06x}, not 0xbe40: load peripherals.bin first")
    return bus


def test(bus, seconds):
    errors = checks = 0

    def expect(what, got, want):
        nonlocal errors, checks
        checks += 1
        if got != want:
            errors += 1
            if errors <= 10:
                print(f"{what}: got {got:#x}, expected {want:#x}")

    saved = [(a, bus[a]) for a in (SCRATCH, LED, LED_PWM, PWM_TOP, *range(0x24, 0x28), UART_DIV)]
    masks = {SCRATCH: 0xFFFF, LED: 0xF, PWM_TOP: 0xFFFF, UART_DIV: 0xFFFF,
             **{PWM_DUTY + i: 0xFFFF for i in range(4)}}
    bus[LED_PWM] = 0
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        want = {a: random.randrange(65536) for a in masks}
        for a, v in want.items():
            bus[a] = v
        for a, v in want.items():
            expect(f"register {a:#04x}", bus[a], v & masks[a])
        for a in (0x0F, 0x1F, 0x2F, 0x3F, 0x40, 0xFF):      # nothing here
            expect(f"empty address {a:#04x}", bus[a], 0)
    print(f"registers: {checks} checks, {errors} errors")

    # UART, connected to itself inside the FPGA. The pins are not used.
    before, sent = checks, 0
    bus[UART_CTRL] = 1
    for baud in (115200, 1000000):
        bus[UART_DIV] = round(CLOCK / baud)
        time.sleep(0.001)
        while bus[UART_DATA]:
            pass
        bus[UART_STATUS] = 0
        for _ in range(5):
            data = [random.randrange(256) for _ in range(200)]
            for b in data:
                bus[UART_DATA] = b
            time.sleep(200 * 10 / baud + 0.01)
            expect("UART status", bus[UART_STATUS], SENT | WAITING)
            for b in data:
                expect("UART byte", bus[UART_DATA], 0x8000 | b)
            expect("UART empty", bus[UART_DATA], 0)
            sent += len(data)
    bus[UART_CTRL] = 0
    print(f"UART loopback: {sent} bytes, {checks - before} checks")

    for a, v in saved:
        bus[a] = v
    print(f"{checks} checks, {errors} errors")
    return errors


def breathe(bus, seconds):
    bus[PWM_TOP] = 49999                                    # 2 kHz
    bus[LED_PWM] = 0xF
    start = time.monotonic()
    while (t := time.monotonic() - start) < seconds:
        for i in range(4):
            level = (1 + math.sin(2 * math.pi * (t / 2 - i / 8))) / 2
            bus[PWM_DUTY + i] = round(level ** 2 * 50000)
        time.sleep(0.01)
    for i in range(4):
        bus[PWM_DUTY + i] = 0
    bus[LED_PWM] = 0


def inputs(bus, seconds):
    last, end = None, time.monotonic() + seconds
    while time.monotonic() < end:
        v = bus[INPUTS]
        if v != last:
            print(f"buttons {v & 1} {v >> 1 & 1}   switches {v >> 2 & 1} {v >> 3 & 1}", flush=True)
            last = v
        time.sleep(0.01)


p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
p.add_argument("what", choices=("test", "breathe", "inputs"),
               help="check every peripheral, fade the LEDs, or watch the buttons and switches")
p.add_argument("--seconds", type=float, default=10)
args = p.parse_args()
sys.exit(bool({"test": test, "breathe": breathe, "inputs": inputs}[args.what](open_bus(), args.seconds)))

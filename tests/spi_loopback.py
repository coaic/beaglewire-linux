#!/usr/bin/env python3
# SPI1 loopback. Needs BB-SPIDEV1 loaded, the cape removed and P9_29 wired to
# P9_30. Run as root on the BBB.
import os
import spidev

s = spidev.SpiDev()
s.open(1, 0)
ok = tot = 0
for mode in (0, 1):
    s.mode = mode
    for hz in (100000, 1000000, 10000000):
        s.max_speed_hz = hz
        for n in (4, 64, 2048):
            tx = list(os.urandom(n))
            rx = list(s.xfer2(list(tx)))
            tot += 1
            ok += tx == rx
            if tx != rx:
                print("FAIL", mode, hz, n)
print(f"{ok}/{tot} passed")

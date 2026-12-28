# Several peripherals on one Wishbone bus

LEDs and buttons, PWM and a UART inside the FPGA, each at its own address in the
BeagleBone's memory. Use it as a starting point for your own design.

```
BeagleBone --GPMC--> gpmc_to_wishbone --> wb_single --> wb_intercon --+-- 0 system
                                                                      +-- 1 GPIO
                                                                      +-- 2 PWM
                                                                      +-- 3 UART
```

## Try it

With the `beaglewire` package installed, copy `peripherals.bin` and `demo.py` to
the BeagleBone:

```bash
sudo beaglewire load ./peripherals.bin
sudo ./demo.py test       # check every peripheral
sudo ./demo.py breathe    # fade the four LEDs
sudo ./demo.py inputs     # watch the buttons and DIP switches
```

## Registers

All are 16 bits. The byte address is `0x01000000` + 2 x the word address.

| Word | Name | Use |
|------|------|-----|
| `0x00` | ID | Always `0xBE40` |
| `0x01` | SCRATCH | Holds whatever you write |
| `0x02` | UPTIME | Counts up every 65,536 clocks (0.66 ms) |
| `0x10` | LED | One bit per LED |
| `0x11` | LED_PWM | Bits set here make that LED follow its PWM channel |
| `0x12` | INPUTS | Bits 0-1 buttons, 2-3 DIP switches, as raw pin levels |
| `0x20` | PWM_TOP | One PWM cycle is this + 1 clocks of 10 ns |
| `0x24`-`0x27` | PWM_DUTY | Clocks on per cycle, channels 0-3 |
| `0x30` | UART_DATA | Write to send. Read to take a byte; bit 15 is set if there was one |
| `0x31` | UART_STATUS | 0 send FIFO full, 1 all sent, 2 byte waiting, 3 byte lost, 4 framing error. Write to clear 3 and 4 |
| `0x32` | UART_DIV | Clocks per bit; 868 is 115200 baud |
| `0x33` | UART_CTRL | Bit 0 loopback, bit 1 drive the TX pin |

**UART pins:** TX is FPGA pin 39 and RX is pin 42, on PMOD1. TX is not driven
until you set bit 1 of UART_CTRL. Check which way round your adapter is before
you do. The pins are 3.3 V.

## Add your own peripheral

1. Write a module with the same ports as `wb_gpio`: when `stb` is high, act on
   `we`, `adr` and `wdata`, or put the answer on `rdata`, and raise `ack`.
2. In `top.v`, raise `N` by one and connect your module as number `N-1`. It gets
   the 16 words from `(N-1) * 0x10`.
3. Run `make sim`, then `make`.

Two things to know:

- **Answer quickly.** The GPMC setup here has no way to wait, so `ack` must come
  within 4 clocks. For anything slower, start it with one access and fetch the
  result with another, as the UART does.
- **Each access reaches your peripheral once.** The bridge holds its signals for
  many clocks; `wb_single` turns that into one cycle. Without it, one read of
  UART_DATA would throw away several bytes.

## Tested

| What | Result |
|------|--------|
| On the cape, stock 6.18.70-bone69 | 0 errors in 1,054,106 checks, including 2,000 bytes of UART loopback at 115200 and 1,000,000 baud |
| LEDs fading, and both buttons (1 when pressed) | Checked by eye on the cape |
| Simulation (`make sim`) | 0 errors in 2,680 checks, including the UART pins and PWM timing |
| Timing | 133 MHz possible, 100 MHz needed |
| UART with something connected to PMOD1 | **not tested** |

The layout follows Omkar Bhilare's `bar_graph` example from
[BeagleWire/BeagleWire](https://github.com/BeagleWire/BeagleWire) (GSoC 2021),
whose GPMC bridge this uses. In that example the first address of the second
peripheral, `0x40`, reaches neither one; here every address is covered.

# Building your own kernel (optional)

**You do not need this to use the BeagleWire.** The stock kernel plus the
`beaglewire` package is enough. Build your own if you want to change the kernel
config, apply a patch, or have the FPGA driver included in the kernel.

This makes a normal Debian package from BeagleBoard.org's own build scripts
([RobertCNelson/bb-kernel](https://github.com/RobertCNelson/bb-kernel)). It was
developed on an Apple Silicon Mac.

## On a Mac

```zsh
brew install colima docker
colima start --cpu 8 --memory 16 --disk 60    # choose what your Mac can spare
cd kernel
./build.sh
```

That is all: the compiler, the sources and the build live inside the Colima
VM, and the finished package appears in `kernel/out/`. On Linux, install Docker
and run the same `./build.sh`; that has not been tested.

On an 8-core M2 with those settings, compiling from scratch took 38 minutes, and a
repeat build about 12, because compiled files are cached. The first run also
downloads the sources. The build volume uses about 6 GB.

```zsh
./build.sh tags              # recent kernels to choose from
./build.sh 6.18.70-bone69    # build a particular one
./build.sh wait              # pick up a build after pressing Ctrl-C
./build.sh clean             # delete the sources and compiler cache
colima stop                  # give the memory back
```

## Changing it

- **Config:** add lines to `beaglewire.config`. The build stops if any of them
  does not survive into the final config, which is what happens to a misspelt
  option. (The iCE40 one is `FPGA_MGR_ICE40_SPI`, not `FPGA_ICE40_SPI`.)
- **Patches:** put `git format-patch` files in `patches/`. The patch in
  `../dkms` is always applied too.
- **Name:** `SUFFIX=-mine ./build.sh` gives `6.18.70-bone69-mine`. Keep a
  suffix, so your kernel cannot replace the stock one.

## Installing it

```zsh
scp out/linux-image-*.deb debian@beaglebone.local:
```

Then on the BeagleBone:

```bash
grep uname_r /boot/uEnv.txt          # write this down: it is your way back
sudo apt install ./linux-image-6.18.70-bone69-bw1_*.deb
grep uname_r /boot/uEnv.txt          # should now name the new kernel
sudo reboot
```

Installing the package switches `/boot/uEnv.txt` to the new kernel for you. So
does every later BeagleBoard.org kernel update, which will move you back to the
stock kernel. To prevent that: `sudo apt-mark hold bbb.io-kernel-6.18-bone`.

**If it does not boot,** put the SD card in another computer (one that can
write ext4) and restore the old `uname_r` line in `/boot/uEnv.txt`. A serial
cable on the J1 header shows what went wrong.

## Why it is built this way

The things that cost us time, so they need not cost you any:

- **macOS cannot build it directly.** The kernel needs GNU tools and a
  case-sensitive disk; hence the Linux VM.
- **Do not compile in a folder shared with the Mac.** Ours took 85 minutes that
  way and 38 on the VM's own disk.
- **Do not edit the kernel source in place.** The build scripts reset it every
  time. Use `patches/`.

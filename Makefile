VERSION := $(shell sed -n '1s/.*(\(.*\)).*/\1/p' debian/changelog)
OVERLAYS := $(patsubst %.dtso,%.dtbo,$(wildcard overlays/*.dtso))
CPP ?= cpp
DTC ?= dtc

all: $(OVERLAYS)

%.dtbo: %.dtso
	$(CPP) -nostdinc -undef -D__DTS__ -x assembler-with-cpp -Ioverlays/include $< | $(DTC) -q -@ -I dts -O dtb -o $@ -

install: all
	install -Dm755 tools/beaglewire $(DESTDIR)/usr/bin/beaglewire
	install -d $(DESTDIR)/usr/lib/firmware/beaglewire $(DESTDIR)/usr/src/beaglewire-$(VERSION)
	install -m644 $(OVERLAYS) $(DESTDIR)/usr/lib/firmware/
	install -m644 gateware/selftest.bin $(DESTDIR)/usr/lib/firmware/beaglewire/
	install -m644 dkms/Makefile dkms/fpga-mgr.c dkms/ice40-spi.c $(DESTDIR)/usr/src/beaglewire-$(VERSION)/

clean:
	$(RM) overlays/*.dtbo
	$(MAKE) -C dkms clean

.PHONY: all install clean

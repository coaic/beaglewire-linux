obj-m := fpga-mgr.o ice40-spi.o

KVER ?= $(shell uname -r)
KDIR ?= /lib/modules/$(KVER)/build

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules

clean:
	$(RM) -r *.o *.ko *.mod *.mod.c .*.cmd .module-common.* Module.symvers modules.order

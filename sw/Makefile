CC      = riscv64-unknown-elf-gcc
OBJCOPY = riscv64-unknown-elf-objcopy
OBJDUMP = riscv64-unknown-elf-objdump

CFLAGS  = -march=rv32imc_zicsr_zifencei -mabi=ilp32 -O2 -Wall -Wextra -ffreestanding -nostdlib
LDFLAGS = -T link.ld -nostartfiles -nostdlib -lgcc

all: firmware.hex firmware.dis

firmware.elf: crt0.S firmware.c link.ld soc_memory_map.h
	$(CC) $(CFLAGS) $(LDFLAGS) crt0.S firmware.c -o $@

firmware.hex: firmware.elf
	$(OBJCOPY) -O verilog $< $@

firmware.dis: firmware.elf
	$(OBJDUMP) -d -S $< > $@

clean:
	rm -f firmware.elf firmware.hex firmware.dis

.PHONY: all clean

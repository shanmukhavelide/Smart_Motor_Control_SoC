# RISC-V VeeR EL2 Based Smart Motor Control SoC — Complete Project Report

---

## 1. Project Proposal

### 1.1 Background & Problem Statement
Closed-loop motor control systems (BLDC/PMSM/stepper actuators) require deterministic instruction execution alongside tightly synchronized peripheral interfaces: programmable PWM gate drive, high-speed SPI encoder readout, real-time 64-bit timing interrupts, digital fault/Hall GPIO sensing, UART host telemetry, and local status feedback via a 4-digit multiplexed 7-segment display. Building this as a custom RISC-V SoC requires both synthesizable AXI4/AXI4-Lite hardware integration and an automated pre-silicon verification flow combining bare-metal RISC-V C firmware and UVM 1.2 Multi-VIP verification.

### 1.2 Objectives & IP Scope
1. **CPU & Memory Subsystem (Mandatory):** Integrate a real **VeeR EL2** RISC-V core (`el2_veer_wrapper`, `RV32IMC`, AXI4 build with ICCM/DCCM/I-Cache disabled), dual-port **64 KB IMEM** (`axi_imem.sv`) preloaded with compiled firmware (`sw/firmware.hex`), and byte-addressable **64 KB DMEM** (`axi_dmem.sv`).
2. **AXI4 Interconnect & Bridge (Mandatory):** Bridge the 64-bit VeeR LSU AXI4 master (`axi_64to32_bridge.sv`) into a 2-Master x 8-Slave crossbar (`axi_interconnect_wrap_2x8.v`) supporting concurrent external AXI4 host verification (`S01`).
3. **General Peripherals (Mandatory):** Integrate AXI4-Lite **UART** (`M02`), 32-bit **GPIO** (`M03`), and 64-bit **Hardware Timer** (`M04`) with interrupt routing to the VeeR PIC.
4. **Motor-Control Peripherals (Application Specific):** Integrate AXI4-Lite **SPI Master** (`M05`), **4-Digit 7-Segment Display** (`M06`), and **8-bit PWM Generator** (`M07`), while removing unrelated legacy IPs (`AES`, `I2C`, external `DMA`).
5. **End-to-End Verification:** Verify real RISC-V C firmware execution plus an 11-test UVM 1.2 regression (`tb_soc_uvm_top`) and unified `tb_top` with zero warnings, errors, fatals, or scoreboard mismatches.

---

## 2. Architecture Specification (SoC Hardware & Block Diagram)

![Smart Motor Control SoC Hardware Block Diagram](smart_motor_control_soc_block_diagram.png)

### 2.1 Architectural Overview
The top-level integration module [rtl/smart_controlsoc_top.v](../rtl/smart_controlsoc_top.v) operates on a synchronous `100 MHz` system clock (`sys_clk`, `10 ns` period) with active-low synchronous reset (`sys_rst_n`):
- **RISC-V VeeR EL2 Core (`el2_veer_wrapper`):** Reconfigured via `configs/veer.config` (`-set build_axi4 -set iccm_enable=0 -set dccm_enable=0 -set icache_enable=0`). Instruction fetches traverse a 64-bit AXI4 IFU port directly connected to IMEM Port A, while data loads/stores issue through the 64-bit LSU AXI4 master (`S00`) when `cpu_boot_en_i=1`.
- **64-to-32 AXI4 Bridge (`axi_64to32_bridge.sv`):** Converts 64-bit LSU transactions to 32-bit AXI4 transactions with dynamic lane steering (`araddr[2]` / `awaddr[2]`), 8-to-4-bit `WSTRB` selection, and burst splitting for 64-bit accesses.
- **2x8 AXI4 Crossbar (`axi_interconnect_wrap_2x8.v`):** Arbitrates two 32-bit AXI4 masters (`S00` bridged CPU LSU, `S01` external host/UVM BFM) across eight 32-bit slaves (`M00`–`M07`).
- **Dual-Port IMEM (`M00`, `axi_imem.sv`) & DMEM (`M01`, `axi_dmem.sv`):** Each provides `65,536` bytes (`16,384 x 32-bit` words). IMEM loads `sw/firmware.hex` via `$readmemh` and arbitrates 64-bit read-only IFU fetches alongside 32-bit AXI `M00` R/W debug access; DMEM implements per-byte `WSTRB[3:0]` writes for `.data`, `.bss`, and stack.
- **UART (`M02`, `axi_uart_top.v`):** Full-duplex 8N1 serial controller with programmable baud divisor, 16-entry FIFOs, and interrupt line routed to VeeR PIC `pic_ext_ints[0]`.
- **GPIO (`M03`, `axi_gpio_top.sv`):** 32-bit bidirectional tri-state controller with direct output, atomic `SET`/`CLEAR`/`TOGGLE`, 2-stage synchronized inputs, edge interrupts (`pic_ext_ints[1]`), and W1C clearing.
- **64-bit Timer (`M04`, `axi_timer_top.sv`):** Free-running `mtime` counter (`CFG0` prescaler/step), `mtimecmp` comparator, software `INTR_TEST0`, and compare-match IRQ (`pic_ext_ints[2]`).
- **SPI Master (`M05`, `axi_spi_top.v`):** Configurable clock ratio (`SPI_RCLK`), TX/RX FIFOs, manual/auto chip select (`spi_cs_n_o`), MSB-first full-duplex shift logic, and interrupt (`pic_ext_ints[3]`).
- **7-Segment Display (`M06`, `axi_seven_seg_top.v`):** 4-digit time-multiplexed controller driving `seven_seg_an_o[3:0]`, `seven_seg_o[6:0]`, and `seven_seg_dp_o` with hex decode, raw bypass, polarity control, and programmable refresh divider.
- **PWM Generator (`M07`, `myip_v1_0.v`):** 8-bit modulo-256 duty comparator (`PWM_DUTY_REG`, `0x00`=0% to `0xFF`=100%) driving `pwm_out_o`.

---

## 3. GitHub Account & Repository Workflow Steps

1. **Create GitHub Account:** Sign up at [https://github.com](https://github.com), verify email, enable 2FA, and choose username (`<github-user>`).
2. **Configure Git Identity & SSH Keys on Linux:**
   ```bash
   git config --global user.name "<Your Name>"
   git config --global user.email "<your_email@example.com>"
   ssh-keygen -t ed25519 -C "<your_email@example.com>"
   cat ~/.ssh/id_ed25519.pub   # Add key under GitHub -> Settings -> SSH and GPG keys
   ssh -T git@github.com
   ```
3. **Initialize, Commit & Push `Smart_Motor_Control_SoC`:**
   ```bash
   cd /home/student/179/Smart_Motor_Control_SoC
   git init -b main
   git add rtl/ sw/ tb/ doc/ filelist.f run_*.sh view_verdi_soc.sh README.md
   git commit -m "Complete VeeR EL2 Smart Motor Control SoC with IMEM, DMEM, AXI 2x8, UVM & Reports"
   git remote add origin git@github.com:<github-user>/Smart_Motor_Control_SoC.git
   git push -u origin main
   ```

---

## 4. RISC-V Toolchain & Simulation Environment Setup

1. **RISC-V GNU Toolchain (`riscv64-unknown-elf-gcc` multilib for RV32IMC):**
   ```bash
   # Verify toolchain installation (pre-installed in /opt/riscv/bin)
   export PATH=/opt/riscv/bin:$PATH
   riscv64-unknown-elf-gcc --version
   ```
2. **Firmware Build Flags (`sw/Makefile`):**
   - Compiler: `riscv64-unknown-elf-gcc`
   - Architecture/ABI: `-march=rv32imc_zicsr_zifencei -mabi=ilp32 -O2 -Wall -Wextra -ffreestanding -nostdlib`
   - Linker: `-T link.ld -nostartfiles -nostdlib -lgcc`
   - Image generation: `riscv64-unknown-elf-objcopy -O verilog firmware.elf firmware.hex` (`@00000000` IMEM text + `@00000248` `.data` LMA copied into DMEM `0x1000_0000` by `crt0.S`).
   ```bash
   make -C sw clean && make -C sw all
   ```
3. **VeeR EL2 Core Configuration & Synopsys VCS/Verdi Setup:**
   ```bash
   cd rtl/Cores-VeeR-EL2 && RV_ROOT=$(pwd) perl configs/veer.config \
     -target=default -set build_axi4 -set iccm_enable=0 -set dccm_enable=0 -set icache_enable=0
   RV_ROOT=$(pwd) perl tools/picmap -total_int=31 > snapshots/default/pic_map_auto.svh

   export VCS_HOME=/home/student/snps_tools_target/vcs/U-2023.03
   export VERDI_HOME=/home/student/snps_tools_target/verdi/U-2023.03-SP1
   export SNPSLMD_LICENSE_FILE=27021@14.139.1.126
   export PATH=$VCS_HOME/bin:$VERDI_HOME/bin:$PATH
   ```

---

## 5. System & Peripheral Address Map

| Port | Peripheral / Memory | Base Address | Address Range | Size | Key Registers (`Offset`) |
| :---: | :--- | :---: | :---: | :---: | :--- |
| `M00` | **IMEM** (Dual-Port SRAM) | `0x0000_0000` | `0x0000_0000`–`0x0000_FFFF` | 64 KB | Word/Half/Byte instruction & AXI `M00` R/W space |
| `M01` | **DMEM** (Data SRAM) | `0x1000_0000` | `0x1000_0000`–`0x1000_FFFF` | 64 KB | `.data`, `.bss`, stack with byte strobes `WSTRB[3:0]` |
| `M02` | **UART** | `0x4000_0000` | `0x4000_0000`–`0x4000_0FFF` | 4 KB | `RBR/THR` (`0x00`), `IER` (`0x04`), `BAUD_DIV` (`0x08`), `LCR` (`0x0C`), `LSR` (`0x14`) |
| `M03` | **GPIO (32-bit)** | `0x4000_2000` | `0x4000_2000`–`0x4000_2FFF` | 4 KB | `INFO` (`0x00`), `CFG` (`0x04`), `MODE_0/1` (`0x08/0x0C`), `IN` (`0x100`), `OUT` (`0x180`), `SET/CLR/TGL` (`0x200/280/300`), `RISE_EN` (`0x380`), `INTRPT_STATUS` (`0x580`) |
| `M04` | **64-bit Timer** | `0x4000_4000` | `0x4000_4000`–`0x4000_4FFF` | 4 KB | `CTRL` (`0x004`), `INTR_EN0` (`0x100`), `INTR_STATE0` (`0x104`), `INTR_TEST0` (`0x108`), `CFG0` (`0x10C`), `V_LOWER0/UPPER0` (`0x110/114`), `COMPARE_L0/U0` (`0x118/11C`) |
| `M05` | **SPI Master** | `0x4000_6000` | `0x4000_6000`–`0x4000_6FFF` | 4 KB | `RCLK` (`0x30`), `SRR` (`0x40`), `CR` (`0x60`), `SR` (`0x64`), `DTR` (`0x68`), `DRR` (`0x6C`), `SSR` (`0x70`) |
| `M06` | **7-Segment Display** | `0x4000_8000` | `0x4000_8000`–`0x4000_8FFF` | 4 KB | `DATA` (`0x00`), `CTRL` (`0x04`), `DP` (`0x08`), `RAW` (`0x0C`), `STATUS` (`0x10`) |
| `M07` | **PWM Generator** | `0x4000_A000` | `0x4000_A000`–`0x4000_AFFF` | 4 KB | `PWM_DUTY` (`0x00` — 8-bit duty cycle `0x00..0xFF`) |

---

## 6. Comprehensive Testplan (with Internal / External Column)

Full machine-readable testplan is maintained in [doc/Smart_ControlSoC_Testplan.csv](Smart_ControlSoC_Testplan.csv) (`24` testcases spanning all mandatory and application IPs, classifying every testcase as `Internal`, `External`, or `Internal & External`).

---

## 7. All VIP CSV Files & SystemVerilog Interface Files

Interface CSV definitions reside in `doc/interfaces/`:
- [uart_interface.csv](interfaces/uart_interface.csv) <-> [uart_vip_if.sv](../tb/uart.vip_uvm_tb/uart_vip_if.sv) (`uart_rx_i`, `uart_tx_o`, `uart_interrupt_o`)
- [gpio_interface.csv](interfaces/gpio_interface.csv) <-> [gpio_vip_if.sv](../tb/gpio.vip_uvm_tb/gpio_vip_if.sv) (`inout gpio_io[31:0]`, `drv_data`, `drv_en`, `gpio_interrupt_o`)
- [spi_interface.csv](interfaces/spi_interface.csv) <-> [spi_vip_if.sv](../tb/spi.vip_uvm_tb/spi_vip_if.sv) (`spi_clk_o`, `spi_cs_n_o`, `spi_mosi_o`, `spi_miso_i`)
- [pwm_interface.csv](interfaces/pwm_interface.csv) <-> [pwm_vip_if.sv](../tb/pwm.vip_uvm_tb/pwm_vip_if.sv) (`pwm_out_o`)
- [seven_seg_interface.csv](interfaces/seven_seg_interface.csv) <-> [seven_seg_vip_if.sv](../tb/seven_seg.vip_uvm_tb/seven_seg_vip_if.sv) (`seven_seg_o[6:0]`, `seven_seg_dp_o`, `seven_seg_an_o[3:0]`)
- [timer_interface.csv](interfaces/timer_interface.csv) (`timer_irq_o`)
- [cpu_axi_interface.csv](interfaces/cpu_axi_interface.csv) <-> [cpu_bfm_if.sv](../tb/soc_uvm/interfaces/cpu_bfm_if.sv) (`cpu_boot_en`, `axi_*` `S01` BFM, `cpu_trace_*`)

---

## 8. UVM 1.2 Testbench Block Diagram & All UVM IPs

![UVM 1.2 Testbench Block Diagram](uvm_testbench_block_diagram.png)

- **Top Testbenches:** [tb_soc_uvm_top.sv](../tb/soc_uvm/tb_soc_uvm_top.sv) (11 tests via `./run_soc_uvm.sh all`) and [tb_top.sv](../tb/tb_top.sv) (`soc_top_test` via `./run_uvm_tb_top.sh`).
- **VIP Agents & Scoreboards in `soc_env`:** `uart_vip_agent`/`uart_vip_scoreboard`, `gpio_vip_agent`/`gpio_vip_scoreboard`, `spi_vip_agent`/`spi_vip_scoreboard`, `pwm_vip_agent`/`pwm_vip_scoreboard` (passive), and `seven_seg_vip_agent`/`seven_seg_vip_scoreboard` (passive), coordinated by `soc_virtual_sequencer` and `cpu_bfm_if`.
- **Verified Results:** All 11 tests in `./run_soc_uvm.sh all` and `soc_top_test` in `./run_uvm_tb_top.sh` passed with `UVM_WARNING: 0`, `UVM_ERROR: 0`, `UVM_FATAL: 0`, and `0` scoreboard mismatches.

---

## 9. C Test Case, UVM Test Case & Verified Waveform Snippets

### 9.1 Bare-Metal RISC-V C Test Case (`sw/firmware.c`)
- Verifies `.data` copy & `.bss` zero-init in DMEM (`0x1000_0000`), runs 64-bit Timer compare-match + W1C clear (`M04`), transmits `'M'` (`0x4D`) on UART (`M02`), exchanges `0xA5`/`0x5A` over SPI (`M05`), programs `50%` PWM duty (`128/256`, `M07`), configures `'123.4'` (`0x1234`, `DP=0x2`) on the 7-segment display (`M06`), and outputs `0x0000_900D` on GPIO (`M03`) across `209` committed instructions.

### 9.2 UVM Test Case (`tb/soc_uvm/soc_firmware_test.sv` & `seven_seg_test.sv`)
- `soc_firmware_test` sets `cfg.cpu_vif.cpu_boot_en = 1'b1`, drives SPI MISO `0x5A` via `fw_spi_slave_seq`, waits for `GPIO[15:0] == 16'h900D`, and invokes `pwm_sb.check_pwm_waveform(128, 256)`, `seven_seg_sb.check_display_hex(16'h1234, 4'b0010)`, and `spi_sb.check_spi_transfer(8'hA5, 8'h5A, 8'h5A)`.
- `seven_seg_test` additionally validates reset blanking, hex display (`0x1234`, `0xABCD`), raw bypass (`0x8679383F`), and disable blanking.

### 9.3 Waveform Captures (Synopsys VCS / Verdi `smart_controlsoc.fsdb`)
- **CPU Boot & IMEM/DMEM/AXI:** [01_veer_el2_cpu.png](waveforms/01_veer_el2_cpu.png), [02_imem_m00.png](waveforms/02_imem_m00.png), [03_dmem_m01.png](waveforms/03_dmem_m01.png), [04_axi_crossbar_2x8.png](waveforms/04_axi_crossbar_2x8.png)
- **Peripherals:** [05_uart_m02.png](waveforms/05_uart_m02.png), [05b_uart_m02_rx_irq.png](waveforms/05b_uart_m02_rx_irq.png), [06_gpio_m03.png](waveforms/06_gpio_m03.png), [07_timer_m04.png](waveforms/07_timer_m04.png), [08_spi_m05.png](waveforms/08_spi_m05.png), [09_seven_seg_m06.png](waveforms/09_seven_seg_m06.png), [10_pwm_m07.png](waveforms/10_pwm_m07.png)

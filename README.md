# RISC-V VeeR EL2 Based Smart Motor Control SoC

![RISC-V VeeR EL2 Smart Motor Control SoC Architecture](doc/smart_motor_control_soc_block_diagram.png)

[![ISA](https://img.shields.io/badge/ISA-RISC--V%20RV32IMC-blue.svg)](#)
[![Core](https://img.shields.io/badge/CPU-VeeR%20EL2%20(AXI4)-green.svg)](#)
[![Interconnect](https://img.shields.io/badge/Interconnect-AXI4%202x8%20%2B%2064--to--32%20Bridge-orange.svg)](#)
[![Verification](https://img.shields.io/badge/Simulation-Synopsys%20VCS%20%2F%20Verdi%20%2F%20UVM%201.2-purple.svg)](#)
[![Status](https://img.shields.io/badge/Test%20Status-All%20Pass%20(0%20Errors)-brightgreen.svg)](#)

---

## 1. Executive Summary & Architecture Overview

The **Smart Motor Control SoC** integrates a Western Digital / CHIPS Alliance **VeeR EL2** RISC-V processor (`el2_veer_wrapper`, AXI4 build with ICCM/DCCM/I-Cache disabled so all fetches and data accesses traverse system AXI4 memories) with a **2-Master x 8-Slave AXI4 Crossbar Interconnect** (`axi_interconnect_wrap_2x8`) and a dedicated 64-bit-to-32-bit LSU bridge (`axi_64to32_bridge`).

### Integrated IP Suite
* **Mandatory General IPs:**
  * **CPU Core:** RISC-V **VeeR EL2** (`rtl/Cores-VeeR-EL2/`) with 64-bit AXI4 IFU and LSU masters + PIC interrupts.
  * **IMEM (`M00`, `0x0000_0000`):** 64 KB Dual-Port AXI4 Instruction Memory (`rtl/mem_directory/axi_imem.sv`) providing a direct 64-bit read port for CPU IFU and a 32-bit AXI4 R/W port via `M00`, preloaded with `sw/firmware.hex`.
  * **DMEM (`M01`, `0x1000_0000`):** 64 KB 32-bit AXI4 Data Memory (`rtl/mem_directory/axi_dmem.sv`) with per-byte write strobes for `.data`, `.bss`, and stack.
  * **AXI Interconnect & Bridge (`rtl/interconnect/`):** `axi_interconnect_wrap_2x8.v` (`S00` CPU LSU via `axi_64to32_bridge`, `S01` external AXI master) arbitrates across 8 slaves (`M00`–`M07`).
  * **UART (`M02`, `0x4000_0000`):** AXI4-Lite full-duplex UART (`rtl/uart_directory/axi_uart_top.v`) with FIFO, programmable baud divisor, and RX/TX interrupts.
  * **GPIO (`M03`, `0x4000_2000`):** 32-bit AXI4-Lite GPIO controller (`rtl/gpio_directory/`) with atomic Set/Clear/Toggle and edge-triggered interrupts.
  * **Hardware Timer (`M04`, `0x4000_4000`):** 64-bit AXI4-Lite timer (`rtl/timer_directory/`) with prescaler, `mtime` counter, `mtimecmp` compare match, and interrupt output.
* **Smart Motor Control Application IPs:**
  * **SPI Master (`M05`, `0x4000_6000`):** AXI4-Lite SPI controller (`rtl/spi_directory/`) for high-speed sensor/encoder transfers.
  * **7-Segment Display (`M06`, `0x4000_8000`):** 4-digit multiplexed AXI4-Lite 7-segment display controller (`rtl/seven_seg_directory/axi_seven_seg_top.v`) supporting hex-to-7-segment decoding, decimal points, active-high/low polarity, and configurable refresh divider.
  * **PWM Generator (`M07`, `0x4000_A000`):** 8-bit programmable AXI4-Lite PWM generator (`rtl/pwm_directory/`) for motor inverter gate control.

### System & UVM Verification Block Diagrams
| SoC Hardware Architecture (`smart_controlsoc_top`) | UVM 1.2 Multi-VIP Testbench (`tb_soc_uvm_top`) |
| :---: | :---: |
| ![SoC Hardware Architecture](doc/smart_motor_control_soc_block_diagram.png) | ![UVM 1.2 Testbench Architecture](doc/uvm_testbench_block_diagram.png) |

---

## 2. Peripheral & Memory Address Map

| Subsystem | Crossbar Port | Base Address | Address Range | Description |
| :--- | :---: | :---: | :---: | :--- |
| **IMEM (64 KB)** | `M00` (+ IFU Port A) | `0x0000_0000` | `0x0000_0000` – `0x0000_FFFF` | Dual-port instruction memory (`sw/firmware.hex`) |
| **DMEM (64 KB)** | `M01` | `0x1000_0000` | `0x1000_0000` – `0x1000_FFFF` | Byte-addressable data SRAM (`.data`, `.bss`, stack) |
| **UART** | `M02` | `0x4000_0000` | `0x4000_0000` – `0x4000_0FFF` | Telemetry & serial host interface |
| **GPIO (32-bit)** | `M03` | `0x4000_2000` | `0x4000_2000` – `0x4000_2FFF` | Hall/fault inputs, status outputs, edge IRQs |
| **Hardware Timer** | `M04` | `0x4000_4000` | `0x4000_4000` – `0x4000_4FFF` | 64-bit `mtime`/`mtimecmp` + prescaler + IRQ |
| **SPI Master** | `M05` | `0x4000_6000` | `0x4000_6000` – `0x4000_6FFF` | Encoder / external SPI peripheral link |
| **7-Segment Display** | `M06` | `0x4000_8000` | `0x4000_8000` – `0x4000_8FFF` | 4-digit multiplexed readout + decimal points |
| **PWM Generator** | `M07` | `0x4000_A000` | `0x4000_A000` – `0x4000_AFFF` | 8-bit duty-cycle PWM output |

---

## 3. Register Map Highlights

### 3.1 7-Segment Display Controller (`0x4000_8000`)
| Offset | Register | Access | Description |
| :---: | :--- | :---: | :--- |
| `0x00` | `SEG_DATA_REG` | R/W | `[15:0]`: 4-nibble display value (digits 3..0) |
| `0x04` | `SEG_CTRL_REG` | R/W | `[0]`: Enable, `[1]`: Hex Decode Enable, `[2]`: Polarity, `[7:4]`: Refresh Divider (`refresh_div + 1` cycles/digit) |
| `0x08` | `SEG_DP_REG` | R/W | `[3:0]`: Per-digit decimal point enable |
| `0x0C` | `SEG_RAW0_REG` | R/W | Raw segments `{dp, g..a}` for digits `[1:0]` when hex decode is off |
| `0x10` | `SEG_RAW1_REG` | R/W | Raw segments `{dp, g..a}` for digits `[3:2]` when hex decode is off |
| `0x14` | `SEG_STATUS_REG` | RO | `[1:0]`: Active scan digit index, `[7:4]`: Active anode |

*(See [sw/soc_memory_map.h](sw/soc_memory_map.h) and [doc/interfaces/](doc/interfaces/) for full register definitions across UART, GPIO, Timer, SPI, 7-Segment, and PWM.)*

---

## 4. Verification & Simulation Guide

### 4.1 Toolchain Environment
Ensure Synopsys VCS/Verdi and RISC-V GCC (`riscv64-unknown-elf-gcc`) are available (also configured inside the runner scripts):
```bash
export VCS_HOME=/home/student/snps_tools_target/vcs/U-2023.03
export VERDI_HOME=/home/student/snps_tools_target/verdi/U-2023.03-SP1
export SNPSLMD_LICENSE_FILE=27021@14.139.1.126
export PATH=$VCS_HOME/bin:$VERDI_HOME/bin:$PATH
```

### 4.2 System-Level VCS Verification (Real RISC-V Firmware + Directed Suite)
Builds `sw/firmware.hex` from [sw/firmware.c](sw/firmware.c) & [sw/crt0.S](sw/crt0.S), boots VeeR EL2 from `IMEM` (Phase 1), and runs AXI `S01` directed tests across all 8 slaves (Phase 2):
```bash
./run_vcs_sim.sh +RUN_ALL_TESTS
```

### 4.3 SoC UVM 1.2 Regression (`tb_soc_uvm_top`)
Runs all 11 UVM tests spanning IMEM/DMEM, UART, Timer, GPIO, SPI, 7-Segment Display, PWM, and end-to-end RISC-V firmware VIP checking:
```bash
./run_soc_uvm.sh all
```
Individual UVM tests can be invoked with `./run_soc_uvm.sh <test_name>` (`soc_test`, `imem_dmem_test`, `uart_connectivity_test`, `timer_test`, `gpio_test`, `tc_gpio_04_test`, `gpio_rollnum_poll_test`, `spi_test`, `seven_seg_test`, `pwm_test`, `soc_firmware_test`).

### 4.4 Unified Top UVM Testbench (`tb_top`)
```bash
./run_uvm_tb_top.sh
```

---

## 5. Repository Layout

```
Smart_Motor_Control_SoC/
├── filelist.f                         # Core SoC RTL filelist
├── run_vcs_sim.sh                     # Firmware build + tb_smart_controlsoc_top runner
├── run_soc_uvm.sh                     # UVM 1.2 regression runner (tb_soc_uvm_top)
├── run_uvm_tb_top.sh                  # Unified UVM top runner (tb_top)
├── doc/interfaces/                    # Peripheral & VIP interface CSV specifications
├── rtl/
│   ├── Cores-VeeR-EL2/                # VeeR EL2 RISC-V core + generated snapshot
│   ├── interconnect/                  # axi_64to32_bridge.sv & axi_interconnect_wrap_2x8.v
│   ├── mem_directory/                 # axi_imem.sv & axi_dmem.sv
│   ├── uart_directory/                # AXI4-Lite UART IP
│   ├── gpio_directory/                # AXI4-Lite 32-bit GPIO IP
│   ├── timer_directory/               # AXI4-Lite 64-bit Timer IP
│   ├── spi_directory/                 # AXI4-Lite SPI Master IP
│   ├── seven_seg_directory/           # AXI4-Lite 4-digit 7-Segment Display IP
│   ├── pwm_directory/                 # AXI4-Lite PWM Generator IP
│   └── smart_controlsoc_top.v         # Top-level Smart Motor Control SoC integration
├── sw/                                # Bare-metal RISC-V firmware (crt0.S, link.ld, firmware.c)
└── tb/
    ├── tb_smart_controlsoc_top.sv     # Dual-phase firmware + AXI S01 directed TB
    ├── tb_top.sv / soc_top_pkg.sv     # Unified multi-VIP top UVM TB
    ├── *.vip_uvm_tb/                  # UART, GPIO, SPI, 7-Segment, PWM UVM VIPs
    └── soc_uvm/                       # SoC virtual sequencer, env, and 11 UVM tests
```

---

## 6. Project Report, Testplan & Deliverables

* **Complete Project Report (8 Pages, <= 20-Page Spec Limit):** [Full_Project_Report_Smart_Motor_Control_SoC.pdf](Full_Project_Report_Smart_Motor_Control_SoC.pdf) | [Full_Project_Report_Smart_Motor_Control_SoC.docx](Full_Project_Report_Smart_Motor_Control_SoC.docx) | [Markdown Copy](doc/Full_Project_Report_Smart_Motor_Control_SoC.md)
* **Block Diagrams:** [SoC Hardware Block Diagram](doc/smart_motor_control_soc_block_diagram.png) | [UVM 1.2 Testbench Block Diagram](doc/uvm_testbench_block_diagram.png)
* **Testplan & Interface CSVs:** [doc/Smart_ControlSoC_Testplan.csv](doc/Smart_ControlSoC_Testplan.csv) (`24` testcases with Internal/External column) | [doc/interfaces/](doc/interfaces/)
* **Waveforms & Verdi Launcher:** [view_verdi_soc.sh](view_verdi_soc.sh) ([smart_controlsoc.rc](smart_controlsoc.rc) + [smart_controlsoc.fsdb](smart_controlsoc.fsdb)) | Per-IP PNG captures in [doc/waveforms/](doc/waveforms/)

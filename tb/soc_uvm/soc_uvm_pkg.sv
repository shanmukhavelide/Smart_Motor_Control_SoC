// =============================================================================
// Smart ControlSoC - SoC UVM Verification Package
// Aggregates UART, GPIO, SPI, PWM, and 7-Segment Display VIP packages
// =============================================================================

`ifndef SOC_UVM_PKG_SV
`define SOC_UVM_PKG_SV

`include "uvm_macros.svh"

package soc_uvm_pkg;
    import uvm_pkg::*;

    import uart_vip_pkg::*;
    import gpio_vip_pkg::*;
    import spi_vip_pkg::*;
    import pwm_vip_pkg::*;
    import seven_seg_vip_pkg::*;

    `include "soc_config.sv"
    `include "soc_virtual_sequencer.sv"
    `include "soc_virtual_sequence.sv"
    `include "uart_connectivity_sequence.sv"
    `include "soc_env.sv"
    `include "soc_test.sv"
    `include "uart_connectivity_test.sv"
    `include "gpio_test.sv"
    `include "spi_test.sv"
    `include "pwm_test.sv"
    `include "seven_seg_test.sv"
    `include "timer_test.sv"
    `include "imem_dmem_test.sv"
    `include "tc_gpio_04_test.sv"
    `include "gpio_rollnum_poll_test.sv"
    `include "soc_firmware_test.sv"

endpackage : soc_uvm_pkg

`endif // SOC_UVM_PKG_SV

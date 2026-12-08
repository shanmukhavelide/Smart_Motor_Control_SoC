// =============================================================================
// Smart Motor Control SoC - UVM Verification Filelist (tb_soc_uvm_top)
// =============================================================================

-f filelist.f

// VIP & UVM Include Directories
+incdir+tb/uart.vip_uvm_tb
+incdir+tb/gpio.vip_uvm_tb
+incdir+tb/spi.vip_uvm_tb
+incdir+tb/pwm.vip_uvm_tb
+incdir+tb/seven_seg.vip_uvm_tb
+incdir+tb/soc_uvm
+incdir+tb/soc_uvm/interfaces

// SoC BFM Interface
tb/soc_uvm/interfaces/cpu_bfm_if.sv

// Peripheral VIP Interfaces & Packages
tb/uart.vip_uvm_tb/uart_vip_if.sv
tb/uart.vip_uvm_tb/uart_vip_pkg.sv
tb/gpio.vip_uvm_tb/gpio_vip_if.sv
tb/gpio.vip_uvm_tb/gpio_vip_pkg.sv
tb/spi.vip_uvm_tb/spi_vip_if.sv
tb/spi.vip_uvm_tb/spi_vip_pkg.sv
tb/pwm.vip_uvm_tb/pwm_vip_if.sv
tb/pwm.vip_uvm_tb/pwm_vip_pkg.sv
tb/seven_seg.vip_uvm_tb/seven_seg_vip_if.sv
tb/seven_seg.vip_uvm_tb/seven_seg_vip_pkg.sv

// SoC UVM Package & Top Testbench
tb/soc_uvm/soc_uvm_pkg.sv
tb/soc_uvm/tb_soc_uvm_top.sv

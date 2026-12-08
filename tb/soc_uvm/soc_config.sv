// =============================================================================
// Smart ControlSoC - SoC Configuration Class
// Encapsulates virtual interfaces and active/passive modes for the external
// peripheral VIPs (UART, GPIO, SPI, PWM, 7-Segment Display) and CPU BFM.
// =============================================================================

`ifndef SOC_CONFIG_SV
`define SOC_CONFIG_SV

class soc_config extends uvm_object;
    `uvm_object_utils(soc_config)

    // Virtual Interface Handles for External Peripheral VIPs
    virtual uart_vip_if      uart_vif;
    virtual gpio_vip_if      gpio_vif;
    virtual spi_vip_if       spi_vif;
    virtual pwm_vip_if       pwm_vif;
    virtual seven_seg_vip_if seven_seg_vif;

    // CPU / Host AXI BFM interface handle
    virtual cpu_bfm_if       cpu_vif;

    // Active / Passive configuration modes
    uvm_active_passive_enum uart_is_active      = UVM_ACTIVE;
    uvm_active_passive_enum gpio_is_active      = UVM_ACTIVE;
    uvm_active_passive_enum spi_is_active       = UVM_ACTIVE;
    uvm_active_passive_enum pwm_is_active       = UVM_PASSIVE;
    uvm_active_passive_enum seven_seg_is_active = UVM_PASSIVE;

    function new(string name = "soc_config");
        super.new(name);
    endfunction

    function bit validate();
        bit valid = 1'b1;
        if (uart_vif == null) begin
            `uvm_error("SOC_CFG", "UART external virtual interface (uart_vif) is not configured!")
            valid = 1'b0;
        end
        if (gpio_vif == null) begin
            `uvm_error("SOC_CFG", "GPIO external virtual interface (gpio_vif) is not configured!")
            valid = 1'b0;
        end
        if (spi_vif == null) begin
            `uvm_error("SOC_CFG", "SPI external virtual interface (spi_vif) is not configured!")
            valid = 1'b0;
        end
        if (pwm_vif == null) begin
            `uvm_error("SOC_CFG", "PWM external virtual interface (pwm_vif) is not configured!")
            valid = 1'b0;
        end
        if (seven_seg_vif == null) begin
            `uvm_error("SOC_CFG", "7-Segment virtual interface (seven_seg_vif) is not configured!")
            valid = 1'b0;
        end
        return valid;
    endfunction

    function void print_config();
        `uvm_info("SOC_CFG", "--------------------------------------------------", UVM_LOW)
        `uvm_info("SOC_CFG", "Smart Motor Control SoC External VIP Configuration:", UVM_LOW)
        `uvm_info("SOC_CFG", $sformatf("  UART      VIP Agent Mode : %s", uart_is_active.name()), UVM_LOW)
        `uvm_info("SOC_CFG", $sformatf("  GPIO      VIP Agent Mode : %s", gpio_is_active.name()), UVM_LOW)
        `uvm_info("SOC_CFG", $sformatf("  SPI       VIP Agent Mode : %s", spi_is_active.name()), UVM_LOW)
        `uvm_info("SOC_CFG", $sformatf("  PWM       VIP Agent Mode : %s", pwm_is_active.name()), UVM_LOW)
        `uvm_info("SOC_CFG", $sformatf("  7-Segment VIP Agent Mode : %s", seven_seg_is_active.name()), UVM_LOW)
        `uvm_info("SOC_CFG", $sformatf("  CPU / AXI BFM Bound      : %s", (cpu_vif != null) ? "YES" : "NO"), UVM_LOW)
        `uvm_info("SOC_CFG", "--------------------------------------------------", UVM_LOW)
    endfunction

endclass : soc_config

`endif // SOC_CONFIG_SV

// =============================================================================
// Smart ControlSoC - SoC Verification Environment
// Aggregates UART, GPIO, SPI, PWM, and 7-Segment Display VIP agents/scoreboards
// =============================================================================

`ifndef SOC_ENV_SV
`define SOC_ENV_SV

class soc_env extends uvm_env;
    `uvm_component_utils(soc_env)

    soc_config cfg;

    // External Peripheral VIP Agents
    uart_vip_agent           uart_agent;
    gpio_vip_agent           gpio_agent;
    spi_vip_agent            spi_agent;
    pwm_vip_agent            pwm_agent;
    seven_seg_vip_agent      seven_seg_agent;

    // Scoreboards for end-to-end verification
    uart_vip_scoreboard      uart_sb;
    gpio_vip_scoreboard      gpio_sb;
    spi_vip_scoreboard       spi_sb;
    pwm_vip_scoreboard       pwm_sb;
    seven_seg_vip_scoreboard seven_seg_sb;

    soc_virtual_sequencer    v_sequencer;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info(get_type_name(), "Building SoC verification environment (soc_env)...", UVM_LOW)

        if (!uvm_config_db#(soc_config)::get(this, "", "soc_cfg", cfg)) begin
            `uvm_fatal(get_type_name(), "soc_config object not found in uvm_config_db!")
        end

        if (!cfg.validate()) begin
            `uvm_fatal(get_type_name(), "soc_config validation failed!")
        end

        cfg.print_config();

        // Active / Passive Configuration
        uvm_config_db#(uvm_active_passive_enum)::set(this, "uart_agent",      "is_active", cfg.uart_is_active);
        uvm_config_db#(uvm_active_passive_enum)::set(this, "gpio_agent",      "is_active", cfg.gpio_is_active);
        uvm_config_db#(uvm_active_passive_enum)::set(this, "spi_agent",       "is_active", cfg.spi_is_active);
        uvm_config_db#(uvm_active_passive_enum)::set(this, "pwm_agent",       "is_active", cfg.pwm_is_active);
        uvm_config_db#(uvm_active_passive_enum)::set(this, "seven_seg_agent", "is_active", cfg.seven_seg_is_active);

        // Virtual Interfaces
        uvm_config_db#(virtual uart_vip_if)::set(this,      "uart_agent.*",      "vif", cfg.uart_vif);
        uvm_config_db#(virtual gpio_vip_if)::set(this,      "gpio_agent.*",      "vif", cfg.gpio_vif);
        uvm_config_db#(virtual spi_vip_if)::set(this,       "spi_agent.*",       "vif", cfg.spi_vif);
        uvm_config_db#(virtual pwm_vip_if)::set(this,       "pwm_agent.*",       "vif", cfg.pwm_vif);
        uvm_config_db#(virtual seven_seg_vip_if)::set(this, "seven_seg_agent.*", "vif", cfg.seven_seg_vif);

        // Instantiate VIP Agents
        uart_agent      = uart_vip_agent::type_id::create("uart_agent", this);
        gpio_agent      = gpio_vip_agent::type_id::create("gpio_agent", this);
        spi_agent       = spi_vip_agent::type_id::create("spi_agent", this);
        pwm_agent       = pwm_vip_agent::type_id::create("pwm_agent", this);
        seven_seg_agent = seven_seg_vip_agent::type_id::create("seven_seg_agent", this);

        // Instantiate Scoreboards
        uart_sb      = uart_vip_scoreboard::type_id::create("uart_sb", this);
        gpio_sb      = gpio_vip_scoreboard::type_id::create("gpio_sb", this);
        spi_sb       = spi_vip_scoreboard::type_id::create("spi_sb", this);
        pwm_sb       = pwm_vip_scoreboard::type_id::create("pwm_sb", this);
        seven_seg_sb = seven_seg_vip_scoreboard::type_id::create("seven_seg_sb", this);

        v_sequencer = soc_virtual_sequencer::type_id::create("v_sequencer", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        `uvm_info(get_type_name(), "Connecting external VIP agents and scoreboards...", UVM_LOW)

        if (uart_agent.get_is_active() == UVM_ACTIVE) begin
            v_sequencer.uart_seqr = uart_agent.seqr;
            uart_agent.drv.drv_ap.connect(uart_sb.drv_imp);
        end
        uart_agent.mon.ap.connect(uart_sb.mon_imp);

        if (gpio_agent.get_is_active() == UVM_ACTIVE) begin
            v_sequencer.gpio_seqr = gpio_agent.seqr;
            gpio_agent.drv.drv_ap.connect(gpio_sb.drv_imp);
        end
        gpio_agent.mon.ap.connect(gpio_sb.mon_imp);

        if (spi_agent.get_is_active() == UVM_ACTIVE) begin
            v_sequencer.spi_seqr = spi_agent.seqr;
            spi_agent.drv.drv_ap.connect(spi_sb.drv_imp);
        end
        spi_agent.mon.ap.connect(spi_sb.mon_imp);

        if (pwm_agent.get_is_active() == UVM_ACTIVE) begin
            v_sequencer.pwm_seqr = pwm_agent.seqr;
        end
        pwm_agent.mon.ap.connect(pwm_sb.mon_imp);

        if (seven_seg_agent.get_is_active() == UVM_ACTIVE) begin
            v_sequencer.seven_seg_seqr = seven_seg_agent.seqr;
        end
        seven_seg_agent.mon.ap.connect(seven_seg_sb.mon_imp);
    endfunction

endclass : soc_env

`endif // SOC_ENV_SV

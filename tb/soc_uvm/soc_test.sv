// =============================================================================
// Smart ControlSoC - SoC Base Test (soc_test)
// =============================================================================

`ifndef SOC_TEST_SV
`define SOC_TEST_SV

class soc_test extends uvm_test;
    `uvm_component_utils(soc_test)

    soc_env    env;
    soc_config cfg;

    function new(string name = "soc_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info(get_type_name(), "Executing soc_test::build_phase...", UVM_LOW)

        if (!uvm_config_db#(soc_config)::get(this, "", "soc_cfg", cfg)) begin
            cfg = soc_config::type_id::create("cfg");
            void'(uvm_config_db#(virtual uart_vip_if)::get(this,      "", "uart_vif",      cfg.uart_vif));
            void'(uvm_config_db#(virtual gpio_vip_if)::get(this,      "", "gpio_vif",      cfg.gpio_vif));
            void'(uvm_config_db#(virtual spi_vip_if)::get(this,       "", "spi_vif",       cfg.spi_vif));
            void'(uvm_config_db#(virtual pwm_vip_if)::get(this,       "", "pwm_vif",       cfg.pwm_vif));
            void'(uvm_config_db#(virtual seven_seg_vip_if)::get(this, "", "seven_seg_vif", cfg.seven_seg_vif));
            void'(uvm_config_db#(virtual cpu_bfm_if)::get(this,       "", "cpu_bfm_vif",   cfg.cpu_vif));
        end

        cfg.pwm_is_active       = UVM_PASSIVE;
        cfg.seven_seg_is_active = UVM_PASSIVE;

        uvm_config_db#(soc_config)::set(this, "env", "soc_cfg", cfg);
        env = soc_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);
        soc_virtual_sequence vseq;
        phase.raise_objection(this);

        `uvm_info(get_type_name(), "==================================================", UVM_LOW)
        `uvm_info(get_type_name(), "  Smart Motor Control SoC - UVM Verification      ", UVM_LOW)
        `uvm_info(get_type_name(), "  CPU: VeeR EL2 RV32IMC | IMEM + DMEM | 2x8 AXI   ", UVM_LOW)
        `uvm_info(get_type_name(), "  Mandatory IPs: IMEM, DMEM, AXI, UART, Timer, GPIO", UVM_LOW)
        `uvm_info(get_type_name(), "  Project IPs  : PWM, SPI, 7-Segment Display      ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================", UVM_LOW)

        vseq = soc_virtual_sequence::type_id::create("vseq");
        vseq.start(env.v_sequencer);

        #500ns;
        `uvm_info(get_type_name(), "SoC UVM construction test passed cleanly.", UVM_LOW)
        phase.drop_objection(this);
    endtask

endclass : soc_test

`endif // SOC_TEST_SV

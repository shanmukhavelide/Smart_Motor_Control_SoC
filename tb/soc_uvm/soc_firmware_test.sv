// =============================================================================
// Full SoC Firmware Boot & Multi-IP UVM Test: soc_firmware_test
// Boots the real RISC-V VeeR EL2 core from IMEM (sw/firmware.hex), uses DMEM
// for stack/globals, and verifies UART, Timer, GPIO, SPI, PWM, and 7-Segment
// Display outputs end-to-end via UVM VIP monitors & scoreboards.
// =============================================================================

`ifndef SOC_FIRMWARE_TEST_SV
`define SOC_FIRMWARE_TEST_SV

class fw_spi_slave_seq extends uvm_sequence #(spi_vip_item);
    `uvm_object_utils(fw_spi_slave_seq)
    bit [7:0] miso_val = 8'h5A;
    function new(string name = "fw_spi_slave_seq");
        super.new(name);
    endfunction
    task body();
        req = spi_vip_item::type_id::create("req");
        start_item(req);
        req.miso_data = miso_val;
        finish_item(req);
    endtask
endclass

class soc_firmware_test extends soc_test;
    `uvm_component_utils(soc_firmware_test)

    function new(string name = "soc_firmware_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        fw_spi_slave_seq spi_seq;
        bit done_seen = 1'b0;
        int insn_commits = 0;

        phase.raise_objection(this);

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   FULL SOC RISC-V FIRMWARE BOOT & MULTI-VIP UVM VERIFICATION     ", UVM_LOW)
        `uvm_info(get_type_name(), "   CPU: VeeR EL2 | IMEM: 0x0000_0000 | DMEM: 0x1000_0000          ", UVM_LOW)
        `uvm_info(get_type_name(), "   Peripherals: UART, GPIO, Timer, SPI, 7-Segment Display, PWM    ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        // Enable real VeeR EL2 CPU boot BEFORE reset deassertion!
        cfg.cpu_vif.cpu_boot_en = 1'b1;

        wait (cfg.cpu_vif.rst_n === 1'b1);
        `uvm_info(get_type_name(), "System reset deasserted; VeeR EL2 booting from IMEM...", UVM_LOW)

        // Queue SPI slave responder byte 0x5A for firmware's SPI transaction
        spi_seq = fw_spi_slave_seq::type_id::create("spi_seq");
        spi_seq.miso_val = 8'h5A;
        fork
            spi_seq.start(env.spi_agent.seqr);
        join_none

        // Monitor CPU instruction commits and wait for firmware pass signature (0x0000_900D on GPIO)
        fork
            begin
                forever begin
                    @(posedge cfg.cpu_vif.clk);
                    if (cfg.cpu_vif.cpu_trace_valid_o) begin
                        insn_commits++;
                    end
                end
            end
            begin
                wait ((cfg.gpio_vif.gpio_io[15:0] === 16'h900D) ||
                      (cfg.gpio_vif.gpio_io[15:0] === 16'hDEAD));
                done_seen = 1'b1;
            end
            begin
                #200us;
            end
        join_any
        disable fork;

        `uvm_info(get_type_name(), $sformatf("VeeR EL2 committed %0d instructions; GPIO[15:0] = 0x%04h",
            insn_commits, cfg.gpio_vif.gpio_io[15:0]), UVM_LOW)

        if (!done_seen) begin
            `uvm_error(get_type_name(), "TIMEOUT waiting for RISC-V firmware completion signature on GPIO!")
        end else if (cfg.gpio_vif.gpio_io[15:0] === 16'hDEAD) begin
            `uvm_error(get_type_name(), "RISC-V firmware reported self-test FAILURE (0xDEAD on GPIO)!")
        end else begin
            `uvm_info(get_type_name(), "PASS: RISC-V firmware reported PASS signature (0x900D) on GPIO!", UVM_LOW)
        end

        // Allow PWM & 7-Segment monitors to capture steady-state cycles
        #15us;

        // Verify PWM waveform (firmware programs 50% duty = 128/256)
        env.pwm_sb.check_pwm_waveform(128, 256);

        // Verify 7-Segment Display (firmware writes 0x1234 with DP=4'b0010)
        env.seven_seg_sb.check_display_hex(16'h1234, 4'b0010);

        // Verify SPI full-duplex MOSI (firmware sends 0xA5, slave returns 0x5A)
        env.spi_sb.check_spi_transfer(8'hA5, 8'h5A, 8'h5A);

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   FULL SOC FIRMWARE UVM VERIFICATION COMPLETED                   ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        phase.drop_objection(this);
    endtask

endclass : soc_firmware_test

`endif // SOC_FIRMWARE_TEST_SV

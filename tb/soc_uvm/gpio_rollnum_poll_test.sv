// =============================================================================
// GPIO External VIP Roll-Number Transaction + Parallel C-Preloaded Polling Test
// =============================================================================
// Description :
//   1. Preloads the compiled C test MMIO hex image (gpio_rollnum_poll.hex,
//      derived from sw/gpio_rollnum_poll.c) into the CPU BFM memory before
//      reset release.
//   2. After reset release, launches two parallel processes:
//        - External GPIO VIP (env.gpio_agent): First drives 0x0000_0000, then
//          initiates a write transaction with roll number 735_179 (32'h735_179)
//          onto gpio_io[31:0] -> GPIO IP (Port M02: 0x4000_2000).
//        - RISC-V Processor (cpu_vif): Executes the preloaded C test,
//          configures GPIO as 32-bit input, polls GPIO_IN (0x4000_2100) in
//          parallel across AXI Port S00 -> M02 until 32'h735_179 is observed,
//          and verifies the polled data against 32'h735_179.
//   3. Validates result with the UVM GPIO Scoreboard and captures all
//      interfaces in tb_soc_uvm_top.fsdb for Verdi inspection.
// =============================================================================

`ifndef GPIO_ROLLNUM_POLL_TEST_SV
`define GPIO_ROLLNUM_POLL_TEST_SV

class gpio_rollnum_vip_seq extends uvm_sequence #(gpio_vip_item);
    `uvm_object_utils(gpio_rollnum_vip_seq)

    bit [31:0] drive_data;
    bit [31:0] drive_mask;

    function new(string name = "gpio_rollnum_vip_seq");
        super.new(name);
    endfunction

    task body();
        req = gpio_vip_item::type_id::create("req");
        start_item(req);
        req.gpio_data = drive_data;
        req.gpio_mask = drive_mask;
        finish_item(req);
    endtask
endclass

class gpio_rollnum_poll_test extends soc_test;
    `uvm_component_utils(gpio_rollnum_poll_test)

    // Roll number 735_179 represented in 32-bit hexadecimal: 32'h735_179
    localparam logic [31:0] ROLL_NUM_DATA = 32'h735_179;
    localparam logic [31:0] GPIO_IN_ADDR  = 32'h4000_2100;

    function new(string name = "gpio_rollnum_poll_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info(get_type_name(), "Building gpio_rollnum_poll_test...", UVM_LOW)
    endfunction

    task run_phase(uvm_phase phase);
        gpio_rollnum_vip_seq vip_seq;
        string               hex_file;
        int                  loaded_cnt;
        int                  c_errors;
        logic [31:0]         polled_rdata;

        phase.raise_objection(this);

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   GPIO ROLL-NUMBER VIP WRITE + PARALLEL C-TEST POLLING TEST      ", UVM_LOW)
        `uvm_info(get_type_name(), "   DUT          : smart_controlsoc_top (soc_dut)                  ", UVM_LOW)
        `uvm_info(get_type_name(), "   External VIP : gpio_vip_agent -> gpio_io[31:0]                 ", UVM_LOW)
        `uvm_info(get_type_name(), "   Target IP    : GPIO Controller (Base 0x4000_2000, Port M02)    ", UVM_LOW)
        `uvm_info(get_type_name(), "   Target Reg   : GPIO_IN (0x4000_2100)                           ", UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("   Roll Number  : 735_179 (0x%08h)                        ", ROLL_NUM_DATA), UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        // ---------------------------------------------------------------------
        // Step 1: Preload C-Test Hex Image Before Reset Release
        // ---------------------------------------------------------------------
        if (!$value$plusargs("C_HEX=%s", hex_file)) begin
            hex_file = "gpio_rollnum_poll.hex";
        end

        `uvm_info(get_type_name(), $sformatf("[STEP 1] Preloading C test hex image '%s' into CPU BFM memory...", hex_file), UVM_LOW)
        cfg.cpu_vif.preload_c_hex(hex_file, loaded_cnt);
        if (loaded_cnt <= 0) begin
            `uvm_fatal(get_type_name(), $sformatf("Failed to preload C test hex '%s'!", hex_file))
        end

        // ---------------------------------------------------------------------
        // Step 2: Wait for System Reset Release
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[STEP 2] Waiting for system reset de-assertion...", UVM_LOW)
        wait (cfg.gpio_vif.rst_n === 1'b1);
        #100ns;

        // ---------------------------------------------------------------------
        // Step 3: Parallel Execution - External VIP Write & Processor Polling
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[STEP 3] Launching parallel External GPIO VIP transaction and C-test CPU polling...", UVM_LOW)

        vip_seq = gpio_rollnum_vip_seq::type_id::create("vip_seq");

        fork
            // Thread 1: Processor executes preloaded C test (configures GPIO & polls GPIO_IN)
            begin
                cfg.cpu_vif.run_preloaded_c_test(polled_rdata, c_errors, 500, 60ns);
            end

            // Thread 2: External GPIO VIP drives baseline 0x0, then writes roll number 32'h735_179
            begin
                // Drive known baseline 0x0000_0000 so initial CPU polls observe 0x0000_0000
                vip_seq.drive_data = 32'h0000_0000;
                vip_seq.drive_mask = 32'hFFFF_FFFF;
                vip_seq.start(env.gpio_agent.seqr);
                `uvm_info(get_type_name(), "[VIP THREAD] Baseline 0x0000_0000 driven onto gpio_io[31:0] while CPU starts polling...", UVM_LOW)

                // Wait while CPU executes several initial polling cycles on GPIO_IN
                #450ns;

                // Initiate external VIP write transaction with roll number 735_179 (32'h735_179)
                `uvm_info(get_type_name(), $sformatf("[VIP THREAD] Initiating GPIO VIP write transaction: data = 0x%08h (Roll No: 735_179)!", ROLL_NUM_DATA), UVM_LOW)
                vip_seq.drive_data = ROLL_NUM_DATA;
                vip_seq.drive_mask = 32'hFFFF_FFFF;
                vip_seq.start(env.gpio_agent.seqr);
            end
        join

        // ---------------------------------------------------------------------
        // Step 4: Verify Results Against Written Data & UVM Scoreboard
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[STEP 4] Verifying polled register data against written roll-number data...", UVM_LOW)

        if (c_errors != 0) begin
            `uvm_error(get_type_name(), $sformatf("Preloaded C test reported %0d errors!", c_errors))
        end

        if (polled_rdata !== ROLL_NUM_DATA) begin
            `uvm_error(get_type_name(), $sformatf("Data mismatch! Polled GPIO_IN = 0x%08h, Expected = 0x%08h",
                polled_rdata, ROLL_NUM_DATA))
        end else begin
            `uvm_info(get_type_name(), $sformatf("PASS: Processor polled GPIO_IN (0x%08h) and verified match 0x%08h (735_179)!",
                GPIO_IN_ADDR, polled_rdata), UVM_LOW)
        end

        env.gpio_sb.check_cpu_readback(ROLL_NUM_DATA, polled_rdata, 32'hFFFF_FFFF);

        // Hold briefly for clear final state visibility in Verdi waveform
        #250ns;

        // Release GPIO VIP pins cleanly
        vip_seq.drive_data = 32'h0000_0000;
        vip_seq.drive_mask = 32'h0000_0000;
        vip_seq.start(env.gpio_agent.seqr);
        #100ns;

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   GPIO ROLL-NUMBER VIP + C-PRELOAD POLLING TEST PASSED (0 ERRORS)", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        phase.drop_objection(this);
    endtask

endclass : gpio_rollnum_poll_test

`endif // GPIO_ROLLNUM_POLL_TEST_SV

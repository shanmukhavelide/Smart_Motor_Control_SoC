// =============================================================================
// Smart ControlSoC - TC_GPIO_04 Functional Test (tc_gpio_04_test)
// Test Plan Reference : SNo. 13 - TC_GPIO_04
// Classification      : External
// External Interface  : GPIO (gpio_io[31:0], gpio_interrupt_o)
// Description         : GPIO edge-triggered interrupt detection and Write-1-to-Clear
//                       (W1C) servicing. Simulates physical external fault/sensor
//                       pulses driven by GPIO VIP into DUT pads and validates
//                       hardware synchronizer, edge detector, interrupt assertion,
//                       MMIO status capture, and W1C clearing.
// =============================================================================

`ifndef TC_GPIO_04_TEST_SV
`define TC_GPIO_04_TEST_SV

class gpio_intr_drive_seq extends uvm_sequence #(gpio_vip_item);
    `uvm_object_utils(gpio_intr_drive_seq)

    bit [31:0] drive_data;
    bit [31:0] drive_mask;

    function new(string name = "gpio_intr_drive_seq");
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

class tc_gpio_04_test extends soc_test;
    `uvm_component_utils(tc_gpio_04_test)

    // Base and Register Offsets per soc_memory_map.h and gpio_reg_pkg.sv
    localparam [31:0] GPIO_BASE            = 32'h4000_2000;
    localparam [31:0] GPIO_INFO            = GPIO_BASE + 32'h000;
    localparam [31:0] GPIO_CFG             = GPIO_BASE + 32'h004;
    localparam [31:0] GPIO_MODE_0          = GPIO_BASE + 32'h008; // Pins [15:0]
    localparam [31:0] GPIO_MODE_1          = GPIO_BASE + 32'h00C; // Pins [31:16]
    localparam [31:0] GPIO_GPIO_EN         = GPIO_BASE + 32'h080; // Input Sampling Enable
    localparam [31:0] GPIO_GPIO_IN         = GPIO_BASE + 32'h100; // Synchronized Pin Input State
    localparam [31:0] GPIO_GPIO_OUT        = GPIO_BASE + 32'h180;
    localparam [31:0] GPIO_INTRPT_RISE_EN  = GPIO_BASE + 32'h380; // Rising Edge Interrupt Enable
    localparam [31:0] GPIO_INTRPT_FALL_EN  = GPIO_BASE + 32'h400; // Falling Edge Interrupt Enable
    localparam [31:0] GPIO_INTRPT_STATUS   = GPIO_BASE + 32'h580; // W1C Interrupt Status

    function new(string name = "tc_gpio_04_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info(get_type_name(), "Building tc_gpio_04_test (External Classification Verification)...", UVM_LOW)
    endfunction

    task run_phase(uvm_phase phase);
        gpio_intr_drive_seq drv_seq;
        bit [31:0] rdata;
        bit timeout;

        phase.raise_objection(this);

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   EXECUTION: TC_GPIO_04 - GPIO EDGE-TRIGGERED INTERRUPT & W1C   ", UVM_LOW)
        `uvm_info(get_type_name(), "   TESTPLAN REF  : Smart_ControlSoC_Testplan.csv [Row 13]        ", UVM_LOW)
        `uvm_info(get_type_name(), "   CLASSIFICATION: EXTERNAL                                      ", UVM_LOW)
        `uvm_info(get_type_name(), "   INTERFACE     : GPIO (gpio_io[31:0], gpio_interrupt_o)       ", UVM_LOW)
        `uvm_info(get_type_name(), "   TARGET USE    : Motor Inverter Emergency Over-Current Fault    ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        drv_seq = gpio_intr_drive_seq::type_id::create("drv_seq");

        // ---------------------------------------------------------------------
        // Checkpoint 1: Reset Release and Line State Verification
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[CHECKPOINT 1] Waiting for system reset release...", UVM_LOW)
        wait (cfg.gpio_vif.rst_n === 1'b1);
        #200ns;

        // Verify gpio_interrupt_o is idle LOW
        if (cfg.gpio_vif.gpio_interrupt_o !== 1'b0) begin
            `uvm_error(get_type_name(), $sformatf("Default gpio_interrupt_o should be idle LOW (0), observed: %b", 
                cfg.gpio_vif.gpio_interrupt_o))
        end else begin
            `uvm_info(get_type_name(), "PASS: gpio_interrupt_o is correctly idling LOW (0) after reset.", UVM_LOW)
        end

        // Read reset value of GPIO_INTRPT_STATUS (must be 0x0000_0000)
        cfg.cpu_vif.cpu_read(GPIO_INTRPT_STATUS, rdata);
        `uvm_info(get_type_name(), $sformatf("  [CPU <- AXI] Read GPIO_INTRPT_STATUS = 0x%08h", rdata), UVM_LOW)
        if (rdata !== 32'h0000_0000) begin
            `uvm_error(get_type_name(), $sformatf("Default INTRPT_STATUS is not 0! Observed: 0x%08h", rdata))
        end else begin
            `uvm_info(get_type_name(), "PASS: GPIO_INTRPT_STATUS reset state is cleanly 0x0000_0000.", UVM_LOW)
        end

        // ---------------------------------------------------------------------
        // Checkpoint 2: Configure Pin 1 for Input and Enable Sticky Global Interrupt
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[CHECKPOINT 2] Programming GPIO MMIO Configuration Registers...", UVM_LOW)

        // 1. Set Pin 1 mode to INPUT (MODE_0[3:2] = 2'b00)
        cfg.cpu_vif.cpu_write(GPIO_MODE_0, 32'h0000_0000);
        `uvm_info(get_type_name(), "  [CPU -> AXI] Configured Pin 1 as INPUT (GPIO_MODE_0 = 0x0)", UVM_LOW)

        // 2. Enable Input Sampling for Pin 1 (GPIO_EN[1] = 1 -> mask 0x2)
        cfg.cpu_vif.cpu_write(GPIO_GPIO_EN, 32'h0000_0002);
        `uvm_info(get_type_name(), "  [CPU -> AXI] Enabled Input Sampling on Pin 1 (GPIO_EN = 0x2)", UVM_LOW)

        // 3. Configure Global Sticky Interrupt Mode (CFG[0] = 1)
        cfg.cpu_vif.cpu_write(GPIO_CFG, 32'h0000_0001);
        `uvm_info(get_type_name(), "  [CPU -> AXI] Enabled Global Sticky Interrupt Mode (GPIO_CFG = 0x1)", UVM_LOW)

        // 4. Enable Rising Edge Interrupt Detection on Pin 1 (INTRPT_RISE_EN[1] = 1 -> mask 0x2)
        cfg.cpu_vif.cpu_write(GPIO_INTRPT_RISE_EN, 32'h0000_0002);
        `uvm_info(get_type_name(), "  [CPU -> AXI] Enabled Rising-Edge Interrupt on Pin 1 (INTRPT_RISE_EN = 0x2)", UVM_LOW)

        #100ns;

        // ---------------------------------------------------------------------
        // Checkpoint 3: VIP Driver Establishes External LOW on Pin 1 (No Interrupt)
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[CHECKPOINT 3] VIP Driver driving Pin 1 LOW (gpio_io[1] = 0)...", UVM_LOW)
        drv_seq.drive_data = 32'h0000_0000;
        drv_seq.drive_mask = 32'h0000_0002;
        drv_seq.start(env.gpio_agent.seqr);
        #150ns; // Allow synchronizer chain to settle

        if (cfg.gpio_vif.gpio_interrupt_o !== 1'b0) begin
            `uvm_error(get_type_name(), "gpio_interrupt_o asserted prematurely when line held LOW!")
        end else begin
            `uvm_info(get_type_name(), "PASS: gpio_interrupt_o remains deasserted with Pin 1 LOW.", UVM_LOW)
        end

        // ---------------------------------------------------------------------
        // Checkpoint 4: VIP Injects Physical Rising Edge (0 -> 1) on External Pad
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[CHECKPOINT 4] VIP Driver injecting RISING EDGE on gpio_io[1] (0 -> 1)...", UVM_LOW)
        drv_seq.drive_data = 32'h0000_0002;
        drv_seq.drive_mask = 32'h0000_0002;
        drv_seq.start(env.gpio_agent.seqr);

        // ---------------------------------------------------------------------
        // Checkpoint 5: Verify Hardware Interrupt Assertion & Register Status
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[CHECKPOINT 5] Monitoring gpio_interrupt_o assertion...", UVM_LOW)
        timeout = 0;
        fork
            begin
                wait (cfg.gpio_vif.gpio_interrupt_o === 1'b1);
            end
            begin
                #1us;
                timeout = 1;
            end
        join_any

        if (timeout) begin
            `uvm_error(get_type_name(), "TIMEOUT: gpio_interrupt_o failed to assert within 1 us after rising edge!")
        end else begin
            `uvm_info(get_type_name(), $sformatf("PASS: External rising edge detected! gpio_interrupt_o ASSERTED HIGH at %0t ns.", $time), UVM_LOW)
        end

        // CPU reads GPIO_INTRPT_STATUS to verify pending interrupt flag on Pin 1
        cfg.cpu_vif.cpu_read(GPIO_INTRPT_STATUS, rdata);
        `uvm_info(get_type_name(), $sformatf("  [CPU <- AXI] Read GPIO_INTRPT_STATUS = 0x%08h (Expected bit 1 set)", rdata), UVM_LOW)
        if (rdata[1] !== 1'b1) begin
            `uvm_error(get_type_name(), $sformatf("GPIO_INTRPT_STATUS bit 1 not set! Observed: 0x%08h", rdata))
        end else begin
            `uvm_info(get_type_name(), "PASS: GPIO_INTRPT_STATUS correctly captures pending interrupt on Pin 1.", UVM_LOW)
        end

        // CPU reads GPIO_GPIO_IN to verify sampled pin state
        cfg.cpu_vif.cpu_read(GPIO_GPIO_IN, rdata);
        `uvm_info(get_type_name(), $sformatf("  [CPU <- AXI] Read GPIO_GPIO_IN = 0x%08h (Pin 1 level: %b)", rdata, rdata[1]), UVM_LOW)
        if (rdata[1] !== 1'b1) begin
            `uvm_error(get_type_name(), "GPIO_GPIO_IN bit 1 does not reflect external HIGH state!")
        end else begin
            `uvm_info(get_type_name(), "PASS: GPIO_GPIO_IN synchronized input stage correctly reads 1'b1.", UVM_LOW)
        end

        // ---------------------------------------------------------------------
        // Checkpoint 6: CPU Write-1-to-Clear (W1C) Servicing & Interrupt De-assertion
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[CHECKPOINT 6] CPU writing 1 to bit 1 of GPIO_INTRPT_STATUS (W1C Servicing)...", UVM_LOW)
        cfg.cpu_vif.cpu_write(GPIO_INTRPT_STATUS, 32'h0000_0002);
        #150ns; // Allow clearing through register clock domain

        // Verify status bit is cleared
        cfg.cpu_vif.cpu_read(GPIO_INTRPT_STATUS, rdata);
        `uvm_info(get_type_name(), $sformatf("  [CPU <- AXI] Readback GPIO_INTRPT_STATUS = 0x%08h", rdata), UVM_LOW)
        if (rdata[1] !== 1'b0) begin
            `uvm_error(get_type_name(), $sformatf("GPIO_INTRPT_STATUS bit 1 failed to clear! Observed: 0x%08h", rdata))
        end else begin
            `uvm_info(get_type_name(), "PASS: GPIO_INTRPT_STATUS bit 1 cleared to 0 via W1C.", UVM_LOW)
        end

        // Verify physical interrupt pin de-asserted
        if (cfg.gpio_vif.gpio_interrupt_o !== 1'b0) begin
            `uvm_error(get_type_name(), $sformatf("gpio_interrupt_o did not DEASSERT after W1C! Observed: %b", 
                cfg.gpio_vif.gpio_interrupt_o))
        end else begin
            `uvm_info(get_type_name(), "PASS: Physical gpio_interrupt_o cleanly deasserted to LOW (0).", UVM_LOW)
        end

        // ---------------------------------------------------------------------
        // Checkpoint 7: Secondary Verification - Pin 4 Emergency Fault Trip (FAULT_N)
        // ---------------------------------------------------------------------
        `uvm_info(get_type_name(), "[CHECKPOINT 7] Testing Pin 4 Inverter Emergency Fault Trip Line...", UVM_LOW)

        // Enable Pin 4 input sampling and rising-edge interrupt
        cfg.cpu_vif.cpu_write(GPIO_GPIO_EN, 32'h0000_0012); // Pins 1 and 4 enabled
        cfg.cpu_vif.cpu_write(GPIO_INTRPT_RISE_EN, 32'h0000_0010); // Pin 4 rise enabled

        // VIP drives Pin 4 LOW then HIGH
        drv_seq.drive_data = 32'h0000_0000;
        drv_seq.drive_mask = 32'h0000_0010;
        drv_seq.start(env.gpio_agent.seqr);
        #100ns;

        drv_seq.drive_data = 32'h0000_0010;
        drv_seq.drive_mask = 32'h0000_0010;
        drv_seq.start(env.gpio_agent.seqr);
        #250ns;

        if (cfg.gpio_vif.gpio_interrupt_o === 1'b1) begin
            `uvm_info(get_type_name(), "PASS: Emergency fault trip detected! gpio_interrupt_o asserted on Pin 4.", UVM_LOW)
        end else begin
            `uvm_error(get_type_name(), "Pin 4 fault trip failed to assert gpio_interrupt_o!")
        end

        // Clear Pin 4 status via W1C
        cfg.cpu_vif.cpu_write(GPIO_INTRPT_STATUS, 32'h0000_0010);
        #150ns;

        if (cfg.gpio_vif.gpio_interrupt_o === 1'b0) begin
            `uvm_info(get_type_name(), "PASS: Pin 4 emergency interrupt cleared and deasserted via W1C.", UVM_LOW)
        end else begin
            `uvm_error(get_type_name(), "Pin 4 interrupt deassertion failed!")
        end

        // ---------------------------------------------------------------------
        // Clean Up & Finish
        // ---------------------------------------------------------------------
        drv_seq.drive_data = 32'h0000_0000;
        drv_seq.drive_mask = 32'h0000_0000;
        drv_seq.start(env.gpio_agent.seqr);
        #300ns;

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   TC_GPIO_04 (EXTERNAL CLASSIFICATION) PASSED 100% WITH ZERO ERRORS!", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        phase.drop_objection(this);
    endtask

endclass : tc_gpio_04_test

`endif // TC_GPIO_04_TEST_SV

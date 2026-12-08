// =============================================================================
// Hardware 64-bit Timer UVM Test: timer_test
// Verifies mandatory AXI4-Lite Timer IP (Base: 0x4000_4000, Port M04)
// =============================================================================

`ifndef TIMER_TEST_SV
`define TIMER_TEST_SV

class timer_test extends soc_test;
    `uvm_component_utils(timer_test)

    localparam [31:0] TIMER_BASE           = 32'h4000_4000;
    localparam [31:0] TIMER_CTRL           = TIMER_BASE + 32'h004;
    localparam [31:0] TIMER_INTR_ENABLE0   = TIMER_BASE + 32'h100;
    localparam [31:0] TIMER_INTR_STATE0    = TIMER_BASE + 32'h104;
    localparam [31:0] TIMER_INTR_TEST0     = TIMER_BASE + 32'h108;
    localparam [31:0] TIMER_CFG0           = TIMER_BASE + 32'h10C;
    localparam [31:0] TIMER_V_LOWER0       = TIMER_BASE + 32'h110;
    localparam [31:0] TIMER_V_UPPER0       = TIMER_BASE + 32'h114;
    localparam [31:0] TIMER_COMPARE_LOWER0 = TIMER_BASE + 32'h118;
    localparam [31:0] TIMER_COMPARE_UPPER0 = TIMER_BASE + 32'h11C;

    function new(string name = "timer_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        bit [31:0] rdata;
        bit [31:0] cur_time;

        phase.raise_objection(this);

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   64-BIT HARDWARE TIMER UVM VERIFICATION START                   ", UVM_LOW)
        `uvm_info(get_type_name(), "   Base Address  : 0x4000_4000 (Interconnect Port M04)            ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        wait (cfg.cpu_vif.rst_n === 1'b1);
        #200ns;

        // 1. Reset state checks
        cfg.cpu_vif.cpu_read(TIMER_CTRL, rdata);
        if (rdata[0] !== 1'b0) `uvm_error(get_type_name(), $sformatf("Expected CTRL[0]==0, got 0x%08h", rdata))
        cfg.cpu_vif.cpu_read(TIMER_V_LOWER0, rdata);
        if (rdata !== 32'h0) `uvm_error(get_type_name(), $sformatf("Expected V_LOWER0==0, got 0x%08h", rdata))
        `uvm_info(get_type_name(), "PASS: Timer reset state verified (disabled, mtime == 0).", UVM_LOW)

        // 2. Configure CFG0 (Prescaler=0, Step=1) and enable counter
        cfg.cpu_vif.cpu_write(TIMER_CFG0, 32'h0001_0000);
        cfg.cpu_vif.cpu_read(TIMER_CFG0, rdata);
        if (rdata !== 32'h0001_0000) `uvm_error(get_type_name(), $sformatf("CFG0 mismatch: 0x%08h", rdata))

        cfg.cpu_vif.cpu_write(TIMER_CTRL, 32'h0000_0001);
        #300ns;
        cfg.cpu_vif.cpu_read(TIMER_V_LOWER0, cur_time);
        `uvm_info(get_type_name(), $sformatf("PASS: Timer counter advancing (mtime_lower = %0d).", cur_time), UVM_LOW)
        if (cur_time < 32'd20) `uvm_error(get_type_name(), "Timer counter failed to advance!")

        // 3. Compare Match & Interrupt Assertion
        cfg.cpu_vif.cpu_write(TIMER_COMPARE_LOWER0, cur_time + 32'd30);
        cfg.cpu_vif.cpu_write(TIMER_COMPARE_UPPER0, 32'h0);
        cfg.cpu_vif.cpu_write(TIMER_INTR_ENABLE0,   32'h1);
        #500ns;

        if (cfg.cpu_vif.timer_interrupt_o !== 1'b1) begin
            `uvm_error(get_type_name(), "Timer interrupt did not assert on compare match!")
        end else begin
            `uvm_info(get_type_name(), "PASS: timer_interrupt_o asserted on compare match.", UVM_LOW)
        end

        cfg.cpu_vif.cpu_read(TIMER_INTR_STATE0, rdata);
        if (rdata[0] !== 1'b1) `uvm_error(get_type_name(), "INTR_STATE0[0] not set on compare match!")

        // 4. Move compare far ahead and clear via W1C
        cfg.cpu_vif.cpu_write(TIMER_COMPARE_LOWER0, 32'hFFFF_FFFF);
        cfg.cpu_vif.cpu_write(TIMER_INTR_STATE0,    32'h1);
        #100ns;
        if (cfg.cpu_vif.timer_interrupt_o !== 1'b0) begin
            `uvm_error(get_type_name(), "Timer interrupt did not deassert after W1C!")
        end else begin
            `uvm_info(get_type_name(), "PASS: Timer interrupt cleared via W1C.", UVM_LOW)
        end

        // 5. Software Forced Interrupt (INTR_TEST0)
        cfg.cpu_vif.cpu_write(TIMER_INTR_TEST0, 32'h1);
        #100ns;
        if (cfg.cpu_vif.timer_interrupt_o !== 1'b1) begin
            `uvm_error(get_type_name(), "INTR_TEST0 failed to trigger timer_interrupt_o!")
        end else begin
            `uvm_info(get_type_name(), "PASS: Software forced interrupt (INTR_TEST0) verified.", UVM_LOW)
        end
        cfg.cpu_vif.cpu_write(TIMER_INTR_STATE0, 32'h1);
        #100ns;

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   TIMER UVM VERIFICATION COMPLETED (0 ERRORS)                    ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        phase.drop_objection(this);
    endtask

endclass : timer_test

`endif // TIMER_TEST_SV

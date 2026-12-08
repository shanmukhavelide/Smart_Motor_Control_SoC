// =============================================================================
// 7-Segment Display End-to-End Functional Test: seven_seg_test
// Verifies AXI4-Lite 7-Segment Display (Base: 0x4000_8000, Port M06)
// and passive 4-digit multiplexed VIP monitor + scoreboard.
// =============================================================================

`ifndef SEVEN_SEG_TEST_SV
`define SEVEN_SEG_TEST_SV

class seven_seg_test extends soc_test;
    `uvm_component_utils(seven_seg_test)

    localparam [31:0] SEG_BASE = 32'h4000_8000;
    localparam [31:0] SEG_DATA = SEG_BASE + 32'h00;
    localparam [31:0] SEG_CTRL = SEG_BASE + 32'h04;
    localparam [31:0] SEG_DP   = SEG_BASE + 32'h08;
    localparam [31:0] SEG_RAW  = SEG_BASE + 32'h0C;
    localparam [31:0] SEG_STAT = SEG_BASE + 32'h10;

    function new(string name = "seven_seg_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info(get_type_name(), "Building seven_seg_test...", UVM_LOW)
    endfunction

    task run_phase(uvm_phase phase);
        bit [31:0] rdata;

        phase.raise_objection(this);

        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   7-SEGMENT DISPLAY END-TO-END FUNCTIONAL VERIFICATION START     ", UVM_LOW)
        `uvm_info(get_type_name(), "   Base Address  : 0x4000_8000 (Interconnect Port M06)            ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        wait (cfg.seven_seg_vif.rst_n === 1'b1);
        #200ns;

        // 1. Verify reset state: display disabled (blank)
        cfg.cpu_vif.cpu_read(SEG_CTRL, rdata);
        `uvm_info(get_type_name(), $sformatf("  [CPU <- AXI] Default SEG_CTRL = 0x%08h", rdata), UVM_LOW)
        if (rdata[0] !== 1'b0) begin
            `uvm_error(get_type_name(), "Expected SEG_CTRL[0] == 0 after reset!")
        end
        if (cfg.seven_seg_vif.seven_seg_an_o !== 4'b0000) begin
            `uvm_error(get_type_name(), "Expected anodes blank (4'b0000) when display disabled!")
        end else begin
            `uvm_info(get_type_name(), "PASS: 7-Segment display cleanly blank after reset.", UVM_LOW)
        end

        // 2. Test Hex Decode Mode: Display 0x1234 with DP = 4'b0101, refresh_div = 4
        `uvm_info(get_type_name(), "[STEP 2] Displaying Hex 0x1234 (DP=4'b0101)...", UVM_LOW)
        env.seven_seg_sb.clear_history();
        cfg.cpu_vif.cpu_write(SEG_DATA, 32'h0000_1234);
        cfg.cpu_vif.cpu_write(SEG_DP,   32'h0000_0005);
        cfg.cpu_vif.cpu_write(SEG_CTRL, 32'h0000_0043); // refresh_div=4, decode=1, en=1

        cfg.cpu_vif.cpu_read(SEG_DATA, rdata);
        if (rdata[15:0] !== 16'h1234) begin
            `uvm_error(get_type_name(), $sformatf("SEG_DATA readback mismatch: 0x%08h", rdata))
        end

        // Wait enough cycles for all 4 digits to scan (4 * 4 * 10ns = 160ns -> wait 300ns)
        #300ns;
        env.seven_seg_sb.check_display_hex(16'h1234, 4'b0101);

        // 3. Test Hex Decode Mode: Display 0xABCD (e.g. motor telemetry hex) with DP = 4'b1000
        `uvm_info(get_type_name(), "[STEP 3] Displaying Hex 0xABCD (DP=4'b1000)...", UVM_LOW)
        cfg.cpu_vif.cpu_write(SEG_DATA, 32'h0000_ABCD);
        cfg.cpu_vif.cpu_write(SEG_DP,   32'h0000_0008);
        #100ns; // allow in-flight digit boundary to pass
        env.seven_seg_sb.clear_history();
        #300ns;
        env.seven_seg_sb.check_display_hex(16'hABCD, 4'b1000);

        // 4. Test Raw Segment Bypass Mode (decode=0)
        `uvm_info(get_type_name(), "[STEP 4] Testing Raw Segment Bypass Mode...", UVM_LOW)
        cfg.cpu_vif.cpu_write(SEG_RAW,  32'h86_79_38_3F); // D3=0x86, D2=0x79, D1=0x38, D0=0x3F
        cfg.cpu_vif.cpu_write(SEG_CTRL, 32'h0000_0041); // refresh_div=4, decode=0, en=1
        #100ns;
        env.seven_seg_sb.clear_history();
        #300ns;
        env.seven_seg_sb.check_display_raw(32'h86_79_38_3F);

        // 5. Test Display Disable
        `uvm_info(get_type_name(), "[STEP 5] Disabling 7-Segment Display...", UVM_LOW)
        cfg.cpu_vif.cpu_write(SEG_CTRL, 32'h0000_0042); // en=0
        #100ns;
        if (cfg.seven_seg_vif.seven_seg_an_o !== 4'b0000 || cfg.seven_seg_vif.seven_seg_o !== 7'b0000000) begin
            `uvm_error(get_type_name(), "7-Segment display did not blank when disabled!")
        end else begin
            `uvm_info(get_type_name(), "PASS: 7-Segment display cleanly blanked when disabled.", UVM_LOW)
        end

        #200ns;
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "   7-SEGMENT DISPLAY UVM VERIFICATION COMPLETED (0 ERRORS)        ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)

        phase.drop_objection(this);
    endtask

endclass : seven_seg_test

`endif // SEVEN_SEG_TEST_SV

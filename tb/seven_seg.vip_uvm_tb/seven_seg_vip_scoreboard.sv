// =============================================================================
// 7-Segment Display VIP Scoreboard: seven_seg_vip_scoreboard
// =============================================================================
`ifndef SEVEN_SEG_VIP_SCOREBOARD_SV
`define SEVEN_SEG_VIP_SCOREBOARD_SV

class seven_seg_vip_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(seven_seg_vip_scoreboard)

    uvm_analysis_imp #(seven_seg_vip_item, seven_seg_vip_scoreboard) mon_imp;

    int match_count    = 0;
    int mismatch_count = 0;

    bit [6:0] latest_seg  [0:3];
    bit       latest_dp   [0:3];
    bit [3:0] latest_hex  [0:3];
    bit       latest_valid[0:3];
    bit       digit_seen  [0:3];

    function new(string name, uvm_component parent);
        super.new(name, parent);
        mon_imp = new("mon_imp", this);
        clear_history();
    endfunction

    function void clear_history();
        for (int i = 0; i < 4; i++) begin
            latest_seg[i]   = 7'h0;
            latest_dp[i]    = 1'b0;
            latest_hex[i]   = 4'h0;
            latest_valid[i] = 1'b0;
            digit_seen[i]   = 1'b0;
        end
    endfunction

    virtual function void write(seven_seg_vip_item item);
        latest_seg[item.digit_idx]   = item.raw_seg;
        latest_dp[item.digit_idx]    = item.dp;
        latest_hex[item.digit_idx]   = item.decoded_nibble;
        latest_valid[item.digit_idx] = item.valid_hex;
        digit_seen[item.digit_idx]   = 1'b1;
    endfunction

    function void check_display_hex(bit [15:0] exp_data, bit [3:0] exp_dp = 4'h0);
        bit ok = 1'b1;
        bit [15:0] observed_hex;
        bit [3:0]  observed_dp;

        for (int d = 0; d < 4; d++) begin
            bit [3:0] exp_nib = exp_data[d*4 +: 4];
            if (!digit_seen[d]) begin
                `uvm_error(get_type_name(), $sformatf("[SCOREBOARD FAIL] Digit %0d was never scanned!", d))
                ok = 1'b0;
            end else if (!latest_valid[d] || latest_hex[d] !== exp_nib || latest_dp[d] !== exp_dp[d]) begin
                `uvm_error(get_type_name(), $sformatf(
                    "[SCOREBOARD FAIL] Digit %0d mismatch! Exp hex=0x%01h dp=%b | Obs valid=%b hex=0x%01h seg=7'b%07b dp=%b",
                    d, exp_nib, exp_dp[d], latest_valid[d], latest_hex[d], latest_seg[d], latest_dp[d]))
                ok = 1'b0;
            end
            observed_hex[d*4 +: 4] = latest_hex[d];
            observed_dp[d]         = latest_dp[d];
        end

        if (ok) begin
            `uvm_info(get_type_name(), $sformatf(
                "[SCOREBOARD PASS] 7-Segment Display Match! Value=0x%04h, DP=4'b%04b",
                observed_hex, observed_dp), UVM_LOW)
            match_count++;
        end else begin
            mismatch_count++;
        end
    endfunction

    function void check_display_raw(bit [31:0] exp_raw);
        bit ok = 1'b1;
        for (int d = 0; d < 4; d++) begin
            bit [7:0] exp_byte = exp_raw[d*8 +: 8];
            if (!digit_seen[d]) begin
                `uvm_error(get_type_name(), $sformatf("[SCOREBOARD FAIL] Digit %0d not scanned in raw mode!", d))
                ok = 1'b0;
            end else if (latest_seg[d] !== exp_byte[6:0] || latest_dp[d] !== exp_byte[7]) begin
                `uvm_error(get_type_name(), $sformatf(
                    "[SCOREBOARD FAIL] Raw Digit %0d mismatch! Exp=0x%02h, Obs={%b, 7'b%07b}",
                    d, exp_byte, latest_dp[d], latest_seg[d]))
                ok = 1'b0;
            end
        end

        if (ok) begin
            `uvm_info(get_type_name(), $sformatf(
                "[SCOREBOARD PASS] 7-Segment Raw Mode Match! Raw=0x%08h", exp_raw), UVM_LOW)
            match_count++;
        end else begin
            mismatch_count++;
        end
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), "             7-SEGMENT DISPLAY SCOREBOARD SUMMARY                 ", UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("  Total Scoreboard Matches    : %0d", match_count), UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("  Total Scoreboard Mismatches : %0d", mismatch_count), UVM_LOW)
        `uvm_info(get_type_name(), "==================================================================", UVM_LOW)
        if (mismatch_count > 0) begin
            `uvm_error(get_type_name(), "7-Segment Display Verification Failed!")
        end else if (match_count > 0) begin
            `uvm_info(get_type_name(), "7-Segment Display Verification Completed Successfully!", UVM_LOW)
        end
    endfunction
endclass : seven_seg_vip_scoreboard

`endif // SEVEN_SEG_VIP_SCOREBOARD_SV

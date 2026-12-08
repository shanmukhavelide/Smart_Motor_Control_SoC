// =============================================================================
// 7-Segment Display VIP Monitor: seven_seg_vip_monitor
// Passively monitors multiplexed 4-digit 7-segment display outputs
// =============================================================================
`ifndef SEVEN_SEG_VIP_MONITOR_SV
`define SEVEN_SEG_VIP_MONITOR_SV

class seven_seg_vip_monitor extends uvm_monitor;
    virtual seven_seg_vip_if vif;
    uvm_analysis_port #(seven_seg_vip_item) ap;

    `uvm_component_utils(seven_seg_vip_monitor)

    function new(string name, uvm_component parent);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual seven_seg_vip_if)::get(this, "", "vif", vif)) begin
            `uvm_fatal(get_type_name(), "Virtual interface seven_seg_vip_if not found in uvm_config_db!")
        end
    endfunction

    task run_phase(uvm_phase phase);
        logic [3:0] prev_an  = 4'h0;
        logic [6:0] prev_seg = 7'h0;
        logic       prev_dp  = 1'b0;
        seven_seg_vip_item item;

        wait (vif.rst_n === 1'b1);
        `uvm_info(get_type_name(), "7-Segment VIP Monitor active and observing display...", UVM_LOW)

        forever begin
            @(posedge vif.clk);
            #1ps;
            if ((vif.seven_seg_an_o !== prev_an) ||
                (vif.seven_seg_o    !== prev_seg) ||
                (vif.seven_seg_dp_o !== prev_dp)) begin

                prev_an  = vif.seven_seg_an_o;
                prev_seg = vif.seven_seg_o;
                prev_dp  = vif.seven_seg_dp_o;

                // Recognize active-HIGH one-hot anode scan
                if ($onehot(vif.seven_seg_an_o)) begin
                    item = seven_seg_vip_item::type_id::create("item");
                    case (vif.seven_seg_an_o)
                        4'b0001: item.digit_idx = 2'd0;
                        4'b0010: item.digit_idx = 2'd1;
                        4'b0100: item.digit_idx = 2'd2;
                        4'b1000: item.digit_idx = 2'd3;
                        default: item.digit_idx = 2'd0;
                    endcase
                    item.raw_seg   = vif.seven_seg_o;
                    item.dp        = vif.seven_seg_dp_o;
                    item.valid_hex = seven_seg_vip_item::decode_7seg(vif.seven_seg_o, item.decoded_nibble);
                    ap.write(item);
                end
            end
        end
    endtask
endclass : seven_seg_vip_monitor

`endif // SEVEN_SEG_VIP_MONITOR_SV

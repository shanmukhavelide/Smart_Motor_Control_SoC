`ifndef SEVEN_SEG_VIP_AGENT_SV
`define SEVEN_SEG_VIP_AGENT_SV

class seven_seg_vip_agent extends uvm_agent;
    seven_seg_vip_driver    drv;
    seven_seg_vip_monitor   mon;
    seven_seg_vip_sequencer seqr;

    `uvm_component_utils(seven_seg_vip_agent)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        mon = seven_seg_vip_monitor::type_id::create("mon", this);
        if (get_is_active() == UVM_ACTIVE) begin
            drv  = seven_seg_vip_driver::type_id::create("drv", this);
            seqr = seven_seg_vip_sequencer::type_id::create("seqr", this);
        end
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if (get_is_active() == UVM_ACTIVE) begin
            drv.seq_item_port.connect(seqr.seq_item_export);
        end
    endfunction
endclass : seven_seg_vip_agent

`endif // SEVEN_SEG_VIP_AGENT_SV

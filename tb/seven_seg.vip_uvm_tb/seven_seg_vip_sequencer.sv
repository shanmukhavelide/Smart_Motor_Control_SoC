`ifndef SEVEN_SEG_VIP_SEQUENCER_SV
`define SEVEN_SEG_VIP_SEQUENCER_SV

class seven_seg_vip_sequencer extends uvm_sequencer #(seven_seg_vip_item);
    `uvm_component_utils(seven_seg_vip_sequencer)
    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction
endclass : seven_seg_vip_sequencer

`endif // SEVEN_SEG_VIP_SEQUENCER_SV

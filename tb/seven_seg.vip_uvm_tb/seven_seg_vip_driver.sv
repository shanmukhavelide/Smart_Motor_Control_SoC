`ifndef SEVEN_SEG_VIP_DRIVER_SV
`define SEVEN_SEG_VIP_DRIVER_SV

class seven_seg_vip_driver extends uvm_driver #(seven_seg_vip_item);
    virtual seven_seg_vip_if vif;
    `uvm_component_utils(seven_seg_vip_driver)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        void'(uvm_config_db#(virtual seven_seg_vip_if)::get(this, "", "vif", vif));
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            seq_item_port.get_next_item(req);
            @(posedge vif.clk);
            seq_item_port.item_done();
        end
    endtask
endclass : seven_seg_vip_driver

`endif // SEVEN_SEG_VIP_DRIVER_SV

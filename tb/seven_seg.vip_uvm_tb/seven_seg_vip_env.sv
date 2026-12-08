`ifndef SEVEN_SEG_VIP_ENV_SV
`define SEVEN_SEG_VIP_ENV_SV

class seven_seg_vip_env extends uvm_env;
    seven_seg_vip_agent      agent;
    seven_seg_vip_scoreboard sb;

    `uvm_component_utils(seven_seg_vip_env)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        uvm_config_db#(uvm_active_passive_enum)::set(this, "agent", "is_active", UVM_PASSIVE);
        agent = seven_seg_vip_agent::type_id::create("agent", this);
        sb    = seven_seg_vip_scoreboard::type_id::create("sb", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        agent.mon.ap.connect(sb.mon_imp);
    endfunction
endclass : seven_seg_vip_env

`endif // SEVEN_SEG_VIP_ENV_SV

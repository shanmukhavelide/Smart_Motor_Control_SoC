`ifndef SEVEN_SEG_VIP_PKG_SV
`define SEVEN_SEG_VIP_PKG_SV

package seven_seg_vip_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    `include "seven_seg_vip_item.sv"
    `include "seven_seg_vip_sequencer.sv"
    `include "seven_seg_vip_driver.sv"
    `include "seven_seg_vip_monitor.sv"
    `include "seven_seg_vip_agent.sv"
    `include "seven_seg_vip_scoreboard.sv"
    `include "seven_seg_vip_env.sv"
endpackage : seven_seg_vip_pkg

`endif // SEVEN_SEG_VIP_PKG_SV

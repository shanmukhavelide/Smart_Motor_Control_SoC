// =============================================================================
// 7-Segment Display VIP Interface: seven_seg_vip_if
// =============================================================================
`ifndef SEVEN_SEG_VIP_IF_SV
`define SEVEN_SEG_VIP_IF_SV

interface seven_seg_vip_if (
    input logic clk,
    input logic rst_n
);
    logic [6:0] seven_seg_o;
    logic       seven_seg_dp_o;
    logic [3:0] seven_seg_an_o;
endinterface : seven_seg_vip_if

`endif // SEVEN_SEG_VIP_IF_SV

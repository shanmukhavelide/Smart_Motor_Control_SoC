// =============================================================================
// 7-Segment Display VIP Sequence Item: seven_seg_vip_item
// =============================================================================
`ifndef SEVEN_SEG_VIP_ITEM_SV
`define SEVEN_SEG_VIP_ITEM_SV

class seven_seg_vip_item extends uvm_sequence_item;
    bit [1:0] digit_idx;
    bit [6:0] raw_seg;
    bit       dp;
    bit [3:0] decoded_nibble;
    bit       valid_hex;

    `uvm_object_utils_begin(seven_seg_vip_item)
        `uvm_field_int(digit_idx,      UVM_ALL_ON)
        `uvm_field_int(raw_seg,        UVM_ALL_ON)
        `uvm_field_int(dp,             UVM_ALL_ON)
        `uvm_field_int(decoded_nibble, UVM_ALL_ON)
        `uvm_field_int(valid_hex,      UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "seven_seg_vip_item");
        super.new(name);
    endfunction

    static function bit decode_7seg(input bit [6:0] seg, output bit [3:0] nibble);
        case (seg)
            7'b0111111: begin nibble = 4'h0; return 1'b1; end
            7'b0000110: begin nibble = 4'h1; return 1'b1; end
            7'b1011011: begin nibble = 4'h2; return 1'b1; end
            7'b1001111: begin nibble = 4'h3; return 1'b1; end
            7'b1100110: begin nibble = 4'h4; return 1'b1; end
            7'b1101101: begin nibble = 4'h5; return 1'b1; end
            7'b1111101: begin nibble = 4'h6; return 1'b1; end
            7'b0000111: begin nibble = 4'h7; return 1'b1; end
            7'b1111111: begin nibble = 4'h8; return 1'b1; end
            7'b1101111: begin nibble = 4'h9; return 1'b1; end
            7'b1110111: begin nibble = 4'hA; return 1'b1; end
            7'b1111100: begin nibble = 4'hB; return 1'b1; end
            7'b0111001: begin nibble = 4'hC; return 1'b1; end
            7'b1011110: begin nibble = 4'hD; return 1'b1; end
            7'b1111001: begin nibble = 4'hE; return 1'b1; end
            7'b1110001: begin nibble = 4'hF; return 1'b1; end
            default:    begin nibble = 4'h0; return 1'b0; end
        endcase
    endfunction
endclass : seven_seg_vip_item

`endif // SEVEN_SEG_VIP_ITEM_SV

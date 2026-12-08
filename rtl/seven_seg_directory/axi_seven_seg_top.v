`timescale 1ns/1ps

// =============================================================================
// Module: axi_seven_seg_top
// Description: AXI4-Lite 4-Digit Multiplexed 7-Segment Display Controller
//              Base Address: 0x4000_8000 (Interconnect Port M06)
//
// Register Map:
//   0x00 SEG_DATA  (R/W) : [15:0] 4-digit hex/BCD nibbles (D3[15:12]..D0[3:0])
//   0x04 SEG_CTRL  (R/W) : [0] Display Enable (1=ON, 0=Blank)
//                          [1] Decode Mode (1=Hex-to-7Seg, 0=Raw SEG_RAW)
//                          [2] Active-Low Output Polarity (0=Active-HIGH, 1=Active-LOW)
//                          [19:4] Multiplex Refresh Divider (default=4 cycles/digit)
//   0x08 SEG_DP    (R/W) : [3:0] Decimal Point enable per digit (bit i = digit i)
//   0x0C SEG_RAW   (R/W) : [31:0] Raw 7-seg + DP patterns (8b per digit)
//   0x10 SEG_STAT  (RO)  : [1:0] Currently scanned digit index (0..3)
//
// Segment Bit Mapping: seven_seg_o[6:0] = {g, f, e, d, c, b, a}
// =============================================================================
module axi_seven_seg_top #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 32,
    parameter STRB_WIDTH = (DATA_WIDTH/8),
    parameter ID_WIDTH   = 12
)(
    input  wire                  axi_aclk,
    input  wire                  axi_aresetn,

    // AXI4-Lite Write Address Channel
    input  wire [ID_WIDTH-1:0]   axi_awid,
    input  wire [ADDR_WIDTH-1:0] axi_awaddr,
    input  wire                  axi_awvalid,
    output reg                   axi_awready,

    // AXI4-Lite Write Data Channel
    input  wire [DATA_WIDTH-1:0] axi_wdata,
    input  wire [STRB_WIDTH-1:0] axi_wstrb,
    input  wire                  axi_wvalid,
    output reg                   axi_wready,

    // AXI4-Lite Write Response Channel
    output reg  [ID_WIDTH-1:0]   axi_bid,
    output reg  [1:0]            axi_bresp,
    output reg                   axi_bvalid,
    input  wire                  axi_bready,

    // AXI4-Lite Read Address Channel
    input  wire [ID_WIDTH-1:0]   axi_arid,
    input  wire [ADDR_WIDTH-1:0] axi_araddr,
    input  wire                  axi_arvalid,
    output reg                   axi_arready,

    // AXI4-Lite Read Data Channel
    output reg  [ID_WIDTH-1:0]   axi_rid,
    output reg  [DATA_WIDTH-1:0] axi_rdata,
    output reg  [1:0]            axi_rresp,
    output reg                   axi_rvalid,
    input  wire                  axi_rready,

    // External 7-Segment Display Pins
    output reg  [6:0]            seven_seg_o,
    output reg                   seven_seg_dp_o,
    output reg  [3:0]            seven_seg_an_o
);

    localparam [4:0] REG_DATA = 5'h00;
    localparam [4:0] REG_CTRL = 5'h04;
    localparam [4:0] REG_DP   = 5'h08;
    localparam [4:0] REG_RAW  = 5'h0C;
    localparam [4:0] REG_STAT = 5'h10;

    // Control & Data Registers
    reg [31:0] seg_data_reg;
    reg [31:0] seg_ctrl_reg;
    reg [31:0] seg_dp_reg;
    reg [31:0] seg_raw_reg;
    reg [15:0] div_cnt;
    reg [1:0]  digit_idx;

    wire        disp_en      = seg_ctrl_reg[0];
    wire        decode_mode  = seg_ctrl_reg[1];
    wire        invert_pol   = seg_ctrl_reg[2];
    wire [15:0] refresh_div  = (seg_ctrl_reg[19:4] == 16'd0) ? 16'd1 : seg_ctrl_reg[19:4];

    // -------------------------------------------------------------------------
    // AXI4-Lite Slave Engine
    // -------------------------------------------------------------------------
    reg                  aw_captured;
    reg [ADDR_WIDTH-1:0] awaddr_q;
    reg [ID_WIDTH-1:0]   awid_q;
    reg                  w_captured;
    reg [DATA_WIDTH-1:0] wdata_q;
    reg [STRB_WIDTH-1:0] wstrb_q;

    wire wr_fire = (aw_captured || axi_awvalid) && (w_captured || axi_wvalid) && !axi_bvalid;
    wire [4:0] wr_offset = aw_captured ? awaddr_q[4:0] : axi_awaddr[4:0];
    wire [31:0] wr_val   = w_captured  ? wdata_q       : axi_wdata;
    wire [3:0]  wr_strb  = w_captured  ? wstrb_q       : axi_wstrb;
    wire [ID_WIDTH-1:0] wr_id = aw_captured ? awid_q   : axi_awid;

    function automatic [31:0] apply_wstrb(
        input [31:0] old_val,
        input [31:0] new_val,
        input [3:0]  strb
    );
        begin
            apply_wstrb[7:0]   = strb[0] ? new_val[7:0]   : old_val[7:0];
            apply_wstrb[15:8]  = strb[1] ? new_val[15:8]  : old_val[15:8];
            apply_wstrb[23:16] = strb[2] ? new_val[23:16] : old_val[23:16];
            apply_wstrb[31:24] = strb[3] ? new_val[31:24] : old_val[31:24];
        end
    endfunction

    always @(posedge axi_aclk or negedge axi_aresetn) begin
        if (!axi_aresetn) begin
            axi_awready  <= 1'b1;
            axi_wready   <= 1'b1;
            axi_bvalid   <= 1'b0;
            axi_bresp    <= 2'b00;
            axi_bid      <= {ID_WIDTH{1'b0}};
            axi_arready  <= 1'b1;
            axi_rvalid   <= 1'b0;
            axi_rresp    <= 2'b00;
            axi_rid      <= {ID_WIDTH{1'b0}};
            axi_rdata    <= 32'h0;
            aw_captured  <= 1'b0;
            w_captured   <= 1'b0;
            awaddr_q     <= {ADDR_WIDTH{1'b0}};
            awid_q       <= {ID_WIDTH{1'b0}};
            wdata_q      <= 32'h0;
            wstrb_q      <= 4'h0;
            seg_data_reg <= 32'h0000_0000;
            // Default: Enable=0, Decode=1, Active-HIGH, refresh_div=4
            seg_ctrl_reg <= 32'h0000_0042;
            seg_dp_reg   <= 32'h0000_0000;
            seg_raw_reg  <= 32'h0000_0000;
        end else begin
            // Write response handshake
            if (axi_bvalid && axi_bready) begin
                axi_bvalid  <= 1'b0;
                axi_awready <= 1'b1;
                axi_wready  <= 1'b1;
            end

            // Capture partial write channels
            if (!wr_fire) begin
                if (axi_awvalid && axi_awready) begin
                    aw_captured <= 1'b1;
                    awaddr_q    <= axi_awaddr;
                    awid_q      <= axi_awid;
                    axi_awready <= 1'b0;
                end
                if (axi_wvalid && axi_wready) begin
                    w_captured <= 1'b1;
                    wdata_q    <= axi_wdata;
                    wstrb_q    <= axi_wstrb;
                    axi_wready <= 1'b0;
                end
            end else begin
                aw_captured <= 1'b0;
                w_captured  <= 1'b0;
                axi_awready <= 1'b0;
                axi_wready  <= 1'b0;
                axi_bvalid  <= 1'b1;
                axi_bresp   <= 2'b00;
                axi_bid     <= wr_id;

                case (wr_offset)
                    REG_DATA: seg_data_reg <= apply_wstrb(seg_data_reg, wr_val, wr_strb);
                    REG_CTRL: seg_ctrl_reg <= apply_wstrb(seg_ctrl_reg, wr_val, wr_strb);
                    REG_DP:   seg_dp_reg   <= apply_wstrb(seg_dp_reg,   wr_val, wr_strb);
                    REG_RAW:  seg_raw_reg  <= apply_wstrb(seg_raw_reg,  wr_val, wr_strb);
                    default: ;
                endcase
            end

            // Read channel
            if (axi_rvalid && axi_rready) begin
                axi_rvalid  <= 1'b0;
                axi_arready <= 1'b1;
            end else if (axi_arvalid && axi_arready) begin
                axi_arready <= 1'b0;
                axi_rvalid  <= 1'b1;
                axi_rid     <= axi_arid;
                axi_rresp   <= 2'b00;
                case (axi_araddr[4:0])
                    REG_DATA: axi_rdata <= seg_data_reg;
                    REG_CTRL: axi_rdata <= seg_ctrl_reg;
                    REG_DP:   axi_rdata <= seg_dp_reg;
                    REG_RAW:  axi_rdata <= seg_raw_reg;
                    REG_STAT: axi_rdata <= {30'd0, digit_idx};
                    default:  axi_rdata <= 32'h0000_0000;
                endcase
            end
        end
    end

    // -------------------------------------------------------------------------
    // Multiplexed 4-Digit Scan Counter & 7-Segment Decoder
    // -------------------------------------------------------------------------
    always @(posedge axi_aclk or negedge axi_aresetn) begin
        if (!axi_aresetn) begin
            div_cnt   <= 16'd0;
            digit_idx <= 2'd0;
        end else if (!disp_en) begin
            div_cnt   <= 16'd0;
            digit_idx <= 2'd0;
        end else if (div_cnt >= (refresh_div - 16'd1)) begin
            div_cnt   <= 16'd0;
            digit_idx <= digit_idx + 2'd1;
        end else begin
            div_cnt <= div_cnt + 16'd1;
        end
    end

    function automatic [6:0] hex_to_7seg(input [3:0] nibble);
        case (nibble)
            4'h0: hex_to_7seg = 7'b0111111; // 0: a,b,c,d,e,f
            4'h1: hex_to_7seg = 7'b0000110; // 1: b,c
            4'h2: hex_to_7seg = 7'b1011011; // 2: a,b,d,e,g
            4'h3: hex_to_7seg = 7'b1001111; // 3: a,b,c,d,g
            4'h4: hex_to_7seg = 7'b1100110; // 4: b,c,f,g
            4'h5: hex_to_7seg = 7'b1101101; // 5: a,c,d,f,g
            4'h6: hex_to_7seg = 7'b1111101; // 6: a,c,d,e,f,g
            4'h7: hex_to_7seg = 7'b0000111; // 7: a,b,c
            4'h8: hex_to_7seg = 7'b1111111; // 8: a,b,c,d,e,f,g
            4'h9: hex_to_7seg = 7'b1101111; // 9: a,b,c,d,f,g
            4'hA: hex_to_7seg = 7'b1110111; // A: a,b,c,e,f,g
            4'hB: hex_to_7seg = 7'b1111100; // b: c,d,e,f,g
            4'hC: hex_to_7seg = 7'b0111001; // C: a,d,e,f
            4'hD: hex_to_7seg = 7'b1011110; // d: b,c,d,e,g
            4'hE: hex_to_7seg = 7'b1111001; // E: a,d,e,f,g
            4'hF: hex_to_7seg = 7'b1110001; // F: a,e,f,g
            default: hex_to_7seg = 7'b0000000;
        endcase
    endfunction

    reg [3:0] active_nibble;
    reg [7:0] active_raw;
    reg       active_dp;
    reg [3:0] active_an;
    reg [6:0] active_seg;

    always @(*) begin
        case (digit_idx)
            2'd0: begin
                active_nibble = seg_data_reg[3:0];
                active_raw    = seg_raw_reg[7:0];
                active_dp     = seg_dp_reg[0];
                active_an     = 4'b0001;
            end
            2'd1: begin
                active_nibble = seg_data_reg[7:4];
                active_raw    = seg_raw_reg[15:8];
                active_dp     = seg_dp_reg[1];
                active_an     = 4'b0010;
            end
            2'd2: begin
                active_nibble = seg_data_reg[11:8];
                active_raw    = seg_raw_reg[23:16];
                active_dp     = seg_dp_reg[2];
                active_an     = 4'b0100;
            end
            2'd3: begin
                active_nibble = seg_data_reg[15:12];
                active_raw    = seg_raw_reg[31:24];
                active_dp     = seg_dp_reg[3];
                active_an     = 4'b1000;
            end
        endcase

        if (!disp_en) begin
            active_seg = 7'b0000000;
            active_dp  = 1'b0;
            active_an  = 4'b0000;
        end else if (decode_mode) begin
            active_seg = hex_to_7seg(active_nibble);
        end else begin
            active_seg = active_raw[6:0];
            active_dp  = active_raw[7];
        end

        seven_seg_o    = invert_pol ? ~active_seg : active_seg;
        seven_seg_dp_o = invert_pol ? ~active_dp  : active_dp;
        seven_seg_an_o = invert_pol ? ~active_an  : active_an;
    end

endmodule

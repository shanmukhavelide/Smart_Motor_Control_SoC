`timescale 1ns/1ps

// =============================================================================
// Module: axi_64to32_bridge
// Description: Converts a 64-bit AXI4 Master interface (e.g., VeeR EL2 LSU)
//              into a 32-bit single-beat AXI4 Master interface compatible with
//              the 32-bit AXI interconnect and AXI4-Lite peripherals.
//              Handles 8/16/32-bit lane steering via addr[2] as well as
//              64-bit (axsize=3'b011) and multi-beat burst splitting.
// =============================================================================
module axi_64to32_bridge #(
    parameter ADDR_WIDTH = 32,
    parameter ID_WIDTH   = 12
)(
    input  wire                  clk,
    input  wire                  rst_n,

    // 64-bit AXI4 Slave Port (from CPU Master)
    input  wire [ID_WIDTH-1:0]   s_axi_awid,
    input  wire [ADDR_WIDTH-1:0] s_axi_awaddr,
    input  wire [7:0]            s_axi_awlen,
    input  wire [2:0]            s_axi_awsize,
    input  wire [1:0]            s_axi_awburst,
    input  wire                  s_axi_awlock,
    input  wire [3:0]            s_axi_awcache,
    input  wire [2:0]            s_axi_awprot,
    input  wire                  s_axi_awvalid,
    output reg                   s_axi_awready,

    input  wire [63:0]           s_axi_wdata,
    input  wire [7:0]            s_axi_wstrb,
    input  wire                  s_axi_wlast,
    input  wire                  s_axi_wvalid,
    output reg                   s_axi_wready,

    output reg  [ID_WIDTH-1:0]   s_axi_bid,
    output reg  [1:0]            s_axi_bresp,
    output reg                   s_axi_bvalid,
    input  wire                  s_axi_bready,

    input  wire [ID_WIDTH-1:0]   s_axi_arid,
    input  wire [ADDR_WIDTH-1:0] s_axi_araddr,
    input  wire [7:0]            s_axi_arlen,
    input  wire [2:0]            s_axi_arsize,
    input  wire [1:0]            s_axi_arburst,
    input  wire                  s_axi_arlock,
    input  wire [3:0]            s_axi_arcache,
    input  wire [2:0]            s_axi_arprot,
    input  wire                  s_axi_arvalid,
    output reg                   s_axi_arready,

    output reg  [ID_WIDTH-1:0]   s_axi_rid,
    output reg  [63:0]           s_axi_rdata,
    output reg  [1:0]            s_axi_rresp,
    output reg                   s_axi_rlast,
    output reg                   s_axi_rvalid,
    input  wire                  s_axi_rready,

    // 32-bit AXI4 Master Port (to Interconnect)
    output reg  [ID_WIDTH-1:0]   m_axi_awid,
    output reg  [ADDR_WIDTH-1:0] m_axi_awaddr,
    output reg  [7:0]            m_axi_awlen,
    output reg  [2:0]            m_axi_awsize,
    output reg  [1:0]            m_axi_awburst,
    output reg                   m_axi_awlock,
    output reg  [3:0]            m_axi_awcache,
    output reg  [2:0]            m_axi_awprot,
    output reg                   m_axi_awvalid,
    input  wire                  m_axi_awready,

    output reg  [31:0]           m_axi_wdata,
    output reg  [3:0]            m_axi_wstrb,
    output reg                   m_axi_wlast,
    output reg                   m_axi_wvalid,
    input  wire                  m_axi_wready,

    input  wire [ID_WIDTH-1:0]   m_axi_bid,
    input  wire [1:0]            m_axi_bresp,
    input  wire                  m_axi_bvalid,
    output reg                   m_axi_bready,

    output reg  [ID_WIDTH-1:0]   m_axi_arid,
    output reg  [ADDR_WIDTH-1:0] m_axi_araddr,
    output reg  [7:0]            m_axi_arlen,
    output reg  [2:0]            m_axi_arsize,
    output reg  [1:0]            m_axi_arburst,
    output reg                   m_axi_arlock,
    output reg  [3:0]            m_axi_arcache,
    output reg  [2:0]            m_axi_arprot,
    output reg                   m_axi_arvalid,
    input  wire                  m_axi_arready,

    input  wire [ID_WIDTH-1:0]   m_axi_rid,
    input  wire [31:0]           m_axi_rdata,
    input  wire [1:0]            m_axi_rresp,
    input  wire                  m_axi_rlast,
    input  wire                  m_axi_rvalid,
    output reg                   m_axi_rready
);

    // -------------------------------------------------------------------------
    // Write Channel State Machine
    // -------------------------------------------------------------------------
    localparam [2:0] WR_IDLE      = 3'd0,
                     WR_GET_W     = 3'd1,
                     WR_ISSUE_M   = 3'd2,
                     WR_WAIT_B    = 3'd3,
                     WR_SEND_RESP = 3'd4;

    reg [2:0]            wr_state;
    reg [ID_WIDTH-1:0]   wr_id;
    reg [ADDR_WIDTH-1:0] wr_addr;
    reg [2:0]            wr_size;
    reg [1:0]            wr_burst;
    reg                  wr_lock;
    reg [3:0]            wr_cache;
    reg [2:0]            wr_prot;
    reg [63:0]           wr_data;
    reg [7:0]            wr_strb;
    reg                  wr_last;
    reg                  wr_sub_phase; // 0: low/single 32b, 1: high 32b of 64b beat
    reg                  wr_need_hi;
    reg [1:0]            wr_bresp_acc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_state      <= WR_IDLE;
            s_axi_awready <= 1'b0;
            s_axi_wready  <= 1'b0;
            s_axi_bvalid  <= 1'b0;
            s_axi_bid     <= {ID_WIDTH{1'b0}};
            s_axi_bresp   <= 2'b00;
            m_axi_awvalid <= 1'b0;
            m_axi_awid    <= {ID_WIDTH{1'b0}};
            m_axi_awaddr  <= {ADDR_WIDTH{1'b0}};
            m_axi_awlen   <= 8'd0;
            m_axi_awsize  <= 3'b010;
            m_axi_awburst <= 2'b01;
            m_axi_awlock  <= 1'b0;
            m_axi_awcache <= 4'h0;
            m_axi_awprot  <= 3'b000;
            m_axi_wvalid  <= 1'b0;
            m_axi_wdata   <= 32'h0;
            m_axi_wstrb   <= 4'h0;
            m_axi_wlast   <= 1'b0;
            m_axi_bready  <= 1'b0;
            wr_id         <= {ID_WIDTH{1'b0}};
            wr_addr       <= {ADDR_WIDTH{1'b0}};
            wr_size       <= 3'b010;
            wr_burst      <= 2'b01;
            wr_lock       <= 1'b0;
            wr_cache      <= 4'h0;
            wr_prot       <= 3'b000;
            wr_data       <= 64'h0;
            wr_strb       <= 8'h0;
            wr_last       <= 1'b0;
            wr_sub_phase  <= 1'b0;
            wr_need_hi    <= 1'b0;
            wr_bresp_acc  <= 2'b00;
        end else begin
            case (wr_state)
                WR_IDLE: begin
                    s_axi_awready <= 1'b1;
                    s_axi_wready  <= 1'b0;
                    s_axi_bvalid  <= 1'b0;
                    m_axi_bready  <= 1'b0;
                    wr_bresp_acc  <= 2'b00;
                    if (s_axi_awvalid && s_axi_awready) begin
                        s_axi_awready <= 1'b0;
                        wr_id         <= s_axi_awid;
                        wr_addr       <= s_axi_awaddr;
                        wr_size       <= s_axi_awsize;
                        wr_burst      <= s_axi_awburst;
                        wr_lock       <= s_axi_awlock;
                        wr_cache      <= s_axi_awcache;
                        wr_prot       <= s_axi_awprot;
                        s_axi_wready  <= 1'b1;
                        wr_state      <= WR_GET_W;
                    end
                end

                WR_GET_W: begin
                    if (s_axi_wvalid && s_axi_wready) begin
                        s_axi_wready <= 1'b0;
                        wr_data      <= s_axi_wdata;
                        wr_strb      <= s_axi_wstrb;
                        wr_last      <= s_axi_wlast;

                        m_axi_awid    <= wr_id;
                        m_axi_awlen   <= 8'd0;
                        m_axi_awburst <= 2'b01;
                        m_axi_awlock  <= wr_lock;
                        m_axi_awcache <= wr_cache;
                        m_axi_awprot  <= wr_prot;
                        m_axi_wlast   <= 1'b1;
                        m_axi_awvalid <= 1'b1;
                        m_axi_wvalid  <= 1'b1;
                        m_axi_bready  <= 1'b1;

                        if (wr_size == 3'b011) begin
                            // 64-bit beat: check which 32-bit halves are active
                            m_axi_awsize <= 3'b010;
                            if (s_axi_wstrb[3:0] != 4'h0 || s_axi_wstrb[7:4] == 4'h0) begin
                                m_axi_awaddr <= {wr_addr[ADDR_WIDTH-1:3], 3'b000};
                                m_axi_wdata  <= s_axi_wdata[31:0];
                                m_axi_wstrb  <= s_axi_wstrb[3:0];
                                wr_sub_phase <= 1'b0;
                                wr_need_hi   <= (s_axi_wstrb[7:4] != 4'h0);
                            end else begin
                                m_axi_awaddr <= {wr_addr[ADDR_WIDTH-1:3], 3'b100};
                                m_axi_wdata  <= s_axi_wdata[63:32];
                                m_axi_wstrb  <= s_axi_wstrb[7:4];
                                wr_sub_phase <= 1'b1;
                                wr_need_hi   <= 1'b0;
                            end
                        end else begin
                            // 8/16/32-bit beat: steer via addr[2]
                            m_axi_awaddr <= wr_addr;
                            m_axi_awsize <= wr_size;
                            m_axi_wdata  <= wr_addr[2] ? s_axi_wdata[63:32] : s_axi_wdata[31:0];
                            m_axi_wstrb  <= wr_addr[2] ? s_axi_wstrb[7:4]   : s_axi_wstrb[3:0];
                            wr_sub_phase <= 1'b0;
                            wr_need_hi   <= 1'b0;
                        end
                        wr_state <= WR_ISSUE_M;
                    end
                end

                WR_ISSUE_M: begin
                    if (m_axi_awvalid && m_axi_awready) m_axi_awvalid <= 1'b0;
                    if (m_axi_wvalid  && m_axi_wready)  m_axi_wvalid  <= 1'b0;

                    if ((!m_axi_awvalid || m_axi_awready) &&
                        (!m_axi_wvalid  || m_axi_wready)) begin
                        m_axi_awvalid <= 1'b0;
                        m_axi_wvalid  <= 1'b0;
                        wr_state      <= WR_WAIT_B;
                    end
                end

                WR_WAIT_B: begin
                    if (m_axi_bvalid && m_axi_bready) begin
                        if (m_axi_bresp != 2'b00) begin
                            wr_bresp_acc <= m_axi_bresp;
                        end
                        if (wr_need_hi) begin
                            // Issue upper 32-bit half of 64-bit beat
                            wr_need_hi    <= 1'b0;
                            wr_sub_phase  <= 1'b1;
                            m_axi_awaddr  <= {wr_addr[ADDR_WIDTH-1:3], 3'b100};
                            m_axi_awsize  <= 3'b010;
                            m_axi_wdata   <= wr_data[63:32];
                            m_axi_wstrb   <= wr_strb[7:4];
                            m_axi_wlast   <= 1'b1;
                            m_axi_awvalid <= 1'b1;
                            m_axi_wvalid  <= 1'b1;
                            wr_state      <= WR_ISSUE_M;
                        end else if (!wr_last) begin
                            // Advance to next beat in burst
                            if (wr_burst == 2'b01) begin
                                wr_addr <= wr_addr + (32'd1 << wr_size);
                            end
                            m_axi_bready <= 1'b0;
                            s_axi_wready <= 1'b1;
                            wr_state     <= WR_GET_W;
                        end else begin
                            m_axi_bready <= 1'b0;
                            s_axi_bid    <= wr_id;
                            s_axi_bresp  <= (m_axi_bresp != 2'b00) ? m_axi_bresp : wr_bresp_acc;
                            s_axi_bvalid <= 1'b1;
                            wr_state     <= WR_SEND_RESP;
                        end
                    end
                end

                WR_SEND_RESP: begin
                    if (s_axi_bvalid && s_axi_bready) begin
                        s_axi_bvalid  <= 1'b0;
                        s_axi_awready <= 1'b1;
                        wr_state      <= WR_IDLE;
                    end
                end

                default: wr_state <= WR_IDLE;
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // Read Channel State Machine
    // -------------------------------------------------------------------------
    localparam [2:0] RD_IDLE   = 3'd0,
                     RD_REQ_M  = 3'd1,
                     RD_WAIT_R = 3'd2,
                     RD_SEND_S = 3'd3;

    reg [2:0]            rd_state;
    reg [ID_WIDTH-1:0]   rd_id;
    reg [ADDR_WIDTH-1:0] rd_addr;
    reg [7:0]            rd_len_rem;
    reg [2:0]            rd_size;
    reg [1:0]            rd_burst;
    reg                  rd_lock;
    reg [3:0]            rd_cache;
    reg [2:0]            rd_prot;
    reg                  rd_sub_phase; // 0: low/single 32b, 1: high 32b of 64b beat
    reg [31:0]           rd_lo_buf;
    reg [1:0]            rd_resp_acc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_state      <= RD_IDLE;
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rid     <= {ID_WIDTH{1'b0}};
            s_axi_rdata   <= 64'h0;
            s_axi_rresp   <= 2'b00;
            s_axi_rlast   <= 1'b0;
            m_axi_arvalid <= 1'b0;
            m_axi_arid    <= {ID_WIDTH{1'b0}};
            m_axi_araddr  <= {ADDR_WIDTH{1'b0}};
            m_axi_arlen   <= 8'd0;
            m_axi_arsize  <= 3'b010;
            m_axi_arburst <= 2'b01;
            m_axi_arlock  <= 1'b0;
            m_axi_arcache <= 4'h0;
            m_axi_arprot  <= 3'b000;
            m_axi_rready  <= 1'b0;
            rd_id         <= {ID_WIDTH{1'b0}};
            rd_addr       <= {ADDR_WIDTH{1'b0}};
            rd_len_rem    <= 8'd0;
            rd_size       <= 3'b010;
            rd_burst      <= 2'b01;
            rd_lock       <= 1'b0;
            rd_cache      <= 4'h0;
            rd_prot       <= 3'b000;
            rd_sub_phase  <= 1'b0;
            rd_lo_buf     <= 32'h0;
            rd_resp_acc   <= 2'b00;
        end else begin
            case (rd_state)
                RD_IDLE: begin
                    s_axi_arready <= 1'b1;
                    s_axi_rvalid  <= 1'b0;
                    s_axi_rlast   <= 1'b0;
                    m_axi_rready  <= 1'b0;
                    if (s_axi_arvalid && s_axi_arready) begin
                        s_axi_arready <= 1'b0;
                        rd_id         <= s_axi_arid;
                        rd_addr       <= s_axi_araddr;
                        rd_len_rem    <= s_axi_arlen;
                        rd_size       <= s_axi_arsize;
                        rd_burst      <= s_axi_arburst;
                        rd_lock       <= s_axi_arlock;
                        rd_cache      <= s_axi_arcache;
                        rd_prot       <= s_axi_arprot;
                        rd_sub_phase  <= 1'b0;
                        rd_resp_acc   <= 2'b00;

                        m_axi_arid    <= s_axi_arid;
                        m_axi_araddr  <= (s_axi_arsize == 3'b011) ? {s_axi_araddr[ADDR_WIDTH-1:3], 3'b000} : s_axi_araddr;
                        m_axi_arlen   <= 8'd0;
                        m_axi_arsize  <= (s_axi_arsize == 3'b011) ? 3'b010 : s_axi_arsize;
                        m_axi_arburst <= 2'b01;
                        m_axi_arlock  <= s_axi_arlock;
                        m_axi_arcache <= s_axi_arcache;
                        m_axi_arprot  <= s_axi_arprot;
                        m_axi_arvalid <= 1'b1;
                        m_axi_rready  <= 1'b1;
                        rd_state      <= RD_REQ_M;
                    end
                end

                RD_REQ_M: begin
                    if (m_axi_arvalid && m_axi_arready) begin
                        m_axi_arvalid <= 1'b0;
                        rd_state      <= RD_WAIT_R;
                    end
                end

                RD_WAIT_R: begin
                    if (m_axi_rvalid && m_axi_rready) begin
                        if (rd_size == 3'b011 && !rd_sub_phase) begin
                            // First half of 64-bit read completed; now fetch upper 32 bits
                            rd_lo_buf     <= m_axi_rdata;
                            rd_resp_acc   <= m_axi_rresp;
                            rd_sub_phase  <= 1'b1;
                            m_axi_araddr  <= {rd_addr[ADDR_WIDTH-1:3], 3'b100};
                            m_axi_arsize  <= 3'b010;
                            m_axi_arvalid <= 1'b1;
                            rd_state      <= RD_REQ_M;
                        end else begin
                            m_axi_rready <= 1'b0;
                            s_axi_rid    <= rd_id;
                            s_axi_rdata  <= (rd_size == 3'b011) ? {m_axi_rdata, rd_lo_buf}
                                                                : {m_axi_rdata, m_axi_rdata};
                            s_axi_rresp  <= (m_axi_rresp != 2'b00) ? m_axi_rresp : rd_resp_acc;
                            s_axi_rlast  <= (rd_len_rem == 8'd0);
                            s_axi_rvalid <= 1'b1;
                            rd_state     <= RD_SEND_S;
                        end
                    end
                end

                RD_SEND_S: begin
                    if (s_axi_rvalid && s_axi_rready) begin
                        s_axi_rvalid <= 1'b0;
                        s_axi_rlast  <= 1'b0;
                        if (rd_len_rem == 8'd0) begin
                            s_axi_arready <= 1'b1;
                            rd_state      <= RD_IDLE;
                        end else begin
                            logic [ADDR_WIDTH-1:0] next_addr;
                            next_addr     = (rd_burst == 2'b01) ? (rd_addr + (32'd1 << rd_size)) : rd_addr;
                            rd_addr       <= next_addr;
                            rd_len_rem    <= rd_len_rem - 8'd1;
                            rd_sub_phase  <= 1'b0;
                            rd_resp_acc   <= 2'b00;
                            m_axi_araddr  <= (rd_size == 3'b011) ? {next_addr[ADDR_WIDTH-1:3], 3'b000} : next_addr;
                            m_axi_arsize  <= (rd_size == 3'b011) ? 3'b010 : rd_size;
                            m_axi_arvalid <= 1'b1;
                            m_axi_rready  <= 1'b1;
                            rd_state      <= RD_REQ_M;
                        end
                    end
                end

                default: rd_state <= RD_IDLE;
            endcase
        end
    end

endmodule

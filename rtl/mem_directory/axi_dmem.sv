`timescale 1ns/1ps

// =============================================================================
// Module: axi_dmem
// Description: 32-bit AXI4 Data Memory (DMEM) IP (64 KB, Byte-Addressable)
//              Connected to Interconnect M01 (Base 0x1000_0000).
//              Supports single-beat and burst AXI4 read/write transactions with
//              per-byte write strobes (wstrb[3:0]).
// =============================================================================
module axi_dmem #(
    parameter integer MEM_BYTES  = 65536, // 64 KB
    parameter integer ID_WIDTH   = 12,
    parameter integer ADDR_WIDTH = 32
)(
    input  wire                  clk,
    input  wire                  rst_n,

    // Write Address Channel
    input  wire [ID_WIDTH-1:0]   s_axi_awid,
    input  wire [ADDR_WIDTH-1:0] s_axi_awaddr,
    input  wire [7:0]            s_axi_awlen,
    input  wire [2:0]            s_axi_awsize,
    input  wire [1:0]            s_axi_awburst,
    input  wire                  s_axi_awvalid,
    output reg                   s_axi_awready,

    // Write Data Channel
    input  wire [31:0]           s_axi_wdata,
    input  wire [3:0]            s_axi_wstrb,
    input  wire                  s_axi_wlast,
    input  wire                  s_axi_wvalid,
    output reg                   s_axi_wready,

    // Write Response Channel
    output reg  [ID_WIDTH-1:0]   s_axi_bid,
    output reg  [1:0]            s_axi_bresp,
    output reg                   s_axi_bvalid,
    input  wire                  s_axi_bready,

    // Read Address Channel
    input  wire [ID_WIDTH-1:0]   s_axi_arid,
    input  wire [ADDR_WIDTH-1:0] s_axi_araddr,
    input  wire [7:0]            s_axi_arlen,
    input  wire [2:0]            s_axi_arsize,
    input  wire [1:0]            s_axi_arburst,
    input  wire                  s_axi_arvalid,
    output reg                   s_axi_arready,

    // Read Data Channel
    output reg  [ID_WIDTH-1:0]   s_axi_rid,
    output reg  [31:0]           s_axi_rdata,
    output reg  [1:0]            s_axi_rresp,
    output reg                   s_axi_rlast,
    output reg                   s_axi_rvalid,
    input  wire                  s_axi_rready
);

    localparam integer ADDR_LSB_MASK = MEM_BYTES - 1;

    reg [7:0] mem [0:MEM_BYTES-1];

    initial begin : init_dmem
        integer i;
        string dmem_hex;
        for (i = 0; i < MEM_BYTES; i = i + 1) begin
            mem[i] = 8'h00;
        end
        if ($value$plusargs("DMEM_HEX=%s", dmem_hex)) begin
            $readmemh(dmem_hex, mem);
            $display("[%0t ns] [AXI_DMEM] Loaded data image '%s' into %0d-byte DMEM.",
                     $time, dmem_hex, MEM_BYTES);
        end
    end

    function automatic [ADDR_WIDTH-1:0] calc_next_addr(
        input [ADDR_WIDTH-1:0] cur_addr,
        input [7:0]            len,
        input [2:0]            size,
        input [1:0]            burst
    );
        logic [ADDR_WIDTH-1:0] wrap_mask;
        logic [ADDR_WIDTH-1:0] step;
        step = (32'd1 << size);
        if (burst == 2'b00) begin
            calc_next_addr = cur_addr;
        end else if (burst == 2'b10) begin
            wrap_mask = (({24'd0, len} + 32'd1) << size) - 32'd1;
            calc_next_addr = (cur_addr & ~wrap_mask) | ((cur_addr + step) & wrap_mask);
        end else begin
            calc_next_addr = cur_addr + step;
        end
    endfunction

    // -------------------------------------------------------------------------
    // Write Channel FSM
    // -------------------------------------------------------------------------
    localparam [1:0] WR_IDLE = 2'd0,
                     WR_DATA = 2'd1,
                     WR_RESP = 2'd2;

    reg [1:0]            wr_state;
    reg [ID_WIDTH-1:0]   awid_q;
    reg [ADDR_WIDTH-1:0] awaddr_q;
    reg [7:0]            awlen_q;
    reg [2:0]            awsize_q;
    reg [1:0]            awburst_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_state      <= WR_IDLE;
            s_axi_awready <= 1'b1;
            s_axi_wready  <= 1'b0;
            s_axi_bvalid  <= 1'b0;
            s_axi_bid     <= {ID_WIDTH{1'b0}};
            s_axi_bresp   <= 2'b00;
            awid_q        <= {ID_WIDTH{1'b0}};
            awaddr_q      <= {ADDR_WIDTH{1'b0}};
            awlen_q       <= 8'd0;
            awsize_q      <= 3'b010;
            awburst_q     <= 2'b01;
        end else begin
            case (wr_state)
                WR_IDLE: begin
                    s_axi_awready <= 1'b1;
                    s_axi_wready  <= 1'b0;
                    s_axi_bvalid  <= 1'b0;
                    if (s_axi_awvalid && s_axi_awready) begin
                        s_axi_awready <= 1'b0;
                        s_axi_wready  <= 1'b1;
                        awid_q        <= s_axi_awid;
                        awaddr_q      <= s_axi_awaddr;
                        awlen_q       <= s_axi_awlen;
                        awsize_q      <= s_axi_awsize;
                        awburst_q     <= s_axi_awburst;
                        wr_state      <= WR_DATA;
                    end
                end

                WR_DATA: begin
                    if (s_axi_wvalid && s_axi_wready) begin
                        logic [ADDR_WIDTH-1:0] wa;
                        wa = {awaddr_q[ADDR_WIDTH-1:2], 2'b00} & ADDR_LSB_MASK;
                        if (s_axi_wstrb[0]) mem[wa + 0] <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) mem[wa + 1] <= s_axi_wdata[15:8];
                        if (s_axi_wstrb[2]) mem[wa + 2] <= s_axi_wdata[23:16];
                        if (s_axi_wstrb[3]) mem[wa + 3] <= s_axi_wdata[31:24];
                        awaddr_q <= calc_next_addr(awaddr_q, awlen_q, awsize_q, awburst_q);
                        if (s_axi_wlast) begin
                            s_axi_wready <= 1'b0;
                            s_axi_bid    <= awid_q;
                            s_axi_bresp  <= 2'b00;
                            s_axi_bvalid <= 1'b1;
                            wr_state     <= WR_RESP;
                        end
                    end
                end

                WR_RESP: begin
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
    // Read Channel FSM
    // -------------------------------------------------------------------------
    reg                  rd_active;
    reg [ID_WIDTH-1:0]   arid_q;
    reg [ADDR_WIDTH-1:0] araddr_q;
    reg [7:0]            arrem_q;
    reg [7:0]            arlen_q;
    reg [2:0]            arsize_q;
    reg [1:0]            arburst_q;

    function automatic [31:0] read_32(input [ADDR_WIDTH-1:0] addr);
        logic [ADDR_WIDTH-1:0] a;
        a = {addr[ADDR_WIDTH-1:2], 2'b00} & ADDR_LSB_MASK;
        read_32 = {mem[a + 3], mem[a + 2], mem[a + 1], mem[a + 0]};
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_active     <= 1'b0;
            s_axi_arready <= 1'b1;
            s_axi_rvalid  <= 1'b0;
            s_axi_rid     <= {ID_WIDTH{1'b0}};
            s_axi_rdata   <= 32'h0;
            s_axi_rresp   <= 2'b00;
            s_axi_rlast   <= 1'b0;
            arid_q        <= {ID_WIDTH{1'b0}};
            araddr_q      <= {ADDR_WIDTH{1'b0}};
            arrem_q       <= 8'd0;
            arlen_q       <= 8'd0;
            arsize_q      <= 3'b010;
            arburst_q     <= 2'b01;
        end else begin
            if (!rd_active) begin
                s_axi_arready <= 1'b1;
                if (s_axi_arvalid && s_axi_arready) begin
                    s_axi_arready <= 1'b0;
                    rd_active     <= 1'b1;
                    arid_q        <= s_axi_arid;
                    araddr_q      <= s_axi_araddr;
                    arrem_q       <= s_axi_arlen;
                    arlen_q       <= s_axi_arlen;
                    arsize_q      <= s_axi_arsize;
                    arburst_q     <= s_axi_arburst;

                    s_axi_rvalid  <= 1'b1;
                    s_axi_rid     <= s_axi_arid;
                    s_axi_rdata   <= read_32(s_axi_araddr);
                    s_axi_rresp   <= 2'b00;
                    s_axi_rlast   <= (s_axi_arlen == 8'd0);
                end
            end else if (s_axi_rvalid && s_axi_rready) begin
                if (arrem_q == 8'd0) begin
                    s_axi_rvalid  <= 1'b0;
                    s_axi_rlast   <= 1'b0;
                    rd_active     <= 1'b0;
                    s_axi_arready <= 1'b1;
                end else begin
                    logic [ADDR_WIDTH-1:0] nxt;
                    nxt = calc_next_addr(araddr_q, arlen_q, arsize_q, arburst_q);
                    araddr_q    <= nxt;
                    arrem_q     <= arrem_q - 8'd1;
                    s_axi_rdata <= read_32(nxt);
                    s_axi_rlast <= (arrem_q == 8'd1);
                end
            end
        end
    end

endmodule

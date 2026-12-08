`timescale 1ns/1ps

// =============================================================================
// Module: axi_imem
// Description: Dual-Port AXI4 Instruction Memory (IMEM) IP
//              - Port A (64-bit AXI4 Read-Only): Directly connected to VeeR EL2
//                IFU AXI master for high-bandwidth burst instruction fetching.
//              - Port B (32-bit AXI4 Read/Write): Connected to Interconnect M00
//                (Base 0x0000_0000) for LSU .rodata reads and testbench/UVM access.
//              - Supports Verilog hex initialization via +IMEM_HEX=<file> or
//                default parameter INIT_HEX_FILE.
// =============================================================================
module axi_imem #(
    parameter integer MEM_BYTES     = 65536, // 64 KB
    parameter integer IFU_ID_WIDTH  = 3,
    parameter integer SYS_ID_WIDTH  = 12,
    parameter integer ADDR_WIDTH    = 32,
    parameter string  INIT_HEX_FILE = "sw/firmware.hex"
)(
    input  wire                    clk,
    input  wire                    rst_n,

    // -------------------------------------------------------------------------
    // Port A: 64-bit AXI4 Read-Only Slave (CPU IFU)
    // -------------------------------------------------------------------------
    input  wire [IFU_ID_WIDTH-1:0] ifu_axi_arid,
    input  wire [ADDR_WIDTH-1:0]   ifu_axi_araddr,
    input  wire [7:0]              ifu_axi_arlen,
    input  wire [2:0]              ifu_axi_arsize,
    input  wire [1:0]              ifu_axi_arburst,
    input  wire                    ifu_axi_arvalid,
    output reg                     ifu_axi_arready,

    output reg  [IFU_ID_WIDTH-1:0] ifu_axi_rid,
    output reg  [63:0]             ifu_axi_rdata,
    output reg  [1:0]              ifu_axi_rresp,
    output reg                     ifu_axi_rlast,
    output reg                     ifu_axi_rvalid,
    input  wire                    ifu_axi_rready,

    // -------------------------------------------------------------------------
    // Port B: 32-bit AXI4 Read/Write Slave (Interconnect M00)
    // -------------------------------------------------------------------------
    input  wire [SYS_ID_WIDTH-1:0] s_axi_awid,
    input  wire [ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  wire [7:0]              s_axi_awlen,
    input  wire [2:0]              s_axi_awsize,
    input  wire [1:0]              s_axi_awburst,
    input  wire                    s_axi_awvalid,
    output reg                     s_axi_awready,

    input  wire [31:0]             s_axi_wdata,
    input  wire [3:0]              s_axi_wstrb,
    input  wire                    s_axi_wlast,
    input  wire                    s_axi_wvalid,
    output reg                     s_axi_wready,

    output reg  [SYS_ID_WIDTH-1:0] s_axi_bid,
    output reg  [1:0]              s_axi_bresp,
    output reg                     s_axi_bvalid,
    input  wire                    s_axi_bready,

    input  wire [SYS_ID_WIDTH-1:0] s_axi_arid,
    input  wire [ADDR_WIDTH-1:0]   s_axi_araddr,
    input  wire [7:0]              s_axi_arlen,
    input  wire [2:0]              s_axi_arsize,
    input  wire [1:0]              s_axi_arburst,
    input  wire                    s_axi_arvalid,
    output reg                     s_axi_arready,

    output reg  [SYS_ID_WIDTH-1:0] s_axi_rid,
    output reg  [31:0]             s_axi_rdata,
    output reg  [1:0]              s_axi_rresp,
    output reg                     s_axi_rlast,
    output reg                     s_axi_rvalid,
    input  wire                    s_axi_rready
);

    localparam integer ADDR_LSB_MASK = MEM_BYTES - 1;

    // Byte-addressable instruction memory storage
    reg [7:0] mem [0:MEM_BYTES-1];

    task automatic preload_hex(input string fname);
        integer i;
        for (i = 0; i < MEM_BYTES; i = i + 1) begin
            mem[i] = 8'h00;
        end
        if (fname != "") begin
            $readmemh(fname, mem);
            $display("[%0t ns] [AXI_IMEM] Loaded firmware image '%s' into %0d-byte IMEM.",
                     $time, fname, MEM_BYTES);
        end
    endtask

    initial begin
        string hex_name;
        if (!$value$plusargs("IMEM_HEX=%s", hex_name)) begin
            hex_name = INIT_HEX_FILE;
        end
        preload_hex(hex_name);
    end

    // Helper for AXI burst next address calculation (supports FIXED, INCR, WRAP)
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
            calc_next_addr = cur_addr; // FIXED
        end else if (burst == 2'b10) begin
            wrap_mask = (({24'd0, len} + 32'd1) << size) - 32'd1;
            calc_next_addr = (cur_addr & ~wrap_mask) | ((cur_addr + step) & wrap_mask); // WRAP
        end else begin
            calc_next_addr = cur_addr + step; // INCR
        end
    endfunction

    // -------------------------------------------------------------------------
    // Port A: 64-bit IFU Read Channel
    // -------------------------------------------------------------------------
    reg                    ifu_active;
    reg [IFU_ID_WIDTH-1:0] ifu_id_q;
    reg [ADDR_WIDTH-1:0]   ifu_addr_q;
    reg [7:0]              ifu_rem_q;
    reg [7:0]              ifu_len_q;
    reg [2:0]              ifu_size_q;
    reg [1:0]              ifu_burst_q;

    function automatic [63:0] read_64(input [ADDR_WIDTH-1:0] addr);
        logic [ADDR_WIDTH-1:0] a;
        a = {addr[ADDR_WIDTH-1:3], 3'b000} & ADDR_LSB_MASK;
        read_64 = {
            mem[a + 7], mem[a + 6], mem[a + 5], mem[a + 4],
            mem[a + 3], mem[a + 2], mem[a + 1], mem[a + 0]
        };
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ifu_active      <= 1'b0;
            ifu_axi_arready <= 1'b1;
            ifu_axi_rvalid  <= 1'b0;
            ifu_axi_rid     <= {IFU_ID_WIDTH{1'b0}};
            ifu_axi_rdata   <= 64'h0;
            ifu_axi_rresp   <= 2'b00;
            ifu_axi_rlast   <= 1'b0;
            ifu_id_q        <= {IFU_ID_WIDTH{1'b0}};
            ifu_addr_q      <= {ADDR_WIDTH{1'b0}};
            ifu_rem_q       <= 8'd0;
            ifu_len_q       <= 8'd0;
            ifu_size_q      <= 3'b011;
            ifu_burst_q     <= 2'b01;
        end else begin
            if (!ifu_active) begin
                ifu_axi_arready <= 1'b1;
                if (ifu_axi_arvalid && ifu_axi_arready) begin
                    ifu_axi_arready <= 1'b0;
                    ifu_active      <= 1'b1;
                    ifu_id_q        <= ifu_axi_arid;
                    ifu_addr_q      <= ifu_axi_araddr;
                    ifu_rem_q       <= ifu_axi_arlen;
                    ifu_len_q       <= ifu_axi_arlen;
                    ifu_size_q      <= ifu_axi_arsize;
                    ifu_burst_q     <= ifu_axi_arburst;

                    ifu_axi_rvalid  <= 1'b1;
                    ifu_axi_rid     <= ifu_axi_arid;
                    ifu_axi_rdata   <= read_64(ifu_axi_araddr);
                    ifu_axi_rresp   <= 2'b00;
                    ifu_axi_rlast   <= (ifu_axi_arlen == 8'd0);
                end
            end else if (ifu_axi_rvalid && ifu_axi_rready) begin
                if (ifu_rem_q == 8'd0) begin
                    ifu_axi_rvalid  <= 1'b0;
                    ifu_axi_rlast   <= 1'b0;
                    ifu_active      <= 1'b0;
                    ifu_axi_arready <= 1'b1;
                end else begin
                    logic [ADDR_WIDTH-1:0] nxt;
                    nxt = calc_next_addr(ifu_addr_q, ifu_len_q, ifu_size_q, ifu_burst_q);
                    ifu_addr_q    <= nxt;
                    ifu_rem_q     <= ifu_rem_q - 8'd1;
                    ifu_axi_rdata <= read_64(nxt);
                    ifu_axi_rlast <= (ifu_rem_q == 8'd1);
                end
            end
        end
    end

    // -------------------------------------------------------------------------
    // Port B: 32-bit AXI4 Read/Write Channel (Interconnect M00)
    // -------------------------------------------------------------------------
    localparam [1:0] B_WR_IDLE = 2'd0,
                     B_WR_DATA = 2'd1,
                     B_WR_RESP = 2'd2;

    reg [1:0]              b_wr_state;
    reg [SYS_ID_WIDTH-1:0] b_awid_q;
    reg [ADDR_WIDTH-1:0]   b_awaddr_q;
    reg [7:0]              b_awlen_q;
    reg [2:0]              b_awsize_q;
    reg [1:0]              b_awburst_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            b_wr_state    <= B_WR_IDLE;
            s_axi_awready <= 1'b1;
            s_axi_wready  <= 1'b0;
            s_axi_bvalid  <= 1'b0;
            s_axi_bid     <= {SYS_ID_WIDTH{1'b0}};
            s_axi_bresp   <= 2'b00;
            b_awid_q      <= {SYS_ID_WIDTH{1'b0}};
            b_awaddr_q    <= {ADDR_WIDTH{1'b0}};
            b_awlen_q     <= 8'd0;
            b_awsize_q    <= 3'b010;
            b_awburst_q   <= 2'b01;
        end else begin
            case (b_wr_state)
                B_WR_IDLE: begin
                    s_axi_awready <= 1'b1;
                    s_axi_wready  <= 1'b0;
                    s_axi_bvalid  <= 1'b0;
                    if (s_axi_awvalid && s_axi_awready) begin
                        s_axi_awready <= 1'b0;
                        s_axi_wready  <= 1'b1;
                        b_awid_q      <= s_axi_awid;
                        b_awaddr_q    <= s_axi_awaddr;
                        b_awlen_q     <= s_axi_awlen;
                        b_awsize_q    <= s_axi_awsize;
                        b_awburst_q   <= s_axi_awburst;
                        b_wr_state    <= B_WR_DATA;
                    end
                end

                B_WR_DATA: begin
                    if (s_axi_wvalid && s_axi_wready) begin
                        logic [ADDR_WIDTH-1:0] wa;
                        wa = {b_awaddr_q[ADDR_WIDTH-1:2], 2'b00} & ADDR_LSB_MASK;
                        if (s_axi_wstrb[0]) mem[wa + 0] <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) mem[wa + 1] <= s_axi_wdata[15:8];
                        if (s_axi_wstrb[2]) mem[wa + 2] <= s_axi_wdata[23:16];
                        if (s_axi_wstrb[3]) mem[wa + 3] <= s_axi_wdata[31:24];
                        b_awaddr_q <= calc_next_addr(b_awaddr_q, b_awlen_q, b_awsize_q, b_awburst_q);
                        if (s_axi_wlast) begin
                            s_axi_wready <= 1'b0;
                            s_axi_bid    <= b_awid_q;
                            s_axi_bresp  <= 2'b00;
                            s_axi_bvalid <= 1'b1;
                            b_wr_state   <= B_WR_RESP;
                        end
                    end
                end

                B_WR_RESP: begin
                    if (s_axi_bvalid && s_axi_bready) begin
                        s_axi_bvalid  <= 1'b0;
                        s_axi_awready <= 1'b1;
                        b_wr_state    <= B_WR_IDLE;
                    end
                end

                default: b_wr_state <= B_WR_IDLE;
            endcase
        end
    end

    // Port B Read Channel
    reg                    b_rd_active;
    reg [SYS_ID_WIDTH-1:0] b_arid_q;
    reg [ADDR_WIDTH-1:0]   b_araddr_q;
    reg [7:0]              b_arrem_q;
    reg [7:0]              b_arlen_q;
    reg [2:0]              b_arsize_q;
    reg [1:0]              b_arburst_q;

    function automatic [31:0] read_32(input [ADDR_WIDTH-1:0] addr);
        logic [ADDR_WIDTH-1:0] a;
        a = {addr[ADDR_WIDTH-1:2], 2'b00} & ADDR_LSB_MASK;
        read_32 = {mem[a + 3], mem[a + 2], mem[a + 1], mem[a + 0]};
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            b_rd_active   <= 1'b0;
            s_axi_arready <= 1'b1;
            s_axi_rvalid  <= 1'b0;
            s_axi_rid     <= {SYS_ID_WIDTH{1'b0}};
            s_axi_rdata   <= 32'h0;
            s_axi_rresp   <= 2'b00;
            s_axi_rlast   <= 1'b0;
            b_arid_q      <= {SYS_ID_WIDTH{1'b0}};
            b_araddr_q    <= {ADDR_WIDTH{1'b0}};
            b_arrem_q     <= 8'd0;
            b_arlen_q     <= 8'd0;
            b_arsize_q    <= 3'b010;
            b_arburst_q   <= 2'b01;
        end else begin
            if (!b_rd_active) begin
                s_axi_arready <= 1'b1;
                if (s_axi_arvalid && s_axi_arready) begin
                    s_axi_arready <= 1'b0;
                    b_rd_active   <= 1'b1;
                    b_arid_q      <= s_axi_arid;
                    b_araddr_q    <= s_axi_araddr;
                    b_arrem_q     <= s_axi_arlen;
                    b_arlen_q     <= s_axi_arlen;
                    b_arsize_q    <= s_axi_arsize;
                    b_arburst_q   <= s_axi_arburst;

                    s_axi_rvalid  <= 1'b1;
                    s_axi_rid     <= s_axi_arid;
                    s_axi_rdata   <= read_32(s_axi_araddr);
                    s_axi_rresp   <= 2'b00;
                    s_axi_rlast   <= (s_axi_arlen == 8'd0);
                end
            end else if (s_axi_rvalid && s_axi_rready) begin
                if (b_arrem_q == 8'd0) begin
                    s_axi_rvalid  <= 1'b0;
                    s_axi_rlast   <= 1'b0;
                    b_rd_active   <= 1'b0;
                    s_axi_arready <= 1'b1;
                end else begin
                    logic [ADDR_WIDTH-1:0] nxt;
                    nxt = calc_next_addr(b_araddr_q, b_arlen_q, b_arsize_q, b_arburst_q);
                    b_araddr_q  <= nxt;
                    b_arrem_q   <= b_arrem_q - 8'd1;
                    s_axi_rdata <= read_32(nxt);
                    s_axi_rlast <= (b_arrem_q == 8'd1);
                end
            end
        end
    end

endmodule

`timescale 1ns/1ps

// =============================================================================
// Module: smart_controlsoc_top
// Description: RISC-V VeeR EL2 Based Smart Motor Control SoC Top-Level
//
// Integrated Subsystems:
//   - CPU Core        : RISC-V VeeR EL2 (RV32IMC)
//   - IMEM (M00/IFU)  : 64 KB Dual-Port AXI4 Instruction Memory (0x0000_0000)
//   - DMEM (M01)      : 64 KB AXI4 Data Memory (0x1000_0000)
//   - Interconnect    : 2x8 AXI4 Crossbar Interconnect (S00=CPU LSU, S01=Ext Host)
//   - UART (M02)      : AXI4-Lite UART Controller (0x4000_0000)
//   - GPIO (M03)      : AXI4-Lite 32-bit GPIO Controller (0x4000_2000)
//   - Timer (M04)     : AXI4-Lite 64-bit Hardware Timer (0x4000_4000)
//   - SPI (M05)       : AXI4-Lite SPI Master Controller (0x4000_6000)
//   - 7-Seg (M06)     : AXI4-Lite 4-Digit 7-Segment Display (0x4000_8000)
//   - PWM (M07)       : AXI4-Lite 8-bit PWM Generator (0x4000_A000)
// =============================================================================
module smart_controlsoc_top #(
    parameter DATA_WIDTH    = 32,
    parameter ADDR_WIDTH    = 32,
    parameter STRB_WIDTH    = (DATA_WIDTH/8),
    parameter ID_WIDTH      = 12,
    parameter IMEM_BYTES    = 65536,
    parameter DMEM_BYTES    = 65536,
    parameter string INIT_HEX_FILE = "sw/firmware.hex"
)(
    // Global Clock, Reset & CPU Boot Control
    input  wire                  sys_clk,
    input  wire                  sys_rst_n,
    input  wire                  cpu_boot_en_i, // 1: Boot CPU at reset, 0: Hold CPU halted

    // External Host / UVM AXI4 Master Port (Interconnect S01)
    input  wire [ID_WIDTH-1:0]   ext_axi_awid_i,
    input  wire [ADDR_WIDTH-1:0] ext_axi_awaddr_i,
    input  wire [7:0]            ext_axi_awlen_i,
    input  wire [2:0]            ext_axi_awsize_i,
    input  wire [1:0]            ext_axi_awburst_i,
    input  wire                  ext_axi_awvalid_i,
    output wire                  ext_axi_awready_o,
    input  wire [DATA_WIDTH-1:0] ext_axi_wdata_i,
    input  wire [STRB_WIDTH-1:0] ext_axi_wstrb_i,
    input  wire                  ext_axi_wlast_i,
    input  wire                  ext_axi_wvalid_i,
    output wire                  ext_axi_wready_o,
    output wire [ID_WIDTH-1:0]   ext_axi_bid_o,
    output wire [1:0]            ext_axi_bresp_o,
    output wire                  ext_axi_bvalid_o,
    input  wire                  ext_axi_bready_i,
    input  wire [ID_WIDTH-1:0]   ext_axi_arid_i,
    input  wire [ADDR_WIDTH-1:0] ext_axi_araddr_i,
    input  wire [7:0]            ext_axi_arlen_i,
    input  wire [2:0]            ext_axi_arsize_i,
    input  wire [1:0]            ext_axi_arburst_i,
    input  wire                  ext_axi_arvalid_i,
    output wire                  ext_axi_arready_o,
    output wire [ID_WIDTH-1:0]   ext_axi_rid_o,
    output wire [DATA_WIDTH-1:0] ext_axi_rdata_o,
    output wire [1:0]            ext_axi_rresp_o,
    output wire                  ext_axi_rlast_o,
    output wire                  ext_axi_rvalid_o,
    input  wire                  ext_axi_rready_i,

    // UART External Pins
    input  wire                  uart_rx_i,
    output wire                  uart_tx_o,
    output wire                  uart_interrupt_o,

    // SPI External Pins
    output wire                  spi_clk_o,
    output wire                  spi_cs_n_o,
    output wire                  spi_mosi_o,
    input  wire                  spi_miso_i,

    // PWM External Pin
    output wire                  pwm_out_o,

    // GPIO External Pins
    inout  wire [31:0]           gpio_io,
    output wire                  gpio_interrupt_o,

    // Timer External Interrupt Pin
    output wire                  timer_interrupt_o,

    // 7-Segment Display External Pins
    output wire [6:0]            seven_seg_o,
    output wire                  seven_seg_dp_o,
    output wire [3:0]            seven_seg_an_o,

    // CPU Execution Trace & Status Outputs
    output wire                  cpu_trace_valid_o,
    output wire [31:0]           cpu_trace_pc_o,
    output wire [31:0]           cpu_trace_insn_o,
    output wire                  cpu_halt_status_o
);

    // -------------------------------------------------------------------------
    // VeeR EL2 64-bit LSU & IFU AXI Wires
    // -------------------------------------------------------------------------
    localparam integer LSU_TAG_W = `RV_LSU_BUS_TAG;
    localparam integer IFU_TAG_W = `RV_IFU_BUS_TAG;

    wire [LSU_TAG_W-1:0] lsu_axi_awid;
    wire [31:0]          lsu_axi_awaddr;
    wire [7:0]           lsu_axi_awlen;
    wire [2:0]           lsu_axi_awsize;
    wire [1:0]           lsu_axi_awburst;
    wire                 lsu_axi_awlock;
    wire [3:0]           lsu_axi_awcache;
    wire [2:0]           lsu_axi_awprot;
    wire                 lsu_axi_awvalid;
    wire                 lsu_axi_awready;
    wire [63:0]          lsu_axi_wdata;
    wire [7:0]           lsu_axi_wstrb;
    wire                 lsu_axi_wlast;
    wire                 lsu_axi_wvalid;
    wire                 lsu_axi_wready;
    wire [LSU_TAG_W-1:0] lsu_axi_bid;
    wire [1:0]           lsu_axi_bresp;
    wire                 lsu_axi_bvalid;
    wire                 lsu_axi_bready;
    wire [LSU_TAG_W-1:0] lsu_axi_arid;
    wire [31:0]          lsu_axi_araddr;
    wire [7:0]           lsu_axi_arlen;
    wire [2:0]           lsu_axi_arsize;
    wire [1:0]           lsu_axi_arburst;
    wire                 lsu_axi_arlock;
    wire [3:0]           lsu_axi_arcache;
    wire [2:0]           lsu_axi_arprot;
    wire                 lsu_axi_arvalid;
    wire                 lsu_axi_arready;
    wire [LSU_TAG_W-1:0] lsu_axi_rid;
    wire [63:0]          lsu_axi_rdata;
    wire [1:0]           lsu_axi_rresp;
    wire                 lsu_axi_rlast;
    wire                 lsu_axi_rvalid;
    wire                 lsu_axi_rready;

    // IFU 64-bit AXI Wires -> IMEM Port A
    wire [IFU_TAG_W-1:0] ifu_axi_arid;
    wire [31:0]          ifu_axi_araddr;
    wire [7:0]           ifu_axi_arlen;
    wire [2:0]           ifu_axi_arsize;
    wire [1:0]           ifu_axi_arburst;
    wire                 ifu_axi_arvalid;
    wire                 ifu_axi_arready;
    wire [IFU_TAG_W-1:0] ifu_axi_rid;
    wire [63:0]          ifu_axi_rdata;
    wire [1:0]           ifu_axi_rresp;
    wire                 ifu_axi_rlast;
    wire                 ifu_axi_rvalid;
    wire                 ifu_axi_rready;

    // Interconnect S00 (32-bit bridged CPU LSU)
    wire [ID_WIDTH-1:0]   s00_axi_awid;
    wire [ADDR_WIDTH-1:0] s00_axi_awaddr;
    wire [7:0]            s00_axi_awlen;
    wire [2:0]            s00_axi_awsize;
    wire [1:0]            s00_axi_awburst;
    wire                  s00_axi_awlock;
    wire [3:0]            s00_axi_awcache;
    wire [2:0]            s00_axi_awprot;
    wire                  s00_axi_awvalid;
    wire                  s00_axi_awready;
    wire [DATA_WIDTH-1:0] s00_axi_wdata;
    wire [STRB_WIDTH-1:0] s00_axi_wstrb;
    wire                  s00_axi_wlast;
    wire                  s00_axi_wvalid;
    wire                  s00_axi_wready;
    wire [ID_WIDTH-1:0]   s00_axi_bid;
    wire [1:0]            s00_axi_bresp;
    wire                  s00_axi_bvalid;
    wire                  s00_axi_bready;
    wire [ID_WIDTH-1:0]   s00_axi_arid;
    wire [ADDR_WIDTH-1:0] s00_axi_araddr;
    wire [7:0]            s00_axi_arlen;
    wire [2:0]            s00_axi_arsize;
    wire [1:0]            s00_axi_arburst;
    wire                  s00_axi_arlock;
    wire [3:0]            s00_axi_arcache;
    wire [2:0]            s00_axi_arprot;
    wire                  s00_axi_arvalid;
    wire                  s00_axi_arready;
    wire [ID_WIDTH-1:0]   s00_axi_rid;
    wire [DATA_WIDTH-1:0] s00_axi_rdata;
    wire [1:0]            s00_axi_rresp;
    wire                  s00_axi_rlast;
    wire                  s00_axi_rvalid;
    wire                  s00_axi_rready;

    // -------------------------------------------------------------------------
    // Real RISC-V VeeR EL2 Core Instantiation
    // -------------------------------------------------------------------------
    el2_mem_if cpu_mem_export ();
    el2_mem_if cpu_icache_export ();

    wire [ID_WIDTH-1:0] bridge_s_bid;
    wire [ID_WIDTH-1:0] bridge_s_rid;
    assign lsu_axi_bid = bridge_s_bid[LSU_TAG_W-1:0];
    assign lsu_axi_rid = bridge_s_rid[LSU_TAG_W-1:0];

    wire [`RV_PIC_TOTAL_INT:1] pic_ext_ints;
    assign pic_ext_ints = {{(`RV_PIC_TOTAL_INT-3){1'b0}}, timer_interrupt_o, gpio_interrupt_o, uart_interrupt_o};

    el2_veer_wrapper cpu_inst (
        .clk                    (sys_clk),
        .rst_l                  (sys_rst_n),
        .dbg_rst_l              (sys_rst_n),
        .rst_vec                (31'h0000_0000),
        .nmi_int                (1'b0),
        .nmi_vec                (31'h0000_0000),
        .jtag_id                (31'h0000_0001),

        // Instruction Execution Trace
        .trace_rv_i_insn_ip     (cpu_trace_insn_o),
        .trace_rv_i_address_ip  (cpu_trace_pc_o),
        .trace_rv_i_valid_ip    (cpu_trace_valid_o),
        .trace_rv_i_exception_ip(),
        .trace_rv_i_ecause_ip   (),
        .trace_rv_i_interrupt_ip(),
        .trace_rv_i_tval_ip     (),

        // LSU 64-bit AXI4 Master -> 64-to-32 Bridge -> Interconnect S00
        .lsu_axi_awvalid        (lsu_axi_awvalid),
        .lsu_axi_awready        (lsu_axi_awready),
        .lsu_axi_awid           (lsu_axi_awid),
        .lsu_axi_awaddr         (lsu_axi_awaddr),
        .lsu_axi_awregion       (),
        .lsu_axi_awlen          (lsu_axi_awlen),
        .lsu_axi_awsize         (lsu_axi_awsize),
        .lsu_axi_awburst        (lsu_axi_awburst),
        .lsu_axi_awlock         (lsu_axi_awlock),
        .lsu_axi_awcache        (lsu_axi_awcache),
        .lsu_axi_awprot         (lsu_axi_awprot),
        .lsu_axi_awqos          (),

        .lsu_axi_wvalid         (lsu_axi_wvalid),
        .lsu_axi_wready         (lsu_axi_wready),
        .lsu_axi_wdata          (lsu_axi_wdata),
        .lsu_axi_wstrb          (lsu_axi_wstrb),
        .lsu_axi_wlast          (lsu_axi_wlast),

        .lsu_axi_bvalid         (lsu_axi_bvalid),
        .lsu_axi_bready         (lsu_axi_bready),
        .lsu_axi_bresp          (lsu_axi_bresp),
        .lsu_axi_bid            (lsu_axi_bid),

        .lsu_axi_arvalid        (lsu_axi_arvalid),
        .lsu_axi_arready        (lsu_axi_arready),
        .lsu_axi_arid           (lsu_axi_arid),
        .lsu_axi_araddr         (lsu_axi_araddr),
        .lsu_axi_arregion       (),
        .lsu_axi_arlen          (lsu_axi_arlen),
        .lsu_axi_arsize         (lsu_axi_arsize),
        .lsu_axi_arburst        (lsu_axi_arburst),
        .lsu_axi_arlock         (lsu_axi_arlock),
        .lsu_axi_arcache        (lsu_axi_arcache),
        .lsu_axi_arprot         (lsu_axi_arprot),
        .lsu_axi_arqos          (),

        .lsu_axi_rvalid         (lsu_axi_rvalid),
        .lsu_axi_rready         (lsu_axi_rready),
        .lsu_axi_rid            (lsu_axi_rid),
        .lsu_axi_rdata          (lsu_axi_rdata),
        .lsu_axi_rresp          (lsu_axi_rresp),
        .lsu_axi_rlast          (lsu_axi_rlast),

        // IFU 64-bit AXI4 Master -> IMEM Port A
        .ifu_axi_awvalid        (),
        .ifu_axi_awready        (1'b1),
        .ifu_axi_awid           (),
        .ifu_axi_awaddr         (),
        .ifu_axi_awregion       (),
        .ifu_axi_awlen          (),
        .ifu_axi_awsize         (),
        .ifu_axi_awburst        (),
        .ifu_axi_awlock         (),
        .ifu_axi_awcache        (),
        .ifu_axi_awprot         (),
        .ifu_axi_awqos          (),

        .ifu_axi_wvalid         (),
        .ifu_axi_wready         (1'b1),
        .ifu_axi_wdata          (),
        .ifu_axi_wstrb          (),
        .ifu_axi_wlast          (),

        .ifu_axi_bvalid         (1'b0),
        .ifu_axi_bready         (),
        .ifu_axi_bresp          (2'b00),
        .ifu_axi_bid            ({IFU_TAG_W{1'b0}}),

        .ifu_axi_arvalid        (ifu_axi_arvalid),
        .ifu_axi_arready        (ifu_axi_arready),
        .ifu_axi_arid           (ifu_axi_arid),
        .ifu_axi_araddr         (ifu_axi_araddr),
        .ifu_axi_arregion       (),
        .ifu_axi_arlen          (ifu_axi_arlen),
        .ifu_axi_arsize         (ifu_axi_arsize),
        .ifu_axi_arburst        (ifu_axi_arburst),
        .ifu_axi_arlock         (),
        .ifu_axi_arcache        (),
        .ifu_axi_arprot         (),
        .ifu_axi_arqos          (),

        .ifu_axi_rvalid         (ifu_axi_rvalid),
        .ifu_axi_rready         (ifu_axi_rready),
        .ifu_axi_rid            (ifu_axi_rid),
        .ifu_axi_rdata          (ifu_axi_rdata),
        .ifu_axi_rresp          (ifu_axi_rresp),
        .ifu_axi_rlast          (ifu_axi_rlast),

        // System Bus (Debug) AXI Master (unused)
        .sb_axi_awvalid         (),
        .sb_axi_awready         (1'b1),
        .sb_axi_awid            (),
        .sb_axi_awaddr          (),
        .sb_axi_awregion        (),
        .sb_axi_awlen           (),
        .sb_axi_awsize          (),
        .sb_axi_awburst         (),
        .sb_axi_awlock          (),
        .sb_axi_awcache         (),
        .sb_axi_awprot          (),
        .sb_axi_awqos           (),
        .sb_axi_wvalid          (),
        .sb_axi_wready          (1'b1),
        .sb_axi_wdata           (),
        .sb_axi_wstrb           (),
        .sb_axi_wlast           (),
        .sb_axi_bvalid          (1'b0),
        .sb_axi_bready          (),
        .sb_axi_bresp           (2'b00),
        .sb_axi_bid             ({`RV_SB_BUS_TAG{1'b0}}),
        .sb_axi_arvalid         (),
        .sb_axi_arready         (1'b1),
        .sb_axi_arid            (),
        .sb_axi_araddr          (),
        .sb_axi_arregion        (),
        .sb_axi_arlen           (),
        .sb_axi_arsize          (),
        .sb_axi_arburst         (),
        .sb_axi_arlock          (),
        .sb_axi_arcache         (),
        .sb_axi_arprot          (),
        .sb_axi_arqos           (),
        .sb_axi_rvalid          (1'b0),
        .sb_axi_rready          (),
        .sb_axi_rid             ({`RV_SB_BUS_TAG{1'b0}}),
        .sb_axi_rdata           (64'h0),
        .sb_axi_rresp           (2'b00),
        .sb_axi_rlast           (1'b0),

        // Core DMA Slave Port (unused, tied off)
        .dma_axi_awvalid        (1'b0),
        .dma_axi_awready        (),
        .dma_axi_awid           ({`RV_DMA_BUS_TAG{1'b0}}),
        .dma_axi_awaddr         (32'h0),
        .dma_axi_awsize         (3'd0),
        .dma_axi_awprot         (3'd0),
        .dma_axi_awlen          (8'd0),
        .dma_axi_awburst        (2'd0),
        .dma_axi_wvalid         (1'b0),
        .dma_axi_wready         (),
        .dma_axi_wdata          (64'h0),
        .dma_axi_wstrb          (8'h0),
        .dma_axi_wlast          (1'b0),
        .dma_axi_bvalid         (),
        .dma_axi_bready         (1'b1),
        .dma_axi_bresp          (),
        .dma_axi_bid            (),
        .dma_axi_arvalid        (1'b0),
        .dma_axi_arready        (),
        .dma_axi_arid           ({`RV_DMA_BUS_TAG{1'b0}}),
        .dma_axi_araddr         (32'h0),
        .dma_axi_arsize         (3'd0),
        .dma_axi_arprot         (3'd0),
        .dma_axi_arlen          (8'd0),
        .dma_axi_arburst        (2'd0),
        .dma_axi_rvalid         (),
        .dma_axi_rready         (1'b1),
        .dma_axi_rid            (),
        .dma_axi_rdata          (),
        .dma_axi_rresp          (),
        .dma_axi_rlast          (),

        // Clock Ratio Enables & Interrupts
        .lsu_bus_clk_en         (1'b1),
        .ifu_bus_clk_en         (1'b1),
        .dbg_bus_clk_en         (1'b1),
        .dma_bus_clk_en         (1'b1),
        .iccm_ecc_single_error  (),
        .iccm_ecc_double_error  (),
        .dccm_ecc_single_error  (),
        .dccm_ecc_double_error  (),
        .dccm_write_readback_error(),
        .el2_icache_export      (cpu_icache_export.veer_icache_src),
        .timer_int              (timer_interrupt_o),
        .soft_int               (1'b0),
        .extintsrc_req          (pic_ext_ints),
        .dec_tlu_perfcnt0       (),
        .dec_tlu_perfcnt1       (),
        .dec_tlu_perfcnt2       (),
        .dec_tlu_perfcnt3       (),

        // JTAG / DMI / Test Hooks
        .jtag_tck               (1'b0),
        .jtag_tms               (1'b0),
        .jtag_tdi               (1'b0),
        .jtag_trst_n            (sys_rst_n),
        .jtag_tdo               (),
        .jtag_tdoEn             (),
        .core_id                (28'h0),
        .el2_mem_export         (cpu_mem_export.veer_sram_src),

        // MPC Halt / Boot Control
        .mpc_debug_halt_req     (1'b0),
        .mpc_debug_run_req      (1'b0),
        .mpc_reset_run_req      (cpu_boot_en_i),
        .mpc_debug_halt_ack     (),
        .mpc_debug_run_ack      (),
        .debug_brkpt_status     (),
        .i_cpu_halt_req         (1'b0),
        .o_cpu_halt_ack         (),
        .o_cpu_halt_status      (cpu_halt_status_o),
        .o_debug_mode_status    (),
        .i_cpu_run_req          (1'b0),
        .o_cpu_run_ack          (),
        .scan_mode              (1'b0),
        .mbist_mode             (1'b0),
        .dmi_core_enable        (1'b1),
        .dmi_uncore_enable      (1'b0),
        .dmi_uncore_en          (),
        .dmi_uncore_wr_en       (),
        .dmi_uncore_addr        (),
        .dmi_uncore_wdata       (),
        .dmi_uncore_rdata       (32'h0),
        .dmi_active             ()
    );

    // -------------------------------------------------------------------------
    // 64-bit CPU LSU -> 32-bit Interconnect S00 Bridge
    // -------------------------------------------------------------------------
    axi_64to32_bridge #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .ID_WIDTH  (ID_WIDTH)
    ) lsu_bridge_inst (
        .clk           (sys_clk),
        .rst_n         (sys_rst_n),
        .s_axi_awid    ({{(ID_WIDTH-LSU_TAG_W){1'b0}}, lsu_axi_awid}),
        .s_axi_awaddr  (lsu_axi_awaddr),
        .s_axi_awlen   (lsu_axi_awlen),
        .s_axi_awsize  (lsu_axi_awsize),
        .s_axi_awburst (lsu_axi_awburst),
        .s_axi_awlock  (lsu_axi_awlock),
        .s_axi_awcache (lsu_axi_awcache),
        .s_axi_awprot  (lsu_axi_awprot),
        .s_axi_awvalid (lsu_axi_awvalid),
        .s_axi_awready (lsu_axi_awready),
        .s_axi_wdata   (lsu_axi_wdata),
        .s_axi_wstrb   (lsu_axi_wstrb),
        .s_axi_wlast   (lsu_axi_wlast),
        .s_axi_wvalid  (lsu_axi_wvalid),
        .s_axi_wready  (lsu_axi_wready),
        .s_axi_bid     (bridge_s_bid),
        .s_axi_bresp   (lsu_axi_bresp),
        .s_axi_bvalid  (lsu_axi_bvalid),
        .s_axi_bready  (lsu_axi_bready),
        .s_axi_arid    ({{(ID_WIDTH-LSU_TAG_W){1'b0}}, lsu_axi_arid}),
        .s_axi_araddr  (lsu_axi_araddr),
        .s_axi_arlen   (lsu_axi_arlen),
        .s_axi_arsize  (lsu_axi_arsize),
        .s_axi_arburst (lsu_axi_arburst),
        .s_axi_arlock  (lsu_axi_arlock),
        .s_axi_arcache (lsu_axi_arcache),
        .s_axi_arprot  (lsu_axi_arprot),
        .s_axi_arvalid (lsu_axi_arvalid),
        .s_axi_arready (lsu_axi_arready),
        .s_axi_rid     (bridge_s_rid),
        .s_axi_rdata   (lsu_axi_rdata),
        .s_axi_rresp   (lsu_axi_rresp),
        .s_axi_rlast   (lsu_axi_rlast),
        .s_axi_rvalid  (lsu_axi_rvalid),
        .s_axi_rready  (lsu_axi_rready),

        .m_axi_awid    (s00_axi_awid),
        .m_axi_awaddr  (s00_axi_awaddr),
        .m_axi_awlen   (s00_axi_awlen),
        .m_axi_awsize  (s00_axi_awsize),
        .m_axi_awburst (s00_axi_awburst),
        .m_axi_awlock  (s00_axi_awlock),
        .m_axi_awcache (s00_axi_awcache),
        .m_axi_awprot  (s00_axi_awprot),
        .m_axi_awvalid (s00_axi_awvalid),
        .m_axi_awready (s00_axi_awready),
        .m_axi_wdata   (s00_axi_wdata),
        .m_axi_wstrb   (s00_axi_wstrb),
        .m_axi_wlast   (s00_axi_wlast),
        .m_axi_wvalid  (s00_axi_wvalid),
        .m_axi_wready  (s00_axi_wready),
        .m_axi_bid     (s00_axi_bid),
        .m_axi_bresp   (s00_axi_bresp),
        .m_axi_bvalid  (s00_axi_bvalid),
        .m_axi_bready  (s00_axi_bready),
        .m_axi_arid    (s00_axi_arid),
        .m_axi_araddr  (s00_axi_araddr),
        .m_axi_arlen   (s00_axi_arlen),
        .m_axi_arsize  (s00_axi_arsize),
        .m_axi_arburst (s00_axi_arburst),
        .m_axi_arlock  (s00_axi_arlock),
        .m_axi_arcache (s00_axi_arcache),
        .m_axi_arprot  (s00_axi_arprot),
        .m_axi_arvalid (s00_axi_arvalid),
        .m_axi_arready (s00_axi_arready),
        .m_axi_rid     (s00_axi_rid),
        .m_axi_rdata   (s00_axi_rdata),
        .m_axi_rresp   (s00_axi_rresp),
        .m_axi_rlast   (s00_axi_rlast),
        .m_axi_rvalid  (s00_axi_rvalid),
        .m_axi_rready  (s00_axi_rready)
    );

    // -------------------------------------------------------------------------
    // Interconnect Master Wires (M00 - M07)
    // -------------------------------------------------------------------------
    // M00: IMEM (0x0000_0000, 64KB)
    wire [ID_WIDTH-1:0]   m00_axi_awid;    wire [ADDR_WIDTH-1:0] m00_axi_awaddr;
    wire [7:0]            m00_axi_awlen;   wire [2:0]            m00_axi_awsize;
    wire [1:0]            m00_axi_awburst; wire                  m00_axi_awlock;
    wire [3:0]            m00_axi_awcache; wire [2:0]            m00_axi_awprot;
    wire                  m00_axi_awvalid; wire                  m00_axi_awready;
    wire [DATA_WIDTH-1:0] m00_axi_wdata;   wire [STRB_WIDTH-1:0] m00_axi_wstrb;
    wire                  m00_axi_wlast;   wire                  m00_axi_wvalid;
    wire                  m00_axi_wready;  wire [ID_WIDTH-1:0]   m00_axi_bid;
    wire [1:0]            m00_axi_bresp;   wire                  m00_axi_bvalid;
    wire                  m00_axi_bready;  wire [ID_WIDTH-1:0]   m00_axi_arid;
    wire [ADDR_WIDTH-1:0] m00_axi_araddr;  wire [7:0]            m00_axi_arlen;
    wire [2:0]            m00_axi_arsize;  wire [1:0]            m00_axi_arburst;
    wire                  m00_axi_arlock;  wire [3:0]            m00_axi_arcache;
    wire [2:0]            m00_axi_arprot;  wire                  m00_axi_arvalid;
    wire                  m00_axi_arready; wire [ID_WIDTH-1:0]   m00_axi_rid;
    wire [DATA_WIDTH-1:0] m00_axi_rdata;   wire [1:0]            m00_axi_rresp;
    wire                  m00_axi_rlast;   wire                  m00_axi_rvalid;
    wire                  m00_axi_rready;

    // M01: DMEM (0x1000_0000, 64KB)
    wire [ID_WIDTH-1:0]   m01_axi_awid;    wire [ADDR_WIDTH-1:0] m01_axi_awaddr;
    wire [7:0]            m01_axi_awlen;   wire [2:0]            m01_axi_awsize;
    wire [1:0]            m01_axi_awburst; wire                  m01_axi_awlock;
    wire [3:0]            m01_axi_awcache; wire [2:0]            m01_axi_awprot;
    wire                  m01_axi_awvalid; wire                  m01_axi_awready;
    wire [DATA_WIDTH-1:0] m01_axi_wdata;   wire [STRB_WIDTH-1:0] m01_axi_wstrb;
    wire                  m01_axi_wlast;   wire                  m01_axi_wvalid;
    wire                  m01_axi_wready;  wire [ID_WIDTH-1:0]   m01_axi_bid;
    wire [1:0]            m01_axi_bresp;   wire                  m01_axi_bvalid;
    wire                  m01_axi_bready;  wire [ID_WIDTH-1:0]   m01_axi_arid;
    wire [ADDR_WIDTH-1:0] m01_axi_araddr;  wire [7:0]            m01_axi_arlen;
    wire [2:0]            m01_axi_arsize;  wire [1:0]            m01_axi_arburst;
    wire                  m01_axi_arlock;  wire [3:0]            m01_axi_arcache;
    wire [2:0]            m01_axi_arprot;  wire                  m01_axi_arvalid;
    wire                  m01_axi_arready; wire [ID_WIDTH-1:0]   m01_axi_rid;
    wire [DATA_WIDTH-1:0] m01_axi_rdata;   wire [1:0]            m01_axi_rresp;
    wire                  m01_axi_rlast;   wire                  m01_axi_rvalid;
    wire                  m01_axi_rready;

    // M02: UART (0x4000_0000, 4KB)
    wire [ID_WIDTH-1:0]   m02_axi_awid;    wire [ADDR_WIDTH-1:0] m02_axi_awaddr;
    wire [7:0]            m02_axi_awlen;   wire [2:0]            m02_axi_awsize;
    wire [1:0]            m02_axi_awburst; wire                  m02_axi_awlock;
    wire [3:0]            m02_axi_awcache; wire [2:0]            m02_axi_awprot;
    wire                  m02_axi_awvalid; wire                  m02_axi_awready;
    wire [DATA_WIDTH-1:0] m02_axi_wdata;   wire [STRB_WIDTH-1:0] m02_axi_wstrb;
    wire                  m02_axi_wlast;   wire                  m02_axi_wvalid;
    wire                  m02_axi_wready;  wire [ID_WIDTH-1:0]   m02_axi_bid;
    wire [1:0]            m02_axi_bresp;   wire                  m02_axi_bvalid;
    wire                  m02_axi_bready;  wire [ID_WIDTH-1:0]   m02_axi_arid;
    wire [ADDR_WIDTH-1:0] m02_axi_araddr;  wire [7:0]            m02_axi_arlen;
    wire [2:0]            m02_axi_arsize;  wire [1:0]            m02_axi_arburst;
    wire                  m02_axi_arlock;  wire [3:0]            m02_axi_arcache;
    wire [2:0]            m02_axi_arprot;  wire                  m02_axi_arvalid;
    wire                  m02_axi_arready; wire [ID_WIDTH-1:0]   m02_axi_rid;
    wire [DATA_WIDTH-1:0] m02_axi_rdata;   wire [1:0]            m02_axi_rresp;
    wire                  m02_axi_rlast;   wire                  m02_axi_rvalid;
    wire                  m02_axi_rready;

    // M03: GPIO (0x4000_2000, 4KB)
    wire [ID_WIDTH-1:0]   m03_axi_awid;    wire [ADDR_WIDTH-1:0] m03_axi_awaddr;
    wire [7:0]            m03_axi_awlen;   wire [2:0]            m03_axi_awsize;
    wire [1:0]            m03_axi_awburst; wire                  m03_axi_awlock;
    wire [3:0]            m03_axi_awcache; wire [2:0]            m03_axi_awprot;
    wire                  m03_axi_awvalid; wire                  m03_axi_awready;
    wire [DATA_WIDTH-1:0] m03_axi_wdata;   wire [STRB_WIDTH-1:0] m03_axi_wstrb;
    wire                  m03_axi_wlast;   wire                  m03_axi_wvalid;
    wire                  m03_axi_wready;  wire [ID_WIDTH-1:0]   m03_axi_bid;
    wire [1:0]            m03_axi_bresp;   wire                  m03_axi_bvalid;
    wire                  m03_axi_bready;  wire [ID_WIDTH-1:0]   m03_axi_arid;
    wire [ADDR_WIDTH-1:0] m03_axi_araddr;  wire [7:0]            m03_axi_arlen;
    wire [2:0]            m03_axi_arsize;  wire [1:0]            m03_axi_arburst;
    wire                  m03_axi_arlock;  wire [3:0]            m03_axi_arcache;
    wire [2:0]            m03_axi_arprot;  wire                  m03_axi_arvalid;
    wire                  m03_axi_arready; wire [ID_WIDTH-1:0]   m03_axi_rid;
    wire [DATA_WIDTH-1:0] m03_axi_rdata;   wire [1:0]            m03_axi_rresp;
    wire                  m03_axi_rlast;   wire                  m03_axi_rvalid;
    wire                  m03_axi_rready;

    // M04: Timer (0x4000_4000, 4KB)
    wire [ID_WIDTH-1:0]   m04_axi_awid;    wire [ADDR_WIDTH-1:0] m04_axi_awaddr;
    wire [7:0]            m04_axi_awlen;   wire [2:0]            m04_axi_awsize;
    wire [1:0]            m04_axi_awburst; wire                  m04_axi_awlock;
    wire [3:0]            m04_axi_awcache; wire [2:0]            m04_axi_awprot;
    wire                  m04_axi_awvalid; wire                  m04_axi_awready;
    wire [DATA_WIDTH-1:0] m04_axi_wdata;   wire [STRB_WIDTH-1:0] m04_axi_wstrb;
    wire                  m04_axi_wlast;   wire                  m04_axi_wvalid;
    wire                  m04_axi_wready;  wire [ID_WIDTH-1:0]   m04_axi_bid;
    wire [1:0]            m04_axi_bresp;   wire                  m04_axi_bvalid;
    wire                  m04_axi_bready;  wire [ID_WIDTH-1:0]   m04_axi_arid;
    wire [ADDR_WIDTH-1:0] m04_axi_araddr;  wire [7:0]            m04_axi_arlen;
    wire [2:0]            m04_axi_arsize;  wire [1:0]            m04_axi_arburst;
    wire                  m04_axi_arlock;  wire [3:0]            m04_axi_arcache;
    wire [2:0]            m04_axi_arprot;  wire                  m04_axi_arvalid;
    wire                  m04_axi_arready; wire [ID_WIDTH-1:0]   m04_axi_rid;
    wire [DATA_WIDTH-1:0] m04_axi_rdata;   wire [1:0]            m04_axi_rresp;
    wire                  m04_axi_rlast;   wire                  m04_axi_rvalid;
    wire                  m04_axi_rready;

    // M05: SPI (0x4000_6000, 4KB)
    wire [ID_WIDTH-1:0]   m05_axi_awid;    wire [ADDR_WIDTH-1:0] m05_axi_awaddr;
    wire [7:0]            m05_axi_awlen;   wire [2:0]            m05_axi_awsize;
    wire [1:0]            m05_axi_awburst; wire                  m05_axi_awlock;
    wire [3:0]            m05_axi_awcache; wire [2:0]            m05_axi_awprot;
    wire                  m05_axi_awvalid; wire                  m05_axi_awready;
    wire [DATA_WIDTH-1:0] m05_axi_wdata;   wire [STRB_WIDTH-1:0] m05_axi_wstrb;
    wire                  m05_axi_wlast;   wire                  m05_axi_wvalid;
    wire                  m05_axi_wready;  wire [ID_WIDTH-1:0]   m05_axi_bid;
    wire [1:0]            m05_axi_bresp;   wire                  m05_axi_bvalid;
    wire                  m05_axi_bready;  wire [ID_WIDTH-1:0]   m05_axi_arid;
    wire [ADDR_WIDTH-1:0] m05_axi_araddr;  wire [7:0]            m05_axi_arlen;
    wire [2:0]            m05_axi_arsize;  wire [1:0]            m05_axi_arburst;
    wire                  m05_axi_arlock;  wire [3:0]            m05_axi_arcache;
    wire [2:0]            m05_axi_arprot;  wire                  m05_axi_arvalid;
    wire                  m05_axi_arready; wire [ID_WIDTH-1:0]   m05_axi_rid;
    wire [DATA_WIDTH-1:0] m05_axi_rdata;   wire [1:0]            m05_axi_rresp;
    wire                  m05_axi_rlast;   wire                  m05_axi_rvalid;
    wire                  m05_axi_rready;

    // M06: 7-Segment Display (0x4000_8000, 4KB)
    wire [ID_WIDTH-1:0]   m06_axi_awid;    wire [ADDR_WIDTH-1:0] m06_axi_awaddr;
    wire [7:0]            m06_axi_awlen;   wire [2:0]            m06_axi_awsize;
    wire [1:0]            m06_axi_awburst; wire                  m06_axi_awlock;
    wire [3:0]            m06_axi_awcache; wire [2:0]            m06_axi_awprot;
    wire                  m06_axi_awvalid; wire                  m06_axi_awready;
    wire [DATA_WIDTH-1:0] m06_axi_wdata;   wire [STRB_WIDTH-1:0] m06_axi_wstrb;
    wire                  m06_axi_wlast;   wire                  m06_axi_wvalid;
    wire                  m06_axi_wready;  wire [ID_WIDTH-1:0]   m06_axi_bid;
    wire [1:0]            m06_axi_bresp;   wire                  m06_axi_bvalid;
    wire                  m06_axi_bready;  wire [ID_WIDTH-1:0]   m06_axi_arid;
    wire [ADDR_WIDTH-1:0] m06_axi_araddr;  wire [7:0]            m06_axi_arlen;
    wire [2:0]            m06_axi_arsize;  wire [1:0]            m06_axi_arburst;
    wire                  m06_axi_arlock;  wire [3:0]            m06_axi_arcache;
    wire [2:0]            m06_axi_arprot;  wire                  m06_axi_arvalid;
    wire                  m06_axi_arready; wire [ID_WIDTH-1:0]   m06_axi_rid;
    wire [DATA_WIDTH-1:0] m06_axi_rdata;   wire [1:0]            m06_axi_rresp;
    wire                  m06_axi_rlast;   wire                  m06_axi_rvalid;
    wire                  m06_axi_rready;

    // M07: PWM Generator (0x4000_A000, 4KB)
    wire [ID_WIDTH-1:0]   m07_axi_awid;    wire [ADDR_WIDTH-1:0] m07_axi_awaddr;
    wire [7:0]            m07_axi_awlen;   wire [2:0]            m07_axi_awsize;
    wire [1:0]            m07_axi_awburst; wire                  m07_axi_awlock;
    wire [3:0]            m07_axi_awcache; wire [2:0]            m07_axi_awprot;
    wire                  m07_axi_awvalid; wire                  m07_axi_awready;
    wire [DATA_WIDTH-1:0] m07_axi_wdata;   wire [STRB_WIDTH-1:0] m07_axi_wstrb;
    wire                  m07_axi_wlast;   wire                  m07_axi_wvalid;
    wire                  m07_axi_wready;  wire [ID_WIDTH-1:0]   m07_axi_bid;
    wire [1:0]            m07_axi_bresp;   wire                  m07_axi_bvalid;
    wire                  m07_axi_bready;  wire [ID_WIDTH-1:0]   m07_axi_arid;
    wire [ADDR_WIDTH-1:0] m07_axi_araddr;  wire [7:0]            m07_axi_arlen;
    wire [2:0]            m07_axi_arsize;  wire [1:0]            m07_axi_arburst;
    wire                  m07_axi_arlock;  wire [3:0]            m07_axi_arcache;
    wire [2:0]            m07_axi_arprot;  wire                  m07_axi_arvalid;
    wire                  m07_axi_arready; wire [ID_WIDTH-1:0]   m07_axi_rid;
    wire [DATA_WIDTH-1:0] m07_axi_rdata;   wire [1:0]            m07_axi_rresp;
    wire                  m07_axi_rlast;   wire                  m07_axi_rvalid;
    wire                  m07_axi_rready;

    // -------------------------------------------------------------------------
    // 2x8 AXI4 Crossbar Interconnect
    // -------------------------------------------------------------------------
    axi_interconnect_wrap_2x8 #(
        .DATA_WIDTH    (DATA_WIDTH),
        .ADDR_WIDTH    (ADDR_WIDTH),
        .ID_WIDTH      (ID_WIDTH),
        .M00_BASE_ADDR (32'h0000_0000), .M00_ADDR_WIDTH (32'd16), // IMEM (64KB)
        .M01_BASE_ADDR (32'h1000_0000), .M01_ADDR_WIDTH (32'd16), // DMEM (64KB)
        .M02_BASE_ADDR (32'h4000_0000), .M02_ADDR_WIDTH (32'd12), // UART (4KB)
        .M03_BASE_ADDR (32'h4000_2000), .M03_ADDR_WIDTH (32'd12), // GPIO (4KB)
        .M04_BASE_ADDR (32'h4000_4000), .M04_ADDR_WIDTH (32'd12), // Timer (4KB)
        .M05_BASE_ADDR (32'h4000_6000), .M05_ADDR_WIDTH (32'd12), // SPI (4KB)
        .M06_BASE_ADDR (32'h4000_8000), .M06_ADDR_WIDTH (32'd12), // 7-Seg (4KB)
        .M07_BASE_ADDR (32'h4000_A000), .M07_ADDR_WIDTH (32'd12)  // PWM (4KB)
    ) system_interconnect (
        .clk(sys_clk),
        .rst(~sys_rst_n),

        // S00: Bridged VeeR EL2 CPU LSU Master
        .s00_axi_awid    (s00_axi_awid),    .s00_axi_awaddr  (s00_axi_awaddr),
        .s00_axi_awlen   (s00_axi_awlen),   .s00_axi_awsize  (s00_axi_awsize),
        .s00_axi_awburst (s00_axi_awburst), .s00_axi_awlock  (s00_axi_awlock),
        .s00_axi_awcache (s00_axi_awcache), .s00_axi_awprot  (s00_axi_awprot),
        .s00_axi_awqos   (4'h0),            .s00_axi_awuser  (1'b0),
        .s00_axi_awvalid (s00_axi_awvalid), .s00_axi_awready (s00_axi_awready),
        .s00_axi_wdata   (s00_axi_wdata),   .s00_axi_wstrb   (s00_axi_wstrb),
        .s00_axi_wlast   (s00_axi_wlast),   .s00_axi_wuser   (1'b0),
        .s00_axi_wvalid  (s00_axi_wvalid),  .s00_axi_wready  (s00_axi_wready),
        .s00_axi_bid     (s00_axi_bid),     .s00_axi_bresp   (s00_axi_bresp),
        .s00_axi_buser   (),                .s00_axi_bvalid  (s00_axi_bvalid),
        .s00_axi_bready  (s00_axi_bready),
        .s00_axi_arid    (s00_axi_arid),    .s00_axi_araddr  (s00_axi_araddr),
        .s00_axi_arlen   (s00_axi_arlen),   .s00_axi_arsize  (s00_axi_arsize),
        .s00_axi_arburst (s00_axi_arburst), .s00_axi_arlock  (s00_axi_arlock),
        .s00_axi_arcache (s00_axi_arcache), .s00_axi_arprot  (s00_axi_arprot),
        .s00_axi_arqos   (4'h0),            .s00_axi_aruser  (1'b0),
        .s00_axi_arvalid (s00_axi_arvalid), .s00_axi_arready (s00_axi_arready),
        .s00_axi_rid     (s00_axi_rid),     .s00_axi_rdata   (s00_axi_rdata),
        .s00_axi_rresp   (s00_axi_rresp),   .s00_axi_rlast   (s00_axi_rlast),
        .s00_axi_ruser   (),                .s00_axi_rvalid  (s00_axi_rvalid),
        .s00_axi_rready  (s00_axi_rready),

        // S01: External Host / UVM Test AXI Master
        .s01_axi_awid    (ext_axi_awid_i),    .s01_axi_awaddr  (ext_axi_awaddr_i),
        .s01_axi_awlen   (ext_axi_awlen_i),   .s01_axi_awsize  (ext_axi_awsize_i),
        .s01_axi_awburst (ext_axi_awburst_i), .s01_axi_awlock  (1'b0),
        .s01_axi_awcache (4'h0),              .s01_axi_awprot  (3'b000),
        .s01_axi_awqos   (4'h0),              .s01_axi_awuser  (1'b0),
        .s01_axi_awvalid (ext_axi_awvalid_i), .s01_axi_awready (ext_axi_awready_o),
        .s01_axi_wdata   (ext_axi_wdata_i),   .s01_axi_wstrb   (ext_axi_wstrb_i),
        .s01_axi_wlast   (ext_axi_wlast_i),   .s01_axi_wuser   (1'b0),
        .s01_axi_wvalid  (ext_axi_wvalid_i),  .s01_axi_wready  (ext_axi_wready_o),
        .s01_axi_bid     (ext_axi_bid_o),     .s01_axi_bresp   (ext_axi_bresp_o),
        .s01_axi_buser   (),                  .s01_axi_bvalid  (ext_axi_bvalid_o),
        .s01_axi_bready  (ext_axi_bready_i),
        .s01_axi_arid    (ext_axi_arid_i),    .s01_axi_araddr  (ext_axi_araddr_i),
        .s01_axi_arlen   (ext_axi_arlen_i),   .s01_axi_arsize  (ext_axi_arsize_i),
        .s01_axi_arburst (ext_axi_arburst_i), .s01_axi_arlock  (1'b0),
        .s01_axi_arcache (4'h0),              .s01_axi_arprot  (3'b000),
        .s01_axi_arqos   (4'h0),              .s01_axi_aruser  (1'b0),
        .s01_axi_arvalid (ext_axi_arvalid_i), .s01_axi_arready (ext_axi_arready_o),
        .s01_axi_rid     (ext_axi_rid_o),     .s01_axi_rdata   (ext_axi_rdata_o),
        .s01_axi_rresp   (ext_axi_rresp_o),   .s01_axi_rlast   (ext_axi_rlast_o),
        .s01_axi_ruser   (),                  .s01_axi_rvalid  (ext_axi_rvalid_o),
        .s01_axi_rready  (ext_axi_rready_i),

        // M00: IMEM
        .m00_axi_awid(m00_axi_awid), .m00_axi_awaddr(m00_axi_awaddr), .m00_axi_awlen(m00_axi_awlen),
        .m00_axi_awsize(m00_axi_awsize), .m00_axi_awburst(m00_axi_awburst), .m00_axi_awlock(m00_axi_awlock),
        .m00_axi_awcache(m00_axi_awcache), .m00_axi_awprot(m00_axi_awprot), .m00_axi_awqos(), .m00_axi_awregion(),
        .m00_axi_awuser(), .m00_axi_awvalid(m00_axi_awvalid), .m00_axi_awready(m00_axi_awready),
        .m00_axi_wdata(m00_axi_wdata), .m00_axi_wstrb(m00_axi_wstrb), .m00_axi_wlast(m00_axi_wlast),
        .m00_axi_wuser(), .m00_axi_wvalid(m00_axi_wvalid), .m00_axi_wready(m00_axi_wready),
        .m00_axi_bid(m00_axi_bid), .m00_axi_bresp(m00_axi_bresp), .m00_axi_buser(1'b0),
        .m00_axi_bvalid(m00_axi_bvalid), .m00_axi_bready(m00_axi_bready),
        .m00_axi_arid(m00_axi_arid), .m00_axi_araddr(m00_axi_araddr), .m00_axi_arlen(m00_axi_arlen),
        .m00_axi_arsize(m00_axi_arsize), .m00_axi_arburst(m00_axi_arburst), .m00_axi_arlock(m00_axi_arlock),
        .m00_axi_arcache(m00_axi_arcache), .m00_axi_arprot(m00_axi_arprot), .m00_axi_arqos(), .m00_axi_arregion(),
        .m00_axi_aruser(), .m00_axi_arvalid(m00_axi_arvalid), .m00_axi_arready(m00_axi_arready),
        .m00_axi_rid(m00_axi_rid), .m00_axi_rdata(m00_axi_rdata), .m00_axi_rresp(m00_axi_rresp),
        .m00_axi_rlast(m00_axi_rlast), .m00_axi_ruser(1'b0), .m00_axi_rvalid(m00_axi_rvalid), .m00_axi_rready(m00_axi_rready),

        // M01: DMEM
        .m01_axi_awid(m01_axi_awid), .m01_axi_awaddr(m01_axi_awaddr), .m01_axi_awlen(m01_axi_awlen),
        .m01_axi_awsize(m01_axi_awsize), .m01_axi_awburst(m01_axi_awburst), .m01_axi_awlock(m01_axi_awlock),
        .m01_axi_awcache(m01_axi_awcache), .m01_axi_awprot(m01_axi_awprot), .m01_axi_awqos(), .m01_axi_awregion(),
        .m01_axi_awuser(), .m01_axi_awvalid(m01_axi_awvalid), .m01_axi_awready(m01_axi_awready),
        .m01_axi_wdata(m01_axi_wdata), .m01_axi_wstrb(m01_axi_wstrb), .m01_axi_wlast(m01_axi_wlast),
        .m01_axi_wuser(), .m01_axi_wvalid(m01_axi_wvalid), .m01_axi_wready(m01_axi_wready),
        .m01_axi_bid(m01_axi_bid), .m01_axi_bresp(m01_axi_bresp), .m01_axi_buser(1'b0),
        .m01_axi_bvalid(m01_axi_bvalid), .m01_axi_bready(m01_axi_bready),
        .m01_axi_arid(m01_axi_arid), .m01_axi_araddr(m01_axi_araddr), .m01_axi_arlen(m01_axi_arlen),
        .m01_axi_arsize(m01_axi_arsize), .m01_axi_arburst(m01_axi_arburst), .m01_axi_arlock(m01_axi_arlock),
        .m01_axi_arcache(m01_axi_arcache), .m01_axi_arprot(m01_axi_arprot), .m01_axi_arqos(), .m01_axi_arregion(),
        .m01_axi_aruser(), .m01_axi_arvalid(m01_axi_arvalid), .m01_axi_arready(m01_axi_arready),
        .m01_axi_rid(m01_axi_rid), .m01_axi_rdata(m01_axi_rdata), .m01_axi_rresp(m01_axi_rresp),
        .m01_axi_rlast(m01_axi_rlast), .m01_axi_ruser(1'b0), .m01_axi_rvalid(m01_axi_rvalid), .m01_axi_rready(m01_axi_rready),

        // M02: UART
        .m02_axi_awid(m02_axi_awid), .m02_axi_awaddr(m02_axi_awaddr), .m02_axi_awlen(m02_axi_awlen),
        .m02_axi_awsize(m02_axi_awsize), .m02_axi_awburst(m02_axi_awburst), .m02_axi_awlock(m02_axi_awlock),
        .m02_axi_awcache(m02_axi_awcache), .m02_axi_awprot(m02_axi_awprot), .m02_axi_awqos(), .m02_axi_awregion(),
        .m02_axi_awuser(), .m02_axi_awvalid(m02_axi_awvalid), .m02_axi_awready(m02_axi_awready),
        .m02_axi_wdata(m02_axi_wdata), .m02_axi_wstrb(m02_axi_wstrb), .m02_axi_wlast(m02_axi_wlast),
        .m02_axi_wuser(), .m02_axi_wvalid(m02_axi_wvalid), .m02_axi_wready(m02_axi_wready),
        .m02_axi_bid(m02_axi_bid), .m02_axi_bresp(m02_axi_bresp), .m02_axi_buser(1'b0),
        .m02_axi_bvalid(m02_axi_bvalid), .m02_axi_bready(m02_axi_bready),
        .m02_axi_arid(m02_axi_arid), .m02_axi_araddr(m02_axi_araddr), .m02_axi_arlen(m02_axi_arlen),
        .m02_axi_arsize(m02_axi_arsize), .m02_axi_arburst(m02_axi_arburst), .m02_axi_arlock(m02_axi_arlock),
        .m02_axi_arcache(m02_axi_arcache), .m02_axi_arprot(m02_axi_arprot), .m02_axi_arqos(), .m02_axi_arregion(),
        .m02_axi_aruser(), .m02_axi_arvalid(m02_axi_arvalid), .m02_axi_arready(m02_axi_arready),
        .m02_axi_rid(m02_axi_rid), .m02_axi_rdata(m02_axi_rdata), .m02_axi_rresp(m02_axi_rresp),
        .m02_axi_rlast(m02_axi_rlast), .m02_axi_ruser(1'b0), .m02_axi_rvalid(m02_axi_rvalid), .m02_axi_rready(m02_axi_rready),

        // M03: GPIO
        .m03_axi_awid(m03_axi_awid), .m03_axi_awaddr(m03_axi_awaddr), .m03_axi_awlen(m03_axi_awlen),
        .m03_axi_awsize(m03_axi_awsize), .m03_axi_awburst(m03_axi_awburst), .m03_axi_awlock(m03_axi_awlock),
        .m03_axi_awcache(m03_axi_awcache), .m03_axi_awprot(m03_axi_awprot), .m03_axi_awqos(), .m03_axi_awregion(),
        .m03_axi_awuser(), .m03_axi_awvalid(m03_axi_awvalid), .m03_axi_awready(m03_axi_awready),
        .m03_axi_wdata(m03_axi_wdata), .m03_axi_wstrb(m03_axi_wstrb), .m03_axi_wlast(m03_axi_wlast),
        .m03_axi_wuser(), .m03_axi_wvalid(m03_axi_wvalid), .m03_axi_wready(m03_axi_wready),
        .m03_axi_bid(m03_axi_bid), .m03_axi_bresp(m03_axi_bresp), .m03_axi_buser(1'b0),
        .m03_axi_bvalid(m03_axi_bvalid), .m03_axi_bready(m03_axi_bready),
        .m03_axi_arid(m03_axi_arid), .m03_axi_araddr(m03_axi_araddr), .m03_axi_arlen(m03_axi_arlen),
        .m03_axi_arsize(m03_axi_arsize), .m03_axi_arburst(m03_axi_arburst), .m03_axi_arlock(m03_axi_arlock),
        .m03_axi_arcache(m03_axi_arcache), .m03_axi_arprot(m03_axi_arprot), .m03_axi_arqos(), .m03_axi_arregion(),
        .m03_axi_aruser(), .m03_axi_arvalid(m03_axi_arvalid), .m03_axi_arready(m03_axi_arready),
        .m03_axi_rid(m03_axi_rid), .m03_axi_rdata(m03_axi_rdata), .m03_axi_rresp(m03_axi_rresp),
        .m03_axi_rlast(m03_axi_rlast), .m03_axi_ruser(1'b0), .m03_axi_rvalid(m03_axi_rvalid), .m03_axi_rready(m03_axi_rready),

        // M04: Timer
        .m04_axi_awid(m04_axi_awid), .m04_axi_awaddr(m04_axi_awaddr), .m04_axi_awlen(m04_axi_awlen),
        .m04_axi_awsize(m04_axi_awsize), .m04_axi_awburst(m04_axi_awburst), .m04_axi_awlock(m04_axi_awlock),
        .m04_axi_awcache(m04_axi_awcache), .m04_axi_awprot(m04_axi_awprot), .m04_axi_awqos(), .m04_axi_awregion(),
        .m04_axi_awuser(), .m04_axi_awvalid(m04_axi_awvalid), .m04_axi_awready(m04_axi_awready),
        .m04_axi_wdata(m04_axi_wdata), .m04_axi_wstrb(m04_axi_wstrb), .m04_axi_wlast(m04_axi_wlast),
        .m04_axi_wuser(), .m04_axi_wvalid(m04_axi_wvalid), .m04_axi_wready(m04_axi_wready),
        .m04_axi_bid(m04_axi_bid), .m04_axi_bresp(m04_axi_bresp), .m04_axi_buser(1'b0),
        .m04_axi_bvalid(m04_axi_bvalid), .m04_axi_bready(m04_axi_bready),
        .m04_axi_arid(m04_axi_arid), .m04_axi_araddr(m04_axi_araddr), .m04_axi_arlen(m04_axi_arlen),
        .m04_axi_arsize(m04_axi_arsize), .m04_axi_arburst(m04_axi_arburst), .m04_axi_arlock(m04_axi_arlock),
        .m04_axi_arcache(m04_axi_arcache), .m04_axi_arprot(m04_axi_arprot), .m04_axi_arqos(), .m04_axi_arregion(),
        .m04_axi_aruser(), .m04_axi_arvalid(m04_axi_arvalid), .m04_axi_arready(m04_axi_arready),
        .m04_axi_rid(m04_axi_rid), .m04_axi_rdata(m04_axi_rdata), .m04_axi_rresp(m04_axi_rresp),
        .m04_axi_rlast(m04_axi_rlast), .m04_axi_ruser(1'b0), .m04_axi_rvalid(m04_axi_rvalid), .m04_axi_rready(m04_axi_rready),

        // M05: SPI
        .m05_axi_awid(m05_axi_awid), .m05_axi_awaddr(m05_axi_awaddr), .m05_axi_awlen(m05_axi_awlen),
        .m05_axi_awsize(m05_axi_awsize), .m05_axi_awburst(m05_axi_awburst), .m05_axi_awlock(m05_axi_awlock),
        .m05_axi_awcache(m05_axi_awcache), .m05_axi_awprot(m05_axi_awprot), .m05_axi_awqos(), .m05_axi_awregion(),
        .m05_axi_awuser(), .m05_axi_awvalid(m05_axi_awvalid), .m05_axi_awready(m05_axi_awready),
        .m05_axi_wdata(m05_axi_wdata), .m05_axi_wstrb(m05_axi_wstrb), .m05_axi_wlast(m05_axi_wlast),
        .m05_axi_wuser(), .m05_axi_wvalid(m05_axi_wvalid), .m05_axi_wready(m05_axi_wready),
        .m05_axi_bid(m05_axi_bid), .m05_axi_bresp(m05_axi_bresp), .m05_axi_buser(1'b0),
        .m05_axi_bvalid(m05_axi_bvalid), .m05_axi_bready(m05_axi_bready),
        .m05_axi_arid(m05_axi_arid), .m05_axi_araddr(m05_axi_araddr), .m05_axi_arlen(m05_axi_arlen),
        .m05_axi_arsize(m05_axi_arsize), .m05_axi_arburst(m05_axi_arburst), .m05_axi_arlock(m05_axi_arlock),
        .m05_axi_arcache(m05_axi_arcache), .m05_axi_arprot(m05_axi_arprot), .m05_axi_arqos(), .m05_axi_arregion(),
        .m05_axi_aruser(), .m05_axi_arvalid(m05_axi_arvalid), .m05_axi_arready(m05_axi_arready),
        .m05_axi_rid(m05_axi_rid), .m05_axi_rdata(m05_axi_rdata), .m05_axi_rresp(m05_axi_rresp),
        .m05_axi_rlast(m05_axi_rlast), .m05_axi_ruser(1'b0), .m05_axi_rvalid(m05_axi_rvalid), .m05_axi_rready(m05_axi_rready),

        // M06: 7-Segment Display
        .m06_axi_awid(m06_axi_awid), .m06_axi_awaddr(m06_axi_awaddr), .m06_axi_awlen(m06_axi_awlen),
        .m06_axi_awsize(m06_axi_awsize), .m06_axi_awburst(m06_axi_awburst), .m06_axi_awlock(m06_axi_awlock),
        .m06_axi_awcache(m06_axi_awcache), .m06_axi_awprot(m06_axi_awprot), .m06_axi_awqos(), .m06_axi_awregion(),
        .m06_axi_awuser(), .m06_axi_awvalid(m06_axi_awvalid), .m06_axi_awready(m06_axi_awready),
        .m06_axi_wdata(m06_axi_wdata), .m06_axi_wstrb(m06_axi_wstrb), .m06_axi_wlast(m06_axi_wlast),
        .m06_axi_wuser(), .m06_axi_wvalid(m06_axi_wvalid), .m06_axi_wready(m06_axi_wready),
        .m06_axi_bid(m06_axi_bid), .m06_axi_bresp(m06_axi_bresp), .m06_axi_buser(1'b0),
        .m06_axi_bvalid(m06_axi_bvalid), .m06_axi_bready(m06_axi_bready),
        .m06_axi_arid(m06_axi_arid), .m06_axi_araddr(m06_axi_araddr), .m06_axi_arlen(m06_axi_arlen),
        .m06_axi_arsize(m06_axi_arsize), .m06_axi_arburst(m06_axi_arburst), .m06_axi_arlock(m06_axi_arlock),
        .m06_axi_arcache(m06_axi_arcache), .m06_axi_arprot(m06_axi_arprot), .m06_axi_arqos(), .m06_axi_arregion(),
        .m06_axi_aruser(), .m06_axi_arvalid(m06_axi_arvalid), .m06_axi_arready(m06_axi_arready),
        .m06_axi_rid(m06_axi_rid), .m06_axi_rdata(m06_axi_rdata), .m06_axi_rresp(m06_axi_rresp),
        .m06_axi_rlast(m06_axi_rlast), .m06_axi_ruser(1'b0), .m06_axi_rvalid(m06_axi_rvalid), .m06_axi_rready(m06_axi_rready),

        // M07: PWM Generator
        .m07_axi_awid(m07_axi_awid), .m07_axi_awaddr(m07_axi_awaddr), .m07_axi_awlen(m07_axi_awlen),
        .m07_axi_awsize(m07_axi_awsize), .m07_axi_awburst(m07_axi_awburst), .m07_axi_awlock(m07_axi_awlock),
        .m07_axi_awcache(m07_axi_awcache), .m07_axi_awprot(m07_axi_awprot), .m07_axi_awqos(), .m07_axi_awregion(),
        .m07_axi_awuser(), .m07_axi_awvalid(m07_axi_awvalid), .m07_axi_awready(m07_axi_awready),
        .m07_axi_wdata(m07_axi_wdata), .m07_axi_wstrb(m07_axi_wstrb), .m07_axi_wlast(m07_axi_wlast),
        .m07_axi_wuser(), .m07_axi_wvalid(m07_axi_wvalid), .m07_axi_wready(m07_axi_wready),
        .m07_axi_bid(m07_axi_bid), .m07_axi_bresp(m07_axi_bresp), .m07_axi_buser(1'b0),
        .m07_axi_bvalid(m07_axi_bvalid), .m07_axi_bready(m07_axi_bready),
        .m07_axi_arid(m07_axi_arid), .m07_axi_araddr(m07_axi_araddr), .m07_axi_arlen(m07_axi_arlen),
        .m07_axi_arsize(m07_axi_arsize), .m07_axi_arburst(m07_axi_arburst), .m07_axi_arlock(m07_axi_arlock),
        .m07_axi_arcache(m07_axi_arcache), .m07_axi_arprot(m07_axi_arprot), .m07_axi_arqos(), .m07_axi_arregion(),
        .m07_axi_aruser(), .m07_axi_arvalid(m07_axi_arvalid), .m07_axi_arready(m07_axi_arready),
        .m07_axi_rid(m07_axi_rid), .m07_axi_rdata(m07_axi_rdata), .m07_axi_rresp(m07_axi_rresp),
        .m07_axi_rlast(m07_axi_rlast), .m07_axi_ruser(1'b0), .m07_axi_rvalid(m07_axi_rvalid), .m07_axi_rready(m07_axi_rready)
    );

    // -------------------------------------------------------------------------
    // M00 / IFU: Instruction Memory (IMEM: 0x0000_0000 - 0x0000_FFFF)
    // -------------------------------------------------------------------------
    axi_imem #(
        .MEM_BYTES    (IMEM_BYTES),
        .IFU_ID_WIDTH (IFU_TAG_W),
        .SYS_ID_WIDTH (ID_WIDTH),
        .ADDR_WIDTH   (ADDR_WIDTH),
        .INIT_HEX_FILE(INIT_HEX_FILE)
    ) imem_ip_inst (
        .clk             (sys_clk),
        .rst_n           (sys_rst_n),
        // Port A: 64-bit IFU
        .ifu_axi_arid    (ifu_axi_arid),
        .ifu_axi_araddr  (ifu_axi_araddr),
        .ifu_axi_arlen   (ifu_axi_arlen),
        .ifu_axi_arsize  (ifu_axi_arsize),
        .ifu_axi_arburst (ifu_axi_arburst),
        .ifu_axi_arvalid (ifu_axi_arvalid),
        .ifu_axi_arready (ifu_axi_arready),
        .ifu_axi_rid     (ifu_axi_rid),
        .ifu_axi_rdata   (ifu_axi_rdata),
        .ifu_axi_rresp   (ifu_axi_rresp),
        .ifu_axi_rlast   (ifu_axi_rlast),
        .ifu_axi_rvalid  (ifu_axi_rvalid),
        .ifu_axi_rready  (ifu_axi_rready),
        // Port B: 32-bit Interconnect M00
        .s_axi_awid      (m00_axi_awid),
        .s_axi_awaddr    (m00_axi_awaddr),
        .s_axi_awlen     (m00_axi_awlen),
        .s_axi_awsize    (m00_axi_awsize),
        .s_axi_awburst   (m00_axi_awburst),
        .s_axi_awvalid   (m00_axi_awvalid),
        .s_axi_awready   (m00_axi_awready),
        .s_axi_wdata     (m00_axi_wdata),
        .s_axi_wstrb     (m00_axi_wstrb),
        .s_axi_wlast     (m00_axi_wlast),
        .s_axi_wvalid    (m00_axi_wvalid),
        .s_axi_wready    (m00_axi_wready),
        .s_axi_bid       (m00_axi_bid),
        .s_axi_bresp     (m00_axi_bresp),
        .s_axi_bvalid    (m00_axi_bvalid),
        .s_axi_bready    (m00_axi_bready),
        .s_axi_arid      (m00_axi_arid),
        .s_axi_araddr    (m00_axi_araddr),
        .s_axi_arlen     (m00_axi_arlen),
        .s_axi_arsize    (m00_axi_arsize),
        .s_axi_arburst   (m00_axi_arburst),
        .s_axi_arvalid   (m00_axi_arvalid),
        .s_axi_arready   (m00_axi_arready),
        .s_axi_rid       (m00_axi_rid),
        .s_axi_rdata     (m00_axi_rdata),
        .s_axi_rresp     (m00_axi_rresp),
        .s_axi_rlast     (m00_axi_rlast),
        .s_axi_rvalid    (m00_axi_rvalid),
        .s_axi_rready    (m00_axi_rready)
    );

    // -------------------------------------------------------------------------
    // M01: Data Memory (DMEM: 0x1000_0000 - 0x1000_FFFF)
    // -------------------------------------------------------------------------
    axi_dmem #(
        .MEM_BYTES (DMEM_BYTES),
        .ID_WIDTH  (ID_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dmem_ip_inst (
        .clk           (sys_clk),
        .rst_n         (sys_rst_n),
        .s_axi_awid    (m01_axi_awid),
        .s_axi_awaddr  (m01_axi_awaddr),
        .s_axi_awlen   (m01_axi_awlen),
        .s_axi_awsize  (m01_axi_awsize),
        .s_axi_awburst (m01_axi_awburst),
        .s_axi_awvalid (m01_axi_awvalid),
        .s_axi_awready (m01_axi_awready),
        .s_axi_wdata   (m01_axi_wdata),
        .s_axi_wstrb   (m01_axi_wstrb),
        .s_axi_wlast   (m01_axi_wlast),
        .s_axi_wvalid  (m01_axi_wvalid),
        .s_axi_wready  (m01_axi_wready),
        .s_axi_bid     (m01_axi_bid),
        .s_axi_bresp   (m01_axi_bresp),
        .s_axi_bvalid  (m01_axi_bvalid),
        .s_axi_bready  (m01_axi_bready),
        .s_axi_arid    (m01_axi_arid),
        .s_axi_araddr  (m01_axi_araddr),
        .s_axi_arlen   (m01_axi_arlen),
        .s_axi_arsize  (m01_axi_arsize),
        .s_axi_arburst (m01_axi_arburst),
        .s_axi_arvalid (m01_axi_arvalid),
        .s_axi_arready (m01_axi_arready),
        .s_axi_rid     (m01_axi_rid),
        .s_axi_rdata   (m01_axi_rdata),
        .s_axi_rresp   (m01_axi_rresp),
        .s_axi_rlast   (m01_axi_rlast),
        .s_axi_rvalid  (m01_axi_rvalid),
        .s_axi_rready  (m01_axi_rready)
    );

    // -------------------------------------------------------------------------
    // M02: UART IP (0x4000_0000)
    // -------------------------------------------------------------------------
    axi_uart_top uart_ip_inst (
        .fixed_clk_i      (sys_clk),
        .axi_aclk_i       (sys_clk),
        .axi_aresetn_i    (sys_rst_n),
        .axi_arid_i       (m02_axi_arid),
        .axi_araddr_i     (m02_axi_araddr[4:0]),
        .axi_arvalid_i    (m02_axi_arvalid),
        .axi_arready_o    (m02_axi_arready),
        .axi_rid_o        (m02_axi_rid),
        .axi_rdata_o      (m02_axi_rdata),
        .axi_rresp_o      (m02_axi_rresp),
        .axi_rvalid_o     (m02_axi_rvalid),
        .axi_rready_i     (m02_axi_rready),
        .axi_awid_i       (m02_axi_awid),
        .axi_awaddr_i     (m02_axi_awaddr[4:0]),
        .axi_awvalid_i    (m02_axi_awvalid),
        .axi_awready_o    (m02_axi_awready),
        .axi_wdata_i      (m02_axi_wdata),
        .axi_wstrb_i      (m02_axi_wstrb),
        .axi_wvalid_i     (m02_axi_wvalid),
        .axi_wready_o     (m02_axi_wready),
        .axi_bid_o        (m02_axi_bid),
        .axi_bresp_o      (m02_axi_bresp),
        .axi_bvalid_o     (m02_axi_bvalid),
        .axi_bready_i     (m02_axi_bready),
        .read_interrupt_o (uart_interrupt_o),
        .uart_rx_i        (uart_rx_i),
        .uart_tx_o        (uart_tx_o)
    );
    assign m02_axi_rlast = 1'b1;

    // -------------------------------------------------------------------------
    // M03: GPIO Controller IP (0x4000_2000)
    // -------------------------------------------------------------------------
    axi_gpio_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .STRB_WIDTH(STRB_WIDTH),
        .ID_WIDTH  (ID_WIDTH)
    ) gpio_ip_inst (
        .axi_aclk    (sys_clk),
        .axi_aresetn (sys_rst_n),
        .axi_awid    (m03_axi_awid),
        .axi_awaddr  (m03_axi_awaddr),
        .axi_awvalid (m03_axi_awvalid),
        .axi_awready (m03_axi_awready),
        .axi_wdata   (m03_axi_wdata),
        .axi_wstrb   (m03_axi_wstrb),
        .axi_wvalid  (m03_axi_wvalid),
        .axi_wready  (m03_axi_wready),
        .axi_bid     (m03_axi_bid),
        .axi_bresp   (m03_axi_bresp),
        .axi_bvalid  (m03_axi_bvalid),
        .axi_bready  (m03_axi_bready),
        .axi_arid    (m03_axi_arid),
        .axi_araddr  (m03_axi_araddr),
        .axi_arvalid (m03_axi_arvalid),
        .axi_arready (m03_axi_arready),
        .axi_rid     (m03_axi_rid),
        .axi_rdata   (m03_axi_rdata),
        .axi_rresp   (m03_axi_rresp),
        .axi_rvalid  (m03_axi_rvalid),
        .axi_rready  (m03_axi_rready),
        .gpio_io     (gpio_io),
        .gpio_irq_o  (gpio_interrupt_o)
    );
    assign m03_axi_rlast = 1'b1;

    // -------------------------------------------------------------------------
    // M04: Hardware 64-bit Timer IP (0x4000_4000)
    // -------------------------------------------------------------------------
    axi_timer_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .STRB_WIDTH(STRB_WIDTH),
        .ID_WIDTH  (ID_WIDTH)
    ) timer_ip_inst (
        .axi_aclk    (sys_clk),
        .axi_aresetn (sys_rst_n),
        .axi_awid    (m04_axi_awid),
        .axi_awaddr  (m04_axi_awaddr),
        .axi_awvalid (m04_axi_awvalid),
        .axi_awready (m04_axi_awready),
        .axi_wdata   (m04_axi_wdata),
        .axi_wstrb   (m04_axi_wstrb),
        .axi_wvalid  (m04_axi_wvalid),
        .axi_wready  (m04_axi_wready),
        .axi_bid     (m04_axi_bid),
        .axi_bresp   (m04_axi_bresp),
        .axi_bvalid  (m04_axi_bvalid),
        .axi_bready  (m04_axi_bready),
        .axi_arid    (m04_axi_arid),
        .axi_araddr  (m04_axi_araddr),
        .axi_arvalid (m04_axi_arvalid),
        .axi_arready (m04_axi_arready),
        .axi_rid     (m04_axi_rid),
        .axi_rdata   (m04_axi_rdata),
        .axi_rresp   (m04_axi_rresp),
        .axi_rvalid  (m04_axi_rvalid),
        .axi_rready  (m04_axi_rready),
        .timer_irq_o (timer_interrupt_o)
    );
    assign m04_axi_rlast = 1'b1;

    // -------------------------------------------------------------------------
    // M05: SPI Master Controller IP (0x4000_6000)
    // -------------------------------------------------------------------------
    axi_spi_top spi_ip_inst (
        .fixed_clk_i   (sys_clk),
        .axi_aclk_i    (sys_clk),
        .axi_aresetn_i (sys_rst_n),
        .axi_arid_i    (m05_axi_arid),
        .axi_araddr_i  (m05_axi_araddr[6:0]),
        .axi_arvalid_i (m05_axi_arvalid),
        .axi_arready_o (m05_axi_arready),
        .axi_rid_o     (m05_axi_rid),
        .axi_rdata_o   (m05_axi_rdata),
        .axi_rresp_o   (m05_axi_rresp),
        .axi_rvalid_o  (m05_axi_rvalid),
        .axi_rready_i  (m05_axi_rready),
        .axi_awid_i    (m05_axi_awid),
        .axi_awaddr_i  (m05_axi_awaddr[6:0]),
        .axi_awvalid_i (m05_axi_awvalid),
        .axi_awready_o (m05_axi_awready),
        .axi_wdata_i   (m05_axi_wdata),
        .axi_wstrb_i   (m05_axi_wstrb),
        .axi_wvalid_i  (m05_axi_wvalid),
        .axi_wready_o  (m05_axi_wready),
        .axi_bid_o     (m05_axi_bid),
        .axi_bresp_o   (m05_axi_bresp),
        .axi_bvalid_o  (m05_axi_bvalid),
        .axi_bready_i  (m05_axi_bready),
        .spi_clk_o     (spi_clk_o),
        .spi_cs_n_o    (spi_cs_n_o),
        .spi_mosi_o    (spi_mosi_o),
        .spi_miso_i    (spi_miso_i)
    );
    assign m05_axi_rlast = 1'b1;

    // -------------------------------------------------------------------------
    // M06: 7-Segment Display Controller IP (0x4000_8000)
    // -------------------------------------------------------------------------
    axi_seven_seg_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .STRB_WIDTH(STRB_WIDTH),
        .ID_WIDTH  (ID_WIDTH)
    ) seven_seg_ip_inst (
        .axi_aclk       (sys_clk),
        .axi_aresetn    (sys_rst_n),
        .axi_awid       (m06_axi_awid),
        .axi_awaddr     (m06_axi_awaddr),
        .axi_awvalid    (m06_axi_awvalid),
        .axi_awready    (m06_axi_awready),
        .axi_wdata      (m06_axi_wdata),
        .axi_wstrb      (m06_axi_wstrb),
        .axi_wvalid     (m06_axi_wvalid),
        .axi_wready     (m06_axi_wready),
        .axi_bid        (m06_axi_bid),
        .axi_bresp      (m06_axi_bresp),
        .axi_bvalid     (m06_axi_bvalid),
        .axi_bready     (m06_axi_bready),
        .axi_arid       (m06_axi_arid),
        .axi_araddr     (m06_axi_araddr),
        .axi_arvalid    (m06_axi_arvalid),
        .axi_arready    (m06_axi_arready),
        .axi_rid        (m06_axi_rid),
        .axi_rdata      (m06_axi_rdata),
        .axi_rresp      (m06_axi_rresp),
        .axi_rvalid     (m06_axi_rvalid),
        .axi_rready     (m06_axi_rready),
        .seven_seg_o    (seven_seg_o),
        .seven_seg_dp_o (seven_seg_dp_o),
        .seven_seg_an_o (seven_seg_an_o)
    );
    assign m06_axi_rlast = 1'b1;

    // -------------------------------------------------------------------------
    // M07: PWM Generator IP (0x4000_A000)
    // -------------------------------------------------------------------------
    myip_v1_0 #(
        .C_S00_AXI_DATA_WIDTH(DATA_WIDTH),
        .C_S00_AXI_ADDR_WIDTH(4)
    ) pwm_ip_inst (
        .s00_axi_aclk    (sys_clk),
        .s00_axi_aresetn (sys_rst_n),
        .s00_axi_awaddr  (m07_axi_awaddr[3:0]),
        .s00_axi_awprot  (m07_axi_awprot),
        .s00_axi_awvalid (m07_axi_awvalid),
        .s00_axi_awready (m07_axi_awready),
        .s00_axi_wdata   (m07_axi_wdata),
        .s00_axi_wstrb   (m07_axi_wstrb),
        .s00_axi_wvalid  (m07_axi_wvalid),
        .s00_axi_wready  (m07_axi_wready),
        .s00_axi_bresp   (m07_axi_bresp),
        .s00_axi_bvalid  (m07_axi_bvalid),
        .s00_axi_bready  (m07_axi_bready),
        .s00_axi_araddr  (m07_axi_araddr[3:0]),
        .s00_axi_arprot  (m07_axi_arprot),
        .s00_axi_arvalid (m07_axi_arvalid),
        .s00_axi_arready (m07_axi_arready),
        .s00_axi_rdata   (m07_axi_rdata),
        .s00_axi_rresp   (m07_axi_rresp),
        .s00_axi_rvalid  (m07_axi_rvalid),
        .s00_axi_rready  (m07_axi_rready),
        .PWM_OUT         (pwm_out_o)
    );
    assign m07_axi_bid   = {ID_WIDTH{1'b0}};
    assign m07_axi_rid   = {ID_WIDTH{1'b0}};
    assign m07_axi_rlast = 1'b1;

endmodule

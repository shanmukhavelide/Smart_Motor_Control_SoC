// =============================================================================
// Smart ControlSoC - Top-Level SoC UVM Testbench (tb_soc_uvm_top)
// Instantiates smart_controlsoc_top (VeeR EL2 + IMEM + DMEM + 2x8 AXI +
// UART + GPIO + Timer + SPI + 7-Segment Display + PWM)
// =============================================================================

`timescale 1ns/1ps

`include "uvm_macros.svh"

module tb_soc_uvm_top;

    import uvm_pkg::*;
    import soc_uvm_pkg::*;

    localparam CLK_PERIOD = 10; // 100 MHz System Clock
    localparam DATA_WIDTH = 32;
    localparam ADDR_WIDTH = 32;
    localparam STRB_WIDTH = DATA_WIDTH / 8;
    localparam ID_WIDTH   = 12;

    logic sys_clk;
    logic sys_rst_n;

    initial begin
        sys_clk = 1'b0;
        forever #(CLK_PERIOD / 2) sys_clk = ~sys_clk;
    end

    initial begin
        sys_rst_n = 1'b0;
        #(CLK_PERIOD * 10);
        sys_rst_n = 1'b1;
        $display("[%0t ns] [TB_TOP] System Reset De-asserted.", $time);
    end

    // External VIP Interfaces
    uart_vip_if      uart_vif      (.clk(sys_clk), .rst_n(sys_rst_n));
    gpio_vip_if      gpio_vif      (.clk(sys_clk), .rst_n(sys_rst_n));
    spi_vip_if       spi_vif       (.clk(sys_clk), .rst_n(sys_rst_n));
    pwm_vip_if       pwm_vif       (.clk(sys_clk), .rst_n(sys_rst_n));
    seven_seg_vip_if seven_seg_vif (.clk(sys_clk), .rst_n(sys_rst_n));

    // CPU / Host AXI4 BFM Interface (drives Interconnect S01 & observes CPU)
    cpu_bfm_if #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .ID_WIDTH  (ID_WIDTH)
    ) cpu_vif (.clk(sys_clk), .rst_n(sys_rst_n));

    wire uart_interrupt_o;
    wire gpio_interrupt_o;
    wire timer_interrupt_o;

    assign uart_interrupt_o              = uart_vif.uart_interrupt_o;
    assign gpio_vif.gpio_interrupt_o     = gpio_interrupt_o;
    assign cpu_vif.timer_interrupt_o     = timer_interrupt_o;

    // SoC DUT Instantiation
    smart_controlsoc_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .STRB_WIDTH(STRB_WIDTH),
        .ID_WIDTH  (ID_WIDTH)
    ) soc_dut (
        .sys_clk           (sys_clk),
        .sys_rst_n         (sys_rst_n),
        .cpu_boot_en_i     (cpu_vif.cpu_boot_en),

        // External Host / UVM AXI4 Master Port (S01)
        .ext_axi_awid_i    (cpu_vif.axi_awid),
        .ext_axi_awaddr_i  (cpu_vif.axi_awaddr),
        .ext_axi_awlen_i   (cpu_vif.axi_awlen),
        .ext_axi_awsize_i  (cpu_vif.axi_awsize),
        .ext_axi_awburst_i (cpu_vif.axi_awburst),
        .ext_axi_awvalid_i (cpu_vif.axi_awvalid),
        .ext_axi_awready_o (cpu_vif.axi_awready),
        .ext_axi_wdata_i   (cpu_vif.axi_wdata),
        .ext_axi_wstrb_i   (cpu_vif.axi_wstrb),
        .ext_axi_wlast_i   (cpu_vif.axi_wlast),
        .ext_axi_wvalid_i  (cpu_vif.axi_wvalid),
        .ext_axi_wready_o  (cpu_vif.axi_wready),
        .ext_axi_bid_o     (cpu_vif.axi_bid),
        .ext_axi_bresp_o   (cpu_vif.axi_bresp),
        .ext_axi_bvalid_o  (cpu_vif.axi_bvalid),
        .ext_axi_bready_i  (cpu_vif.axi_bready),
        .ext_axi_arid_i    (cpu_vif.axi_arid),
        .ext_axi_araddr_i  (cpu_vif.axi_araddr),
        .ext_axi_arlen_i   (cpu_vif.axi_arlen),
        .ext_axi_arsize_i  (cpu_vif.axi_arsize),
        .ext_axi_arburst_i (cpu_vif.axi_arburst),
        .ext_axi_arvalid_i (cpu_vif.axi_arvalid),
        .ext_axi_arready_o (cpu_vif.axi_arready),
        .ext_axi_rid_o     (cpu_vif.axi_rid),
        .ext_axi_rdata_o   (cpu_vif.axi_rdata),
        .ext_axi_rresp_o   (cpu_vif.axi_rresp),
        .ext_axi_rlast_o   (cpu_vif.axi_rlast),
        .ext_axi_rvalid_o  (cpu_vif.axi_rvalid),
        .ext_axi_rready_i  (cpu_vif.axi_rready),

        // UART
        .uart_rx_i         (uart_vif.uart_rx_i),
        .uart_tx_o         (uart_vif.uart_tx_o),
        .uart_interrupt_o  (uart_vif.uart_interrupt_o),

        // SPI
        .spi_clk_o         (spi_vif.spi_clk_o),
        .spi_cs_n_o        (spi_vif.spi_cs_n_o),
        .spi_mosi_o        (spi_vif.spi_mosi_o),
        .spi_miso_i        (spi_vif.spi_miso_i),

        // PWM
        .pwm_out_o         (pwm_vif.pwm_out_o),

        // GPIO
        .gpio_io           (gpio_vif.gpio_io),
        .gpio_interrupt_o  (gpio_interrupt_o),

        // Timer
        .timer_interrupt_o (timer_interrupt_o),

        // 7-Segment Display
        .seven_seg_o       (seven_seg_vif.seven_seg_o),
        .seven_seg_dp_o    (seven_seg_vif.seven_seg_dp_o),
        .seven_seg_an_o    (seven_seg_vif.seven_seg_an_o),

        // CPU Trace
        .cpu_trace_valid_o (cpu_vif.cpu_trace_valid_o),
        .cpu_trace_pc_o    (cpu_vif.cpu_trace_pc_o),
        .cpu_trace_insn_o  (cpu_vif.cpu_trace_insn_o),
        .cpu_halt_status_o (cpu_vif.cpu_halt_status_o)
    );

    // FSDB Dumping
    initial begin
        `ifdef FSDB
            $fsdbDumpfile("tb_soc_uvm_top.fsdb");
            $fsdbDumpvars(0, tb_soc_uvm_top);
            $display("[%0t ns] [VCS/VERDI] FSDB waveform dumping enabled -> tb_soc_uvm_top.fsdb", $time);
        `endif
    end

    // UVM Config DB Registration & Test Launch
    initial begin
        soc_config cfg = soc_config::type_id::create("soc_cfg");

        cfg.uart_vif      = uart_vif;
        cfg.gpio_vif      = gpio_vif;
        cfg.spi_vif       = spi_vif;
        cfg.pwm_vif       = pwm_vif;
        cfg.seven_seg_vif = seven_seg_vif;
        cfg.cpu_vif       = cpu_vif;

        cfg.uart_is_active      = UVM_ACTIVE;
        cfg.gpio_is_active      = UVM_ACTIVE;
        cfg.spi_is_active       = UVM_ACTIVE;
        cfg.pwm_is_active       = UVM_PASSIVE;
        cfg.seven_seg_is_active = UVM_PASSIVE;

        uvm_config_db#(soc_config)::set(null, "*", "soc_cfg", cfg);

        uvm_config_db#(virtual uart_vip_if)::set(null,      "*", "uart_vif",      uart_vif);
        uvm_config_db#(virtual gpio_vip_if)::set(null,      "*", "gpio_vif",      gpio_vif);
        uvm_config_db#(virtual spi_vip_if)::set(null,       "*", "spi_vif",       spi_vif);
        uvm_config_db#(virtual pwm_vip_if)::set(null,       "*", "pwm_vif",       pwm_vif);
        uvm_config_db#(virtual seven_seg_vip_if)::set(null, "*", "seven_seg_vif", seven_seg_vif);
        uvm_config_db#(virtual cpu_bfm_if)::set(null,       "*", "cpu_bfm_vif",   cpu_vif);

        run_test("soc_test");
    end

endmodule : tb_soc_uvm_top

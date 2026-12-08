// =============================================================================
// Smart ControlSoC - Top-Level Integrated Testbench (tb_top)
// Combines all peripheral VIPs: GPIO, PWM, SPI, UART, and 7-Segment Display
// =============================================================================

`timescale 1ns/1ps

`include "uvm_macros.svh"

module tb_top;
    import uvm_pkg::*;
    import gpio_vip_pkg::*;
    import pwm_vip_pkg::*;
    import spi_vip_pkg::*;
    import uart_vip_pkg::*;
    import seven_seg_vip_pkg::*;
    import soc_top_pkg::*;

    localparam DATA_WIDTH = 32;
    localparam ADDR_WIDTH = 32;
    localparam STRB_WIDTH = (DATA_WIDTH/8);
    localparam ID_WIDTH   = 12;
    localparam CLK_PERIOD = 10;

    logic sys_clk;
    logic sys_rst_n;

    initial begin
        sys_clk = 1'b0;
        forever #(CLK_PERIOD/2) sys_clk = ~sys_clk;
    end

    initial begin
        sys_rst_n = 1'b0;
        #(CLK_PERIOD * 10);
        sys_rst_n = 1'b1;
        $display("[%0t ns] [TB_TOP] System Reset Deasserted.", $time);
    end

    gpio_vip_if      gpio_vif      (.clk(sys_clk), .rst_n(sys_rst_n));
    pwm_vip_if       pwm_vif       (.clk(sys_clk), .rst_n(sys_rst_n));
    spi_vip_if       spi_vif       (.clk(sys_clk), .rst_n(sys_rst_n));
    uart_vip_if      uart_vif      (.clk(sys_clk), .rst_n(sys_rst_n));
    seven_seg_vip_if seven_seg_vif (.clk(sys_clk), .rst_n(sys_rst_n));

    wire uart_interrupt_o;
    wire gpio_interrupt_o;
    wire timer_interrupt_o;

    smart_controlsoc_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .STRB_WIDTH(STRB_WIDTH),
        .ID_WIDTH  (ID_WIDTH)
    ) dut (
        .sys_clk           (sys_clk),
        .sys_rst_n         (sys_rst_n),
        .cpu_boot_en_i     (1'b0),

        .ext_axi_awid_i    ({ID_WIDTH{1'b0}}),
        .ext_axi_awaddr_i  ({ADDR_WIDTH{1'b0}}),
        .ext_axi_awlen_i   (8'd0),
        .ext_axi_awsize_i  (3'd2),
        .ext_axi_awburst_i (2'd1),
        .ext_axi_awvalid_i (1'b0),
        .ext_axi_awready_o (),
        .ext_axi_wdata_i   ({DATA_WIDTH{1'b0}}),
        .ext_axi_wstrb_i   ({STRB_WIDTH{1'b0}}),
        .ext_axi_wlast_i   (1'b0),
        .ext_axi_wvalid_i  (1'b0),
        .ext_axi_wready_o  (),
        .ext_axi_bid_o     (),
        .ext_axi_bresp_o   (),
        .ext_axi_bvalid_o  (),
        .ext_axi_bready_i  (1'b1),
        .ext_axi_arid_i    ({ID_WIDTH{1'b0}}),
        .ext_axi_araddr_i  ({ADDR_WIDTH{1'b0}}),
        .ext_axi_arlen_i   (8'd0),
        .ext_axi_arsize_i  (3'd2),
        .ext_axi_arburst_i (2'd1),
        .ext_axi_arvalid_i (1'b0),
        .ext_axi_arready_o (),
        .ext_axi_rid_o     (),
        .ext_axi_rdata_o   (),
        .ext_axi_rresp_o   (),
        .ext_axi_rlast_o   (),
        .ext_axi_rvalid_o  (),
        .ext_axi_rready_i  (1'b1),

        .uart_rx_i         (uart_vif.uart_rx_i),
        .uart_tx_o         (uart_vif.uart_tx_o),
        .uart_interrupt_o  (uart_interrupt_o),

        .spi_clk_o         (spi_vif.spi_clk_o),
        .spi_cs_n_o        (spi_vif.spi_cs_n_o),
        .spi_mosi_o        (spi_vif.spi_mosi_o),
        .spi_miso_i        (spi_vif.spi_miso_i),

        .pwm_out_o         (pwm_vif.pwm_out_o),

        .gpio_io           (gpio_vif.gpio_io),
        .gpio_interrupt_o  (gpio_interrupt_o),

        .timer_interrupt_o (timer_interrupt_o),

        .seven_seg_o       (seven_seg_vif.seven_seg_o),
        .seven_seg_dp_o    (seven_seg_vif.seven_seg_dp_o),
        .seven_seg_an_o    (seven_seg_vif.seven_seg_an_o),

        .cpu_trace_valid_o (),
        .cpu_trace_pc_o    (),
        .cpu_trace_insn_o  (),
        .cpu_halt_status_o ()
    );

    initial begin
        `ifdef FSDB
            $fsdbDumpfile("tb_top.fsdb");
            $fsdbDumpvars(0, tb_top);
            $display("[%0t ns] [VCS/VERDI] FSDB waveform dumping enabled -> tb_top.fsdb", $time);
        `endif
    end

    initial begin
        uvm_config_db#(virtual gpio_vip_if)::set(null,      "*gpio_env*",      "vif", gpio_vif);
        uvm_config_db#(virtual pwm_vip_if)::set(null,       "*pwm_env*",       "vif", pwm_vif);
        uvm_config_db#(virtual spi_vip_if)::set(null,       "*spi_env*",       "vif", spi_vif);
        uvm_config_db#(virtual uart_vip_if)::set(null,      "*uart_env*",      "vif", uart_vif);
        uvm_config_db#(virtual seven_seg_vip_if)::set(null, "*seven_seg_env*", "vif", seven_seg_vif);

        run_test("soc_top_test");
    end

endmodule : tb_top

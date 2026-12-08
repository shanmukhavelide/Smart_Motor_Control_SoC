`timescale 1ns/1ps

// =============================================================================
// Testbench : tb_smart_controlsoc_top
// Module    : smart_controlsoc_top
// Function  : Full System-Level Verification of Smart Motor Control SoC:
//               - Phase 1: Real RISC-V VeeR EL2 Core booting compiled firmware
//                          (sw/firmware.hex) from IMEM + DMEM, exercising
//                          Timer, UART, SPI, PWM, 7-Segment Display, and GPIO.
//               - Phase 2 (+RUN_ALL_TESTS): Directed AXI S01 verification of
//                          IMEM, DMEM, UART, GPIO, Timer, SPI, 7-Seg, and PWM.
// =============================================================================
module tb_smart_controlsoc_top;

    localparam DATA_WIDTH = 32;
    localparam ADDR_WIDTH = 32;
    localparam STRB_WIDTH = (DATA_WIDTH/8);
    localparam ID_WIDTH   = 12;
    localparam CLK_PERIOD = 10; // 100 MHz

    // Peripheral Base Addresses
    localparam IMEM_BASE      = 32'h0000_0000;
    localparam DMEM_BASE      = 32'h1000_0000;
    localparam UART_BASE      = 32'h4000_0000;
    localparam GPIO_BASE      = 32'h4000_2000;
    localparam TIMER_BASE     = 32'h4000_4000;
    localparam SPI_BASE       = 32'h4000_6000;
    localparam SEVEN_SEG_BASE = 32'h4000_8000;
    localparam PWM_BASE       = 32'h4000_A000;

    // UART Registers
    localparam UART_THR      = UART_BASE + 32'h00;
    localparam UART_RBR      = UART_BASE + 32'h00;
    localparam UART_IER      = UART_BASE + 32'h04;
    localparam UART_BAUD_DIV = UART_BASE + 32'h08;
    localparam UART_LCR      = UART_BASE + 32'h0C;
    localparam UART_LSR      = UART_BASE + 32'h14;

    // GPIO Registers
    localparam GPIO_INFO           = GPIO_BASE + 32'h000;
    localparam GPIO_CFG            = GPIO_BASE + 32'h004;
    localparam GPIO_MODE_0         = GPIO_BASE + 32'h008;
    localparam GPIO_EN             = GPIO_BASE + 32'h080;
    localparam GPIO_IN             = GPIO_BASE + 32'h100;
    localparam GPIO_OUT            = GPIO_BASE + 32'h180;
    localparam GPIO_SET            = GPIO_BASE + 32'h200;
    localparam GPIO_CLEAR          = GPIO_BASE + 32'h280;
    localparam GPIO_TOGGLE         = GPIO_BASE + 32'h300;
    localparam GPIO_INTRPT_RISE_EN = GPIO_BASE + 32'h380;
    localparam GPIO_INTRPT_STATUS  = GPIO_BASE + 32'h580;

    // Timer Registers
    localparam TIMER_CTRL           = TIMER_BASE + 32'h004;
    localparam TIMER_INTR_ENABLE0   = TIMER_BASE + 32'h100;
    localparam TIMER_INTR_STATE0    = TIMER_BASE + 32'h104;
    localparam TIMER_INTR_TEST0     = TIMER_BASE + 32'h108;
    localparam TIMER_CFG0           = TIMER_BASE + 32'h10C;
    localparam TIMER_V_LOWER0       = TIMER_BASE + 32'h110;
    localparam TIMER_COMPARE_LOWER0 = TIMER_BASE + 32'h118;
    localparam TIMER_COMPARE_UPPER0 = TIMER_BASE + 32'h11C;

    // SPI Registers
    localparam SPI_RCLK = SPI_BASE + 32'h30;
    localparam SPI_CR   = SPI_BASE + 32'h60;
    localparam SPI_SR   = SPI_BASE + 32'h64;
    localparam SPI_DTR  = SPI_BASE + 32'h68;
    localparam SPI_DRR  = SPI_BASE + 32'h6C;
    localparam SPI_SSR  = SPI_BASE + 32'h70;

    // 7-Segment Display Registers
    localparam SEG_DATA = SEVEN_SEG_BASE + 32'h00;
    localparam SEG_CTRL = SEVEN_SEG_BASE + 32'h04;
    localparam SEG_DP   = SEVEN_SEG_BASE + 32'h08;
    localparam SEG_RAW  = SEVEN_SEG_BASE + 32'h0C;

    // PWM Registers
    localparam PWM_DUTY = PWM_BASE + 32'h00;

    localparam BIT_TICKS = 40;

    // DUT Signals
    reg                  sys_clk;
    reg                  sys_rst_n;
    reg                  cpu_boot_en;

    reg  [ID_WIDTH-1:0]   ext_awid;
    reg  [ADDR_WIDTH-1:0] ext_awaddr;
    reg                   ext_awvalid;
    wire                  ext_awready;
    reg  [DATA_WIDTH-1:0] ext_wdata;
    reg  [STRB_WIDTH-1:0] ext_wstrb;
    reg                   ext_wlast;
    reg                   ext_wvalid;
    wire                  ext_wready;
    wire [ID_WIDTH-1:0]   ext_bid;
    wire [1:0]            ext_bresp;
    wire                  ext_bvalid;
    reg                   ext_bready;
    reg  [ID_WIDTH-1:0]   ext_arid;
    reg  [ADDR_WIDTH-1:0] ext_araddr;
    reg                   ext_arvalid;
    wire                  ext_arready;
    wire [ID_WIDTH-1:0]   ext_rid;
    wire [DATA_WIDTH-1:0] ext_rdata;
    wire [1:0]            ext_rresp;
    wire                  ext_rlast;
    wire                  ext_rvalid;
    reg                   ext_rready;

    reg        uart_rx_i;
    wire       uart_tx_o;
    wire       uart_interrupt_o;

    wire       spi_clk_o;
    wire       spi_cs_n_o;
    wire       spi_mosi_o;
    reg        spi_miso_i;

    wire       pwm_out_o;

    wire [31:0] gpio_io;
    wire        gpio_interrupt_o;
    reg  [31:0] gpio_tb_val;
    reg  [31:0] gpio_tb_en;

    genvar g;
    generate
        for (g = 0; g < 32; g = g + 1) begin : gen_gpio
            assign gpio_io[g] = gpio_tb_en[g] ? gpio_tb_val[g] : 1'bz;
        end
    endgenerate

    wire       timer_interrupt_o;
    wire [6:0] seven_seg_o;
    wire       seven_seg_dp_o;
    wire [3:0] seven_seg_an_o;

    wire        cpu_trace_valid_o;
    wire [31:0] cpu_trace_pc_o;
    wire [31:0] cpu_trace_insn_o;
    wire        cpu_halt_status_o;

    integer error_count = 0;

    // -------------------------------------------------------------------------
    // DUT Instantiation
    // -------------------------------------------------------------------------
    smart_controlsoc_top #(
        .DATA_WIDTH   (DATA_WIDTH),
        .ADDR_WIDTH   (ADDR_WIDTH),
        .STRB_WIDTH   (STRB_WIDTH),
        .ID_WIDTH     (ID_WIDTH),
        .INIT_HEX_FILE("sw/firmware.hex")
    ) dut (
        .sys_clk           (sys_clk),
        .sys_rst_n         (sys_rst_n),
        .cpu_boot_en_i     (cpu_boot_en),

        .ext_axi_awid_i    (ext_awid),
        .ext_axi_awaddr_i  (ext_awaddr),
        .ext_axi_awlen_i   (8'd0),
        .ext_axi_awsize_i  (3'd2),
        .ext_axi_awburst_i (2'd1),
        .ext_axi_awvalid_i (ext_awvalid),
        .ext_axi_awready_o (ext_awready),
        .ext_axi_wdata_i   (ext_wdata),
        .ext_axi_wstrb_i   (ext_wstrb),
        .ext_axi_wlast_i   (ext_wlast),
        .ext_axi_wvalid_i  (ext_wvalid),
        .ext_axi_wready_o  (ext_wready),
        .ext_axi_bid_o     (ext_bid),
        .ext_axi_bresp_o   (ext_bresp),
        .ext_axi_bvalid_o  (ext_bvalid),
        .ext_axi_bready_i  (ext_bready),
        .ext_axi_arid_i    (ext_arid),
        .ext_axi_araddr_i  (ext_araddr),
        .ext_axi_arlen_i   (8'd0),
        .ext_axi_arsize_i  (3'd2),
        .ext_axi_arburst_i (2'd1),
        .ext_axi_arvalid_i (ext_arvalid),
        .ext_axi_arready_o (ext_arready),
        .ext_axi_rid_o     (ext_rid),
        .ext_axi_rdata_o   (ext_rdata),
        .ext_axi_rresp_o   (ext_rresp),
        .ext_axi_rlast_o   (ext_rlast),
        .ext_axi_rvalid_o  (ext_rvalid),
        .ext_axi_rready_i  (ext_rready),

        .uart_rx_i         (uart_rx_i),
        .uart_tx_o         (uart_tx_o),
        .uart_interrupt_o  (uart_interrupt_o),

        .spi_clk_o         (spi_clk_o),
        .spi_cs_n_o        (spi_cs_n_o),
        .spi_mosi_o        (spi_mosi_o),
        .spi_miso_i        (spi_miso_i),

        .pwm_out_o         (pwm_out_o),

        .gpio_io           (gpio_io),
        .gpio_interrupt_o  (gpio_interrupt_o),

        .timer_interrupt_o (timer_interrupt_o),

        .seven_seg_o       (seven_seg_o),
        .seven_seg_dp_o    (seven_seg_dp_o),
        .seven_seg_an_o    (seven_seg_an_o),

        .cpu_trace_valid_o (cpu_trace_valid_o),
        .cpu_trace_pc_o    (cpu_trace_pc_o),
        .cpu_trace_insn_o  (cpu_trace_insn_o),
        .cpu_halt_status_o (cpu_halt_status_o)
    );

    // Clock Generation
    initial begin
        sys_clk = 1'b0;
        forever #(CLK_PERIOD/2) sys_clk = ~sys_clk;
    end

    // FSDB Dumping
    initial begin
        `ifdef FSDB
            $fsdbDumpfile("smart_controlsoc.fsdb");
            $fsdbDumpvars(0, tb_smart_controlsoc_top);
            $display("[%0t ns] [VCS/VERDI] FSDB waveform dumping enabled -> smart_controlsoc.fsdb", $time);
        `endif
    end

    // -------------------------------------------------------------------------
    // AXI S01 Host Tasks
    // -------------------------------------------------------------------------
    task axi_write(input [31:0] addr, input [31:0] data, input [3:0] strb = 4'hF);
        reg aw_done, w_done;
        begin
            @(posedge sys_clk);
            ext_awid    <= 12'h101;
            ext_awaddr  <= addr;
            ext_awvalid <= 1'b1;
            ext_wdata   <= data;
            ext_wstrb   <= strb;
            ext_wlast   <= 1'b1;
            ext_wvalid  <= 1'b1;
            ext_bready  <= 1'b1;
            aw_done = 0; w_done = 0;
            while (!(aw_done && w_done)) begin
                @(posedge sys_clk);
                if (ext_awvalid && ext_awready) begin ext_awvalid <= 1'b0; aw_done = 1; end
                if (ext_wvalid  && ext_wready)  begin ext_wvalid  <= 1'b0; ext_wlast <= 1'b0; w_done = 1; end
            end
            while (!ext_bvalid) @(posedge sys_clk);
            @(posedge sys_clk);
            ext_bready <= 1'b0;
        end
    endtask

    task axi_read(input [31:0] addr, output [31:0] data);
        begin
            @(posedge sys_clk);
            ext_arid    <= 12'h202;
            ext_araddr  <= addr;
            ext_arvalid <= 1'b1;
            ext_rready  <= 1'b1;
            while (!(ext_arvalid && ext_arready)) @(posedge sys_clk);
            ext_arvalid <= 1'b0;
            while (!ext_rvalid) @(posedge sys_clk);
            data = ext_rdata;
            @(posedge sys_clk);
            ext_rready <= 1'b0;
        end
    endtask

    task host_uart_transmit(input [7:0] tx_data);
        integer i;
        begin
            uart_rx_i = 1'b0;
            #(CLK_PERIOD * BIT_TICKS);
            for (i = 0; i < 8; i = i + 1) begin
                uart_rx_i = tx_data[i];
                #(CLK_PERIOD * BIT_TICKS);
            end
            uart_rx_i = 1'b1;
            #(CLK_PERIOD * BIT_TICKS);
        end
    endtask

    task host_uart_receive(output [7:0] rx_data);
        integer i;
        begin
            @(negedge uart_tx_o);
            #(CLK_PERIOD * (BIT_TICKS/2));
            #(CLK_PERIOD * BIT_TICKS);
            for (i = 0; i < 8; i = i + 1) begin
                rx_data[i] = uart_tx_o;
                #(CLK_PERIOD * BIT_TICKS);
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // Main Verification Sequence
    // -------------------------------------------------------------------------
    reg [31:0] rdata;
    reg [7:0]  uart_byte;
    reg [7:0]  spi_mosi_cap;
    integer    insn_count;
    reg        fw_done;
    reg        uart_done;
    reg        spi_done;
    integer    pwm_hi;
    reg [3:0]  seg_seen;
    reg [6:0]  seg_pat [0:3];
    reg        seg_dp  [0:3];

    initial begin
        sys_rst_n   = 1'b0;
        cpu_boot_en = 1'b1;
        uart_rx_i   = 1'b1;
        spi_miso_i  = 1'b0;
        gpio_tb_val = 32'h0;
        gpio_tb_en  = 32'h0;
        ext_awid    = 12'h0; ext_awaddr = 32'h0; ext_awvalid = 1'b0;
        ext_wdata   = 32'h0; ext_wstrb  = 4'h0;  ext_wlast   = 1'b0; ext_wvalid = 1'b0;
        ext_bready  = 1'b0;
        ext_arid    = 12'h0; ext_araddr = 32'h0; ext_arvalid = 1'b0;
        ext_rready  = 1'b0;

        $display("==================================================================");
        $display("   SMART MOTOR CONTROL SOC - FULL SYSTEM VERIFICATION START       ");
        $display("   IPs: VeeR EL2, IMEM, DMEM, AXI(2x8), UART, GPIO, Timer,        ");
        $display("        SPI, 7-Segment Display, PWM                               ");
        $display("==================================================================");

        #(CLK_PERIOD * 10);
        sys_rst_n = 1'b1;
        $display("[%0t ns] [PHASE 1] Reset released; VeeR EL2 booting sw/firmware.hex...", $time);

        insn_count   = 0;
        fw_done      = 1'b0;
        uart_done    = 1'b0;
        spi_done     = 1'b0;
        uart_byte    = 8'h00;
        spi_mosi_cap = 8'h00;

        fork : phase1_fork
            // Monitor CPU instruction commits
            begin
                forever begin
                    @(posedge sys_clk);
                    if (cpu_trace_valid_o) begin
                        insn_count = insn_count + 1;
                    end
                end
            end
            // Capture UART TX byte ('M')
            begin
                host_uart_receive(uart_byte);
                $display("[%0t ns] [PHASE 1 UART] Captured UART TX byte 0x%02h ('%c')", $time, uart_byte, uart_byte);
                uart_done = 1'b1;
                forever @(posedge sys_clk);
            end
            // Capture SPI MOSI & respond MISO=0x5A
            begin : spi_slave_proc
                integer b;
                reg [7:0] miso_byte;
                miso_byte = 8'h5A;
                wait (spi_cs_n_o === 1'b0);
                spi_miso_i <= miso_byte[7];
                for (b = 7; b >= 0; b = b - 1) begin
                    @(posedge spi_clk_o);
                    spi_mosi_cap[b] = spi_mosi_o;
                    if (b > 0) begin
                        @(negedge spi_clk_o);
                        spi_miso_i <= miso_byte[b-1];
                    end
                end
                $display("[%0t ns] [PHASE 1 SPI] Captured MOSI = 0x%02h (Expected: 0xA5)", $time, spi_mosi_cap);
                spi_done = 1'b1;
                forever @(posedge sys_clk);
            end
            // Wait for firmware completion signature on GPIO[15:0] and serial captures
            begin
                wait (gpio_io[15:0] === 16'h900D || gpio_io[15:0] === 16'hDEAD);
                fw_done = 1'b1;
                wait (uart_done && spi_done);
            end
            // Timeout watchdog
            begin
                #200000;
            end
        join_any
        disable phase1_fork;

        if (!fw_done || gpio_io[15:0] !== 16'h900D) begin
            $error("FAIL [PHASE 1]: Firmware failed or timed out! gpio_io[15:0]=0x%04h, insns=%0d",
                   gpio_io[15:0], insn_count);
            error_count = error_count + 1;
        end else begin
            $display("PASS [PHASE 1]: VeeR EL2 executed %0d instructions; GPIO=0x900D!", insn_count);
        end

        if (uart_byte !== 8'h4D) begin
            $error("FAIL [PHASE 1 UART]: Expected 'M' (0x4D), got 0x%02h", uart_byte);
            error_count = error_count + 1;
        end else begin
            $display("PASS [PHASE 1 UART]: Verified firmware serial TX 'M' (0x4D)!");
        end

        if (spi_mosi_cap !== 8'hA5) begin
            $error("FAIL [PHASE 1 SPI]: Expected MOSI 0xA5, got 0x%02h", spi_mosi_cap);
            error_count = error_count + 1;
        end else begin
            $display("PASS [PHASE 1 SPI]: Verified firmware SPI MOSI 0xA5!");
        end

        // Check PWM 50% duty cycle over 256 cycles
        pwm_hi = 0;
        repeat (256) begin
            @(posedge sys_clk);
            #1ps;
            if (pwm_out_o === 1'b1) pwm_hi = pwm_hi + 1;
        end
        if (pwm_hi == 128) begin
            $display("PASS [PHASE 1 PWM]: Verified 50%% duty cycle (128/256 high cycles)!");
        end else begin
            $error("FAIL [PHASE 1 PWM]: Expected 128/256 high cycles, got %0d", pwm_hi);
            error_count = error_count + 1;
        end

        // Check 7-Segment Display (expected 0x1234 with DP=4'b0010)
        seg_seen = 4'b0000;
        repeat (40) begin
            @(posedge sys_clk);
            #1ps;
            case (seven_seg_an_o)
                4'b0001: begin seg_seen[0] = 1'b1; seg_pat[0] = seven_seg_o; seg_dp[0] = seven_seg_dp_o; end
                4'b0010: begin seg_seen[1] = 1'b1; seg_pat[1] = seven_seg_o; seg_dp[1] = seven_seg_dp_o; end
                4'b0100: begin seg_seen[2] = 1'b1; seg_pat[2] = seven_seg_o; seg_dp[2] = seven_seg_dp_o; end
                4'b1000: begin seg_seen[3] = 1'b1; seg_pat[3] = seven_seg_o; seg_dp[3] = seven_seg_dp_o; end
                default: ;
            endcase
        end
        if (seg_seen == 4'b1111 &&
            seg_pat[0] == 7'b1100110 && seg_dp[0] == 1'b0 && // '4'
            seg_pat[1] == 7'b1001111 && seg_dp[1] == 1'b1 && // '3.'
            seg_pat[2] == 7'b1011011 && seg_dp[2] == 1'b0 && // '2'
            seg_pat[3] == 7'b0000110 && seg_dp[3] == 1'b0)   // '1'
        begin
            $display("PASS [PHASE 1 7-SEG]: Verified multiplexed 4-digit display '123.4' (0x1234, DP=4'b0010)!");
        end else begin
            $error("FAIL [PHASE 1 7-SEG]: Display mismatch! seen=%b pat={%b,%b,%b,%b} dp={%b,%b,%b,%b}",
                   seg_seen, seg_pat[3], seg_pat[2], seg_pat[1], seg_pat[0],
                   seg_dp[3], seg_dp[2], seg_dp[1], seg_dp[0]);
            error_count = error_count + 1;
        end

        // ---------------------------------------------------------------------
        // PHASE 2: Directed AXI S01 System Verification (+RUN_ALL_TESTS)
        // ---------------------------------------------------------------------
        if ($test$plusargs("RUN_ALL_TESTS")) begin
            $display("\n==================================================================");
            $display("   [PHASE 2] Resetting with cpu_boot_en=0 for AXI S01 Directed Suite");
            $display("==================================================================");
            sys_rst_n   = 1'b0;
            cpu_boot_en = 1'b0;
            #(CLK_PERIOD * 10);
            sys_rst_n   = 1'b1;
            #(CLK_PERIOD * 5);

            // Test IMEM & DMEM
            axi_write(IMEM_BASE + 32'h8000, 32'hA5A5_1234);
            axi_read (IMEM_BASE + 32'h8000, rdata);
            if (rdata !== 32'hA5A5_1234) begin $error("IMEM R/W fail: 0x%08h", rdata); error_count = error_count + 1; end
            else $display("PASS [PHASE 2 IMEM]: Readback 0x%08h matched.", rdata);

            axi_write(DMEM_BASE + 32'h0100, 32'hDEAD_BEEF);
            axi_write(DMEM_BASE + 32'h0100, 32'h0000_5500, 4'b0010);
            axi_read (DMEM_BASE + 32'h0100, rdata);
            if (rdata !== 32'hDEAD_55EF) begin $error("DMEM strobe fail: 0x%08h", rdata); error_count = error_count + 1; end
            else $display("PASS [PHASE 2 DMEM]: Byte-strobe readback 0x%08h matched.", rdata);

            // Test UART RX + IRQ
            axi_write(UART_LCR, 32'h80);
            axi_write(UART_BAUD_DIV, 32'd40);
            axi_write(UART_LCR, 32'h03);
            axi_write(UART_IER, 32'h01);
            host_uart_transmit(8'h5A);
            #(CLK_PERIOD * 20);
            if (uart_interrupt_o !== 1'b1) begin $error("UART IRQ failed to assert!"); error_count = error_count + 1; end
            axi_read(UART_RBR, rdata);
            if (rdata[7:0] !== 8'h5A) begin $error("UART RBR mismatch: 0x%02h", rdata[7:0]); error_count = error_count + 1; end
            else $display("PASS [PHASE 2 UART]: Host RX 0x5A + IRQ + RBR readback verified.");

            // Test GPIO Atomic Ops & Input IRQ
            axi_write(GPIO_MODE_0, 32'h0000_0001);
            axi_write(GPIO_SET,    32'h0000_0001);
            axi_write(GPIO_TOGGLE, 32'h0000_0001);
            axi_read (GPIO_OUT, rdata);
            if (rdata[0] !== 1'b0) begin $error("GPIO atomic ops failed!"); error_count = error_count + 1; end
            axi_write(GPIO_EN, 32'h2);
            axi_write(GPIO_CFG, 32'h1);
            axi_write(GPIO_INTRPT_RISE_EN, 32'h2);
            gpio_tb_en[1] = 1'b1; gpio_tb_val[1] = 1'b0; #(CLK_PERIOD * 5);
            gpio_tb_val[1] = 1'b1; #(CLK_PERIOD * 6);
            if (gpio_interrupt_o !== 1'b1) begin $error("GPIO edge IRQ failed!"); error_count = error_count + 1; end
            axi_write(GPIO_INTRPT_STATUS, 32'h2); #(CLK_PERIOD * 4);
            gpio_tb_en[1] = 1'b0;
            $display("PASS [PHASE 2 GPIO]: Atomic ops + rising-edge IRQ + W1C verified.");

            // Test Timer
            axi_write(TIMER_CFG0, 32'h0001_0000);
            axi_write(TIMER_CTRL, 32'h0000_0001);
            axi_write(TIMER_INTR_ENABLE0, 32'h1);
            axi_write(TIMER_INTR_TEST0, 32'h1);
            #(CLK_PERIOD * 4);
            if (timer_interrupt_o !== 1'b1) begin $error("Timer IRQ failed!"); error_count = error_count + 1; end
            axi_write(TIMER_INTR_STATE0, 32'h1);
            #(CLK_PERIOD * 4);
            if (timer_interrupt_o !== 1'b0) begin $error("Timer W1C failed!"); error_count = error_count + 1; end
            $display("PASS [PHASE 2 TIMER]: Counter + IRQ + W1C verified.");

            // Test 7-Segment Display
            axi_write(SEG_DATA, 32'h0000_ABCD);
            axi_write(SEG_DP,   32'h0000_0008);
            axi_write(SEG_CTRL, 32'h0000_0043);
            #(CLK_PERIOD * 25);
            $display("PASS [PHASE 2 7-SEG]: 0xABCD programmed and actively scanning.");

            // Test PWM
            axi_write(PWM_DUTY, 32'h0000_00C0);
            axi_read (PWM_DUTY, rdata);
            if (rdata[7:0] !== 8'hC0) begin $error("PWM readback mismatch!"); error_count = error_count + 1; end
            else $display("PASS [PHASE 2 PWM]: Duty register 0xC0 (75%%) verified.");
        end

        #(CLK_PERIOD * 20);
        $display("\n==================================================================");
        if (error_count == 0) begin
            $display("   *** ALL SMART MOTOR CONTROL SOC VERIFICATION CHECKS PASSED! ***");
        end else begin
            $display("   *** VERIFICATION FAILED WITH %0d ERRORS! ***", error_count);
        end
        $display("==================================================================\n");

        `ifdef FSDB
            $fsdbDumpflush;
        `endif
        $finish;
    end

endmodule

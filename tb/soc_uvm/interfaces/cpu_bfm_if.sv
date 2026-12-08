// =============================================================================
// CPU / Host AXI4 BFM Interface: cpu_bfm_if
// Connects UVM Environment to Interconnect Port S01 (ext_axi_*) and monitors
// real VeeR EL2 execution trace, Timer IRQ, and IMEM firmware loading.
// =============================================================================

`ifndef CPU_BFM_IF_SV
`define CPU_BFM_IF_SV

interface cpu_bfm_if #(
    parameter int ADDR_WIDTH = 32,
    parameter int DATA_WIDTH = 32,
    parameter int ID_WIDTH   = 12
)(
    input logic clk,
    input logic rst_n
);
    // -------------------------------------------------------------------------
    // CPU Boot Control & Observation Signals
    // -------------------------------------------------------------------------
    logic        cpu_boot_en = 1'b0; // 0: Hold VeeR EL2 halted, 1: Boot from IMEM
    logic        timer_interrupt_o;
    logic        cpu_trace_valid_o;
    logic [31:0] cpu_trace_pc_o;
    logic [31:0] cpu_trace_insn_o;
    logic        cpu_halt_status_o;

    // -------------------------------------------------------------------------
    // AXI4 Master Signals -> smart_controlsoc_top.ext_axi_* (Interconnect S01)
    // -------------------------------------------------------------------------
    logic [ID_WIDTH-1:0]     axi_awid    = '0;
    logic [ADDR_WIDTH-1:0]   axi_awaddr  = '0;
    logic [7:0]              axi_awlen   = 8'd0;
    logic [2:0]              axi_awsize  = 3'b010;
    logic [1:0]              axi_awburst = 2'b01;
    logic                    axi_awvalid = 1'b0;
    logic                    axi_awready;

    logic [DATA_WIDTH-1:0]   axi_wdata   = '0;
    logic [DATA_WIDTH/8-1:0] axi_wstrb   = 4'h0;
    logic                    axi_wlast   = 1'b0;
    logic                    axi_wvalid  = 1'b0;
    logic                    axi_wready;

    logic [ID_WIDTH-1:0]     axi_bid;
    logic [1:0]              axi_bresp;
    logic                    axi_bvalid;
    logic                    axi_bready  = 1'b0;

    logic [ID_WIDTH-1:0]     axi_arid    = '0;
    logic [ADDR_WIDTH-1:0]   axi_araddr  = '0;
    logic [7:0]              axi_arlen   = 8'd0;
    logic [2:0]              axi_arsize  = 3'b010;
    logic [1:0]              axi_arburst = 2'b01;
    logic                    axi_arvalid = 1'b0;
    logic                    axi_arready;

    logic [ID_WIDTH-1:0]     axi_rid;
    logic [DATA_WIDTH-1:0]   axi_rdata;
    logic [1:0]              axi_rresp;
    logic                    axi_rlast;
    logic                    axi_rvalid;
    logic                    axi_rready  = 1'b0;

    // -------------------------------------------------------------------------
    // Preloaded C-Test Status & Polling Signals (Observable in Verdi Waveform)
    // -------------------------------------------------------------------------
    localparam int MAX_C_INSTR = 256;

    logic        c_test_preloaded = 1'b0;
    logic        c_test_active    = 1'b0;
    logic        c_poll_active    = 1'b0;
    logic [31:0] c_poll_addr      = 32'h0;
    logic [31:0] c_poll_count     = 32'h0;
    logic [31:0] c_poll_rdata     = 32'h0;
    logic [31:0] c_expected_data  = 32'h0;
    logic        c_verify_match   = 1'b0;
    logic        c_test_done      = 1'b0;
    logic [31:0] c_preloaded_cnt  = 32'h0;

    string       c_op_mem   [0:MAX_C_INSTR-1];
    logic [31:0] c_addr_mem [0:MAX_C_INSTR-1];
    logic [31:0] c_data_mem [0:MAX_C_INSTR-1];

    // -------------------------------------------------------------------------
    // AXI4 Write Task via Interconnect Port S01
    // -------------------------------------------------------------------------
    task cpu_write(
        input [31:0] addr,
        input [31:0] data,
        input [3:0]  strb = 4'hF
    );
        reg aw_done;
        reg w_done;
        begin
            @(posedge clk);
            axi_awid    <= 12'h101;
            axi_awaddr  <= addr;
            axi_awlen   <= 8'd0;
            axi_awsize  <= 3'b010;
            axi_awburst <= 2'b01;
            axi_awvalid <= 1'b1;

            axi_wdata   <= data;
            axi_wstrb   <= strb;
            axi_wlast   <= 1'b1;
            axi_wvalid  <= 1'b1;
            axi_bready  <= 1'b1;

            aw_done = 1'b0;
            w_done  = 1'b0;
            while (!(aw_done && w_done)) begin
                @(posedge clk);
                if (axi_awvalid && axi_awready) begin
                    axi_awvalid <= 1'b0;
                    aw_done = 1'b1;
                end
                if (axi_wvalid && axi_wready) begin
                    axi_wvalid <= 1'b0;
                    axi_wlast  <= 1'b0;
                    w_done = 1'b1;
                end
            end

            while (!axi_bvalid) begin
                @(posedge clk);
            end
            @(posedge clk);
            axi_bready <= 1'b0;
        end
    endtask

    // -------------------------------------------------------------------------
    // AXI4 Read Task via Interconnect Port S01
    // -------------------------------------------------------------------------
    task cpu_read(
        input  [31:0] addr,
        output [31:0] data
    );
        begin
            @(posedge clk);
            axi_arid    <= 12'h202;
            axi_araddr  <= addr;
            axi_arlen   <= 8'd0;
            axi_arsize  <= 3'b010;
            axi_arburst <= 2'b01;
            axi_arvalid <= 1'b1;
            axi_rready  <= 1'b1;

            while (!(axi_arvalid && axi_arready)) begin
                @(posedge clk);
            end
            axi_arvalid <= 1'b0;

            while (!axi_rvalid) begin
                @(posedge clk);
            end
            data = axi_rdata;
            @(posedge clk);
            axi_rready <= 1'b0;
        end
    endtask

    // Probe internal DUT UART IP RX FIFO output byte
    function logic [7:0] get_dut_uart_rx_fifo_data();
        return tb_soc_uvm_top.soc_dut.uart_ip_inst.rx_fifo_data_out_int;
    endfunction

    // Reload IMEM with a compiled RISC-V firmware hex image
    task preload_imem_hex(input string hex_path);
        tb_soc_uvm_top.soc_dut.imem_ip_inst.preload_hex(hex_path);
    endtask

    // -------------------------------------------------------------------------
    // Preload C-Test MMIO Hex Image into CPU BFM Instruction Memory
    // -------------------------------------------------------------------------
    task preload_c_hex(
        input  string hex_path,
        output int    loaded_count
    );
        integer      fd, status;
        string       line;
        string       op;
        logic [31:0] addr;
        logic [31:0] data;
        begin
            loaded_count     = 0;
            c_preloaded_cnt  = 32'h0;
            c_test_preloaded = 1'b0;
            c_test_done      = 1'b0;
            c_verify_match   = 1'b0;

            fd = $fopen(hex_path, "r");
            if (fd == 0) begin
                $display("[%0t ns] [CPU C-PRELOAD ERROR] Could not open hex file '%s'", $time, hex_path);
                return;
            end

            while (!$feof(fd)) begin
                status = $fgets(line, fd);
                if (status > 0) begin
                    if (line.len() > 1 && line.substr(0, 0) != "#" && line.substr(0, 1) != "//") begin
                        status = $sscanf(line, "%s %h %h", op, addr, data);
                        if (status == 3) begin
                            if (loaded_count < MAX_C_INSTR) begin
                                c_op_mem[loaded_count]   = op;
                                c_addr_mem[loaded_count] = addr;
                                c_data_mem[loaded_count] = data;
                                loaded_count = loaded_count + 1;
                            end else begin
                                $display("[%0t ns] [CPU C-PRELOAD WARN] Exceeded MAX_C_INSTR (%0d)", $time, MAX_C_INSTR);
                            end
                        end
                    end
                end
            end
            $fclose(fd);

            c_preloaded_cnt  = loaded_count;
            c_test_preloaded = (loaded_count > 0);
            $display("[%0t ns] [CPU C-PRELOAD] Preloaded %0d MMIO instructions from '%s'",
                     $time, loaded_count, hex_path);
        end
    endtask

    // -------------------------------------------------------------------------
    // Execute Preloaded C-Test Memory via AXI Interconnect Port S01
    // -------------------------------------------------------------------------
    task run_preloaded_c_test(
        output logic [31:0] last_polled_data,
        output int          errors,
        input  int          max_polls     = 500,
        input  time         poll_interval = 50ns
    );
        int          idx;
        int          p;
        bit          matched;
        logic [31:0] rdata;
        string       op;
        logic [31:0] addr;
        logic [31:0] data;
        begin
            errors           = 0;
            last_polled_data = 32'h0;
            c_test_active    = 1'b1;
            c_test_done      = 1'b0;
            c_verify_match   = 1'b0;

            if (!c_test_preloaded || c_preloaded_cnt == 0) begin
                $display("[%0t ns] [CPU C-EXEC ERROR] No C hex image preloaded!", $time);
                errors        = 1;
                c_test_active = 1'b0;
                return;
            end

            $display("[%0t ns] [CPU C-EXEC] Starting execution of %0d preloaded instructions...",
                     $time, c_preloaded_cnt);

            for (idx = 0; idx < c_preloaded_cnt; idx++) begin
                op   = c_op_mem[idx];
                addr = c_addr_mem[idx];
                data = c_data_mem[idx];

                if (op == "W" || op == "01" || op == "1") begin
                    cpu_write(addr, data, 4'hF);
                    $display("[%0t ns] [CPU C-EXEC] WRITE 0x%08h = 0x%08h", $time, addr, data);
                end else if (op == "P" || op == "POLL") begin
                    c_poll_active   = 1'b1;
                    c_poll_addr     = addr;
                    c_expected_data = data;
                    c_poll_count    = 32'h0;
                    matched         = 1'b0;

                    $display("[%0t ns] [CPU C-POLL] Polling register 0x%08h until data == 0x%08h...",
                             $time, addr, data);

                    for (p = 1; p <= max_polls; p++) begin
                        cpu_read(addr, rdata);
                        c_poll_count = p;
                        c_poll_rdata = rdata;
                        last_polled_data = rdata;
                        $display("[%0t ns] [CPU C-POLL #%0d] Read 0x%08h -> 0x%08h (Expected: 0x%08h)",
                                 $time, p, addr, rdata, data);
                        if (rdata === data) begin
                            matched        = 1'b1;
                            c_verify_match = 1'b1;
                            $display("[%0t ns] [CPU C-POLL PASS] Matched 0x%08h on poll #%0d!",
                                     $time, rdata, p);
                            break;
                        end
                        #(poll_interval);
                    end

                    c_poll_active = 1'b0;
                    if (!matched) begin
                        $display("[%0t ns] [CPU C-POLL FAIL] Timeout after %0d polls on 0x%08h (Last=0x%08h, Exp=0x%08h)",
                                 $time, max_polls, addr, rdata, data);
                        errors = errors + 1;
                    end
                end else if (op == "R" || op == "02" || op == "2") begin
                    cpu_read(addr, rdata);
                    c_poll_addr      = addr;
                    c_expected_data  = data;
                    c_poll_rdata     = rdata;
                    last_polled_data = rdata;
                    if (rdata === data) begin
                        c_verify_match = 1'b1;
                        $display("[%0t ns] [CPU C-VERIFY PASS] Read 0x%08h == 0x%08h (Match)",
                                 $time, addr, rdata);
                    end else begin
                        c_verify_match = 1'b0;
                        $display("[%0t ns] [CPU C-VERIFY FAIL] Read 0x%08h -> 0x%08h (Expected: 0x%08h)",
                                 $time, addr, rdata, data);
                        errors = errors + 1;
                    end
                end
            end

            c_test_active = 1'b0;
            c_test_done   = 1'b1;
            $display("[%0t ns] [CPU C-EXEC] Completed preloaded C test (errors=%0d).", $time, errors);
        end
    endtask

endinterface : cpu_bfm_if

`endif // CPU_BFM_IF_SV

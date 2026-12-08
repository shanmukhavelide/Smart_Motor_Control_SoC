// =============================================================================
// Smart ControlSoC - SoC Virtual Sequence Base
// =============================================================================

`ifndef SOC_VIRTUAL_SEQUENCE_SV
`define SOC_VIRTUAL_SEQUENCE_SV

class soc_virtual_sequence extends uvm_sequence;
    `uvm_object_utils(soc_virtual_sequence)
    `uvm_declare_p_sequencer(soc_virtual_sequencer)

    function new(string name = "soc_virtual_sequence");
        super.new(name);
    endfunction

    task body();
        `uvm_info(get_type_name(), "--------------------------------------------------", UVM_LOW)
        `uvm_info(get_type_name(), "Executing SoC Base Virtual Sequence...", UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("  UART      Sequencer: %s", (p_sequencer.uart_seqr      != null) ? "CONNECTED" : "NULL/PASSIVE"), UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("  GPIO      Sequencer: %s", (p_sequencer.gpio_seqr      != null) ? "CONNECTED" : "NULL/PASSIVE"), UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("  SPI       Sequencer: %s", (p_sequencer.spi_seqr       != null) ? "CONNECTED" : "NULL/PASSIVE"), UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("  PWM       Sequencer: %s", (p_sequencer.pwm_seqr       != null) ? "CONNECTED" : "NULL/PASSIVE"), UVM_LOW)
        `uvm_info(get_type_name(), $sformatf("  7-Segment Sequencer: %s", (p_sequencer.seven_seg_seqr != null) ? "CONNECTED" : "NULL/PASSIVE"), UVM_LOW)
        `uvm_info(get_type_name(), "Base initialization complete.", UVM_LOW)
        `uvm_info(get_type_name(), "--------------------------------------------------", UVM_LOW)
    endtask

endclass : soc_virtual_sequence

`endif // SOC_VIRTUAL_SEQUENCE_SV

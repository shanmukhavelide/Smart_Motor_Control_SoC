#!/bin/bash
# =============================================================================
# Smart Motor Control SoC - SoC-Level UVM Verification Runner (tb_soc_uvm_top)
# =============================================================================

set -e

export VCS_HOME=/home/student/snps_tools_target/vcs/U-2023.03
export VERDI_HOME=/home/student/snps_tools_target/verdi/U-2023.03-SP1
export SNPSLMD_LICENSE_FILE=27021@14.139.1.126
export PATH=$VCS_HOME/bin:$VERDI_HOME/bin:$PATH

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

TEST_NAME="soc_firmware_test"
RUN_ALL=0
EXTRA_ARGS=()

for arg in "$@"; do
    if [[ "$arg" == +UVM_TESTNAME=* ]]; then
        TEST_NAME="${arg#+UVM_TESTNAME=}"
    elif [[ "$arg" == "all" || "$arg" == "regression" ]]; then
        RUN_ALL=1
    elif [[ "$arg" == "soc_test" || "$arg" == "imem_dmem_test" || "$arg" == "uart_connectivity_test" || "$arg" == "timer_test" || "$arg" == "gpio_test" || "$arg" == "spi_test" || "$arg" == "seven_seg_test" || "$arg" == "pwm_test" || "$arg" == "tc_gpio_04_test" || "$arg" == "gpio_rollnum_poll_test" || "$arg" == "soc_firmware_test" ]]; then
        TEST_NAME="$arg"
    else
        EXTRA_ARGS+=("$arg")
    fi
done

# Rebuild RISC-V firmware if needed
make -C sw all

echo "=================================================================="
echo "   [1/2] Compiling SoC-Level UVM Testbench (tb_soc_uvm_top)       "
echo "=================================================================="
vcs -full64 -sverilog -timescale=1ns/1ps -ntb_opts uvm \
    -top tb_soc_uvm_top \
    -P "$VERDI_HOME/share/PLI/VCS/LINUX64/novas.tab" "$VERDI_HOME/share/PLI/VCS/LINUX64/pli.a" \
    +define+FSDB \
    -debug_access+all \
    -f tb/soc_uvm/filelist_soc_uvm.f \
    -l compile.log \
    -o simv_soc_uvm

echo ""
echo "=================================================================="
if [ "$RUN_ALL" -eq 1 ]; then
    ALL_TESTS=(
        "soc_test"
        "imem_dmem_test"
        "uart_connectivity_test"
        "timer_test"
        "gpio_test"
        "tc_gpio_04_test"
        "gpio_rollnum_poll_test"
        "spi_test"
        "seven_seg_test"
        "pwm_test"
        "soc_firmware_test"
    )
    echo "   [2/2] Running Complete UVM Regression (${#ALL_TESTS[@]} tests)       "
    echo "=================================================================="
    for t in "${ALL_TESTS[@]}"; do
        echo ""
        echo ">>> Executing UVM Test: $t <<<"
        ./simv_soc_uvm +UVM_TESTNAME="$t" -no_save "${EXTRA_ARGS[@]}"
    done
else
    echo "   [2/2] Running SoC UVM Test: $TEST_NAME                        "
    echo "=================================================================="
    ./simv_soc_uvm +UVM_TESTNAME="$TEST_NAME" -no_save -l sim.log "${EXTRA_ARGS[@]}"
fi

echo ""
echo "=================================================================="
echo "   SoC UVM Simulation Complete! FSDB Ready: tb_soc_uvm_top.fsdb  "
echo "=================================================================="

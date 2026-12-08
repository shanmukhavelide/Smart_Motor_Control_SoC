#!/bin/bash
# =============================================================================
# Launch Synopsys Verdi for Smart Motor Control SoC All-IP Waveforms
# Opens smart_controlsoc.fsdb with pre-configured IP groups (smart_controlsoc.rc)
# =============================================================================

export VCS_HOME=/home/student/snps_tools_target/vcs/U-2023.03
export VERDI_HOME=/home/student/snps_tools_target/verdi/U-2023.03-SP1
export SNPSLMD_LICENSE_FILE=27021@14.139.1.126
export PATH=$VCS_HOME/bin:$VERDI_HOME/bin:$PATH

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if [ ! -f "smart_controlsoc.fsdb" ]; then
    echo "ERROR: smart_controlsoc.fsdb not found! Please run ./run_vcs_sim.sh +RUN_ALL_TESTS first."
    exit 1
fi

echo "=================================================================="
echo "   Launching Synopsys Verdi with smart_controlsoc.fsdb            "
echo "   Loading All-IP Signal Groups : smart_controlsoc.rc             "
echo "=================================================================="

setsid verdi -ssf smart_controlsoc.fsdb -sswr smart_controlsoc.rc -nologo > /dev/null 2>&1 &

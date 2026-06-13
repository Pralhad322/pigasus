#!/bin/bash
# Interactive Vivado simulation script
# Opens Vivado GUI for waveform viewing

cd "$(dirname "$0")"

# Check if Vivado is in PATH
if ! command -v vivado &> /dev/null; then
    echo "ERROR: Vivado not found in PATH"
    echo "Please source Vivado settings first:"
    echo "  source /path/to/Xilinx/Vivado/2023.x/settings64.sh"
    exit 1
fi

# Run simulation in GUI mode
echo "Starting Vivado simulation..."
vivado -mode gui -source run_sim_gui.tcl

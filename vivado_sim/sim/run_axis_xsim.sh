#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$SCRIPT_DIR/xsim_axis_build"

mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

cat > files.prj <<'PRJ'
sv xil_defaultlib ../../src/struct_s.sv
sv xil_defaultlib ../../src/common_usr/hyper_pipe.sv
sv xil_defaultlib ../../src/common_usr/hyper_pipe_rst.sv
sv xil_defaultlib ../../src/common_usr/mul_hash.sv
sv xil_defaultlib ../../src/common_usr/acc_hash.sv
sv xil_defaultlib ../../src/common_usr/hashtable.sv
verilog xil_defaultlib ../../src/common_usr/FIFO2.v
sv xil_defaultlib ../../src/common_usr/unified_fifo.sv
sv xil_defaultlib ../../src/common_usr/unified_pkt_fifo.sv
sv xil_defaultlib ../../src/common_usr/pkt_almost_full.sv
sv xil_defaultlib ../../src/common_usr/pkt_almost_full_nogap.sv
sv xil_defaultlib ../../src/common_usr/pkt_data_shift.sv
sv xil_defaultlib ../../src/common_usr/traffic_manager.sv
sv xil_defaultlib ../../src/common_usr/channel_fifo.sv
sv xil_defaultlib ../../src/common_usr/fork_2.sv
sv xil_defaultlib ../../src/common_usr/rr_arbiter.sv
sv xil_defaultlib ../../src/common_usr/arb_2_wrapper.sv
sv xil_defaultlib ../../src/common_usr/rule_packer_128_512.sv
sv xil_defaultlib ../../src/common_usr/rule_packer_256_512.sv
sv xil_defaultlib ../../src/common_usr/rule_packer_32_512.sv
sv xil_defaultlib ../../src/common/st_adapter_512_256.sv
sv xil_defaultlib ../../src/common/st_adapter_512_128.sv
sv xil_defaultlib ../../src/common/st_adapter_512_64.sv
verilog xil_defaultlib ../../src/common/rom_2port.v
verilog xil_defaultlib ../../src/common/rom_2port_noreg.v
verilog xil_defaultlib ../../src/common/dc_fifo_wrapper_infill.v
verilog xil_defaultlib ../../src/common/dc_fifo_wrapper_infill_mlab.v
verilog xil_defaultlib ../../src/common/fifo_pkt_wrapper_infill.v
verilog xil_defaultlib ../../src/common/fifo_pkt_wrapper_infill_mlab.v
verilog xil_defaultlib ../../src/common/fifo_wrapper_infill.v
verilog xil_defaultlib ../../src/common/fifo_wrapper_infill_mlab.v
sv xil_defaultlib ../../src/fast_pattern_matcher/reduction_2t1.sv
sv xil_defaultlib ../../src/fast_pattern_matcher/first_filter.sv
sv xil_defaultlib ../../src/fast_pattern_matcher/hashtable_top.sv
sv xil_defaultlib ../../src/fast_pattern_matcher/frontend.sv
sv xil_defaultlib ../../src/fast_pattern_matcher/backend.sv
sv xil_defaultlib ../../src/fast_pattern_matcher/string_matcher.sv
sv xil_defaultlib ../../src/fast_pattern_matcher/string_matcher_wrapper.sv
sv xil_defaultlib ../../src/hw/fast_pm_axis_top.sv
sv xil_defaultlib ../../tb/tb_fast_pm_axis.sv
PRJ

cat > run.tcl <<'TCL'
run 1000us
quit
TCL

"/home/palhad/Xilinx/Vivado/2022.2/bin/xvlog" --relax -L uvm -i ../../src -prj files.prj
"/home/palhad/Xilinx/Vivado/2022.2/bin/xelab" --debug typical --relax --mt 8 \
    -L xil_defaultlib -L uvm -L unisims_ver -L unimacro_ver -L secureip \
    --snapshot tb_fast_pm_axis_behav xil_defaultlib.tb_fast_pm_axis

if [ -f xsim.dir/tb_fast_pm_axis_behav/xsim_script.tcl ]; then
    sed -i 's/ -autoloadwcfg//g' xsim.dir/tb_fast_pm_axis_behav/xsim_script.tcl
fi
"/home/palhad/Xilinx/Vivado/2022.2/bin/xsim" tb_fast_pm_axis_behav -tclbatch run.tcl -log simulate.log

# Batch simulation for the hardware-facing fast_pm_axis_top wrapper.
# Usage from vivado_sim/sim:
#   vivado -mode batch -source run_axis_batch.tcl

set project_name "fast_pm_axis_batch"
set project_dir "./project_axis_batch"
set part_name "xcu55c-fsvh2892-2L-e"

file delete -force $project_dir

create_project -force $project_name $project_dir -part $part_name

set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property include_dirs [list ../src] [current_fileset]

add_files -norecurse [list \
    ../src/struct_s.sv \
    ../src/common_usr/hyper_pipe.sv \
    ../src/common_usr/hyper_pipe_rst.sv \
    ../src/common_usr/mul_hash.sv \
    ../src/common_usr/acc_hash.sv \
    ../src/common_usr/hashtable.sv \
    ../src/common_usr/FIFO2.v \
    ../src/common_usr/unified_fifo.sv \
    ../src/common_usr/unified_pkt_fifo.sv \
    ../src/common_usr/pkt_almost_full.sv \
    ../src/common_usr/pkt_almost_full_nogap.sv \
    ../src/common_usr/pkt_data_shift.sv \
    ../src/common_usr/traffic_manager.sv \
    ../src/common_usr/channel_fifo.sv \
    ../src/common_usr/fork_2.sv \
    ../src/common_usr/rr_arbiter.sv \
    ../src/common_usr/arb_2_wrapper.sv \
    ../src/common_usr/rule_packer_128_512.sv \
    ../src/common_usr/rule_packer_256_512.sv \
    ../src/common_usr/rule_packer_32_512.sv \
    ../src/common/st_adapter_512_256.sv \
    ../src/common/st_adapter_512_128.sv \
    ../src/common/st_adapter_512_64.sv \
    ../src/common/rom_2port.v \
    ../src/common/rom_2port_noreg.v \
    ../src/common/dc_fifo_wrapper_infill.v \
    ../src/common/dc_fifo_wrapper_infill_mlab.v \
    ../src/common/fifo_pkt_wrapper_infill.v \
    ../src/common/fifo_pkt_wrapper_infill_mlab.v \
    ../src/common/fifo_wrapper_infill.v \
    ../src/common/fifo_wrapper_infill_mlab.v \
    ../src/fast_pattern_matcher/reduction_2t1.sv \
    ../src/fast_pattern_matcher/first_filter.sv \
    ../src/fast_pattern_matcher/hashtable_top.sv \
    ../src/fast_pattern_matcher/frontend.sv \
    ../src/fast_pattern_matcher/backend.sv \
    ../src/fast_pattern_matcher/string_matcher.sv \
    ../src/fast_pattern_matcher/string_matcher_wrapper.sv \
    ../src/hw/fast_pm_axis_top.sv \
]

add_files -fileset sim_1 -norecurse ../tb/tb_fast_pm_axis.sv

set_property top tb_fast_pm_axis [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {1000us} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.log_all_signals} -value {false} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.xsim.more_options} -value {-onfinish quit} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

launch_simulation
run all

close_sim
close_project

# First synthesis checkpoint for the XRT/Vitis-facing fast pattern matcher RTL
# kernel wrapper.
#
# Usage from vivado_sim/synth:
#   vivado -mode batch -source fast_pm_xrt_kernel_synth_u55c.tcl

set project_name "fast_pm_xrt_kernel_synth"
set project_dir "./project_fast_pm_xrt_kernel_synth"
set part_name "xcu55c-fsvh2892-2L-e"
set top_name "fast_pm_xrt_kernel"
set report_dir "./reports_xrt_kernel"

file delete -force $project_dir
file mkdir $report_dir

create_project -force $project_name $project_dir -part $part_name

set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property verilog_define {SYNTHESIS} [current_fileset]
set_property include_dirs [list ../src] [current_fileset]

add_files -fileset constrs_1 -norecurse fast_pm_axis_u55c.xdc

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
    ../src/hw/fast_pm_xrt_kernel.sv \
]

update_compile_order -fileset sources_1

synth_design -top $top_name -part $part_name -verilog_define SYNTHESIS

report_utilization -file $report_dir/fast_pm_xrt_kernel_utilization_synth.rpt
report_timing_summary -file $report_dir/fast_pm_xrt_kernel_timing_synth.rpt
report_clock_utilization -file $report_dir/fast_pm_xrt_kernel_clock_utilization_synth.rpt

write_checkpoint -force $report_dir/fast_pm_xrt_kernel_synth.dcp

puts "========================================"
puts "Fast PM XRT kernel synthesis checkpoint done."
puts "Reports:"
puts "  $report_dir/fast_pm_xrt_kernel_utilization_synth.rpt"
puts "  $report_dir/fast_pm_xrt_kernel_timing_synth.rpt"
puts "  $report_dir/fast_pm_xrt_kernel_clock_utilization_synth.rpt"
puts "========================================"

close_project

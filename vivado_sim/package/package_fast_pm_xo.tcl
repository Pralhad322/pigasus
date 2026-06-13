# Package the Pigasus fast pattern matcher RTL wrapper as a Vitis/XRT RTL
# kernel object.
#
# Usage:
#   source /home/palhad/Xilinx/Vitis/2022.2/settings64.sh
#   vivado -mode batch -source vivado_sim/package/package_fast_pm_xo.tcl
#
# Output:
#   vivado_sim/package/exports/fast_pm_xrt_kernel.xo

set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set src_dir    [file join $root_dir src]

set kernel_name "fast_pm_xrt_kernel"
set part_name   "xcu55c-fsvh2892-2L-e"
set work_dir    [file join $script_dir work_$kernel_name]
set ip_dir      [file join $script_dir ip_repo ${kernel_name}_1_0]
set export_dir  [file join $script_dir exports]
set xo_path     [file join $export_dir ${kernel_name}.xo]

file delete -force $work_dir
file delete -force $ip_dir
file mkdir $export_dir

create_project -force ${kernel_name}_package $work_dir -part $part_name
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property verilog_define {SYNTHESIS} [current_fileset]
set_property include_dirs [list $src_dir] [current_fileset]

set rtl_files [list \
    $src_dir/struct_s.sv \
    $src_dir/common_usr/hyper_pipe.sv \
    $src_dir/common_usr/hyper_pipe_rst.sv \
    $src_dir/common_usr/mul_hash.sv \
    $src_dir/common_usr/acc_hash.sv \
    $src_dir/common_usr/hashtable.sv \
    $src_dir/common_usr/FIFO2.v \
    $src_dir/common_usr/unified_fifo.sv \
    $src_dir/common_usr/unified_pkt_fifo.sv \
    $src_dir/common_usr/pkt_almost_full.sv \
    $src_dir/common_usr/pkt_almost_full_nogap.sv \
    $src_dir/common_usr/pkt_data_shift.sv \
    $src_dir/common_usr/traffic_manager.sv \
    $src_dir/common_usr/channel_fifo.sv \
    $src_dir/common_usr/fork_2.sv \
    $src_dir/common_usr/rr_arbiter.sv \
    $src_dir/common_usr/arb_2_wrapper.sv \
    $src_dir/common_usr/rule_packer_128_512.sv \
    $src_dir/common_usr/rule_packer_256_512.sv \
    $src_dir/common_usr/rule_packer_32_512.sv \
    $src_dir/common/st_adapter_512_256.sv \
    $src_dir/common/st_adapter_512_128.sv \
    $src_dir/common/st_adapter_512_64.sv \
    $src_dir/common/rom_2port.v \
    $src_dir/common/rom_2port_noreg.v \
    $src_dir/common/dc_fifo_wrapper_infill.v \
    $src_dir/common/dc_fifo_wrapper_infill_mlab.v \
    $src_dir/common/fifo_pkt_wrapper_infill.v \
    $src_dir/common/fifo_pkt_wrapper_infill_mlab.v \
    $src_dir/common/fifo_wrapper_infill.v \
    $src_dir/common/fifo_wrapper_infill_mlab.v \
    $src_dir/fast_pattern_matcher/reduction_2t1.sv \
    $src_dir/fast_pattern_matcher/first_filter.sv \
    $src_dir/fast_pattern_matcher/hashtable_top.sv \
    $src_dir/fast_pattern_matcher/frontend.sv \
    $src_dir/fast_pattern_matcher/backend.sv \
    $src_dir/fast_pattern_matcher/string_matcher.sv \
    $src_dir/fast_pattern_matcher/string_matcher_wrapper.sv \
    $src_dir/hw/fast_pm_axis_top.sv \
    $src_dir/hw/fast_pm_xrt_kernel.sv \
]

add_files -norecurse $rtl_files
update_compile_order -fileset sources_1
set_property top $kernel_name [current_fileset]

ipx::package_project \
    -root_dir $ip_dir \
    -vendor user.org \
    -library user \
    -taxonomy /UserIP \
    -import_files \
    -force

set core [ipx::current_core]
set_property name $kernel_name $core
set_property display_name "Pigasus Fast PM XRT Kernel" $core
set_property description "PCIe/XRT memory-mapped wrapper around the Pigasus fast pattern matcher" $core
set_property sdx_kernel true $core
set_property sdx_kernel_type rtl $core
set_property vitis_drc {ctrl_protocol ap_ctrl_hs} $core

foreach busif {s_axi_control m_axi_gmem} {
    set bus_obj [ipx::get_bus_interfaces $busif -of_objects $core]
    if {[llength $bus_obj] > 0} {
        ipx::associate_bus_interfaces -busif $busif -clock ap_clk $core
    }
}

ipx::update_checksums $core
ipx::save_core $core

set kernel_args [list \
    {pkt_data_base:1:0:m_axi_gmem:8:0x10:ulong} \
    {pkt_meta_base:1:1:m_axi_gmem:8:0x18:ulong} \
    {rule_out_base:1:2:m_axi_gmem:8:0x20:ulong} \
    {stats_out_base:1:3:m_axi_gmem:8:0x28:ulong} \
    {pkt_flits:0:4:s_axi_control:4:0x30:uint} \
    {max_rule_flits:0:5:s_axi_control:4:0x34:uint} \
    {drain_cycles:0:6:s_axi_control:4:0x38:uint} \
]

package_xo \
    -force \
    -xo_path $xo_path \
    -kernel_name $kernel_name \
    -ip_directory $ip_dir \
    -kernel_xml_args $kernel_args

puts "========================================"
puts "Packaged $kernel_name"
puts "XO: $xo_path"
puts "========================================"

close_project

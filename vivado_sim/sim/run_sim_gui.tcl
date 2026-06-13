# Vivado GUI Simulation Script for First Filter
# Opens simulation in GUI mode for waveform debugging

# Configuration
set project_name "first_filter_sim"
set project_dir "./project"
# Alveo U55C
set part_name "xcu55c-fsvh2892-2L-e"


# Clean previous project
file delete -force $project_dir

# Create project
create_project -force $project_name $project_dir -part $part_name

# Add source files - complete fast_pattern_matcher (local copies)
# Note: struct_s.sv is included via `include directive in source files
add_files -norecurse [list \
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
    ../src/common_usr/interface_debugger.sv \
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
]






# Add testbench
add_files -fileset sim_1 -norecurse ../tb/tb_frontend.sv

# Set top module for simulation
set_property top tb_frontend [get_filesets sim_1]

set_property top_lib xil_defaultlib [get_filesets sim_1]

# Update compile order
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# Set simulation properties
set_property -name {xsim.simulate.runtime} -value {1000us} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.log_all_signals} -value {false} -objects [get_filesets sim_1]

# Launch simulation (GUI will open)
puts "Launching simulation..."
launch_simulation

# Add key signals to waveform
add_wave {{/tb_frontend/clk}}
add_wave {{/tb_frontend/rst}}
add_wave {{/tb_frontend/cnt}}
add_wave {{/tb_frontend/addr}}

# Input packet signals
add_wave {{/tb_frontend/raw_pkt_data}}
add_wave {{/tb_frontend/raw_pkt_valid}}
add_wave {{/tb_frontend/raw_pkt_sop}}
add_wave {{/tb_frontend/raw_pkt_eop}}
add_wave {{/tb_frontend/raw_pkt_ready}}

# Metadata signals
add_wave {{/tb_frontend/meta_valid}}
add_wave {{/tb_frontend/meta_ready}}
add_wave {{/tb_frontend/meta_data}}

# String Matcher Wrapper internal - pkt_data_shift
add_wave {{/tb_frontend/sm_wrapper_inst/data_shift_inst/state}}
add_wave {{/tb_frontend/sm_wrapper_inst/data_shift_inst/proceed}}
add_wave {{/tb_frontend/sm_wrapper_inst/data_shift_inst/in_pkt_valid}}
add_wave {{/tb_frontend/sm_wrapper_inst/data_shift_inst/in_pkt_ready}}
add_wave {{/tb_frontend/sm_wrapper_inst/pkt_shift_valid}}
add_wave {{/tb_frontend/sm_wrapper_inst/pkt_shift_data}}

# String Matcher Wrapper - CDC path
add_wave {{/tb_frontend/sm_wrapper_inst/cdc_pkt_valid}}
add_wave {{/tb_frontend/sm_wrapper_inst/cdc_pkt_data}}

# String Matcher - Rule Output
add_wave {{/tb_frontend/sm_wrapper_inst/rule_valid}}
add_wave {{/tb_frontend/sm_wrapper_inst/rule_data}}
add_wave {{/tb_frontend/sm_wrapper_inst/rule_sop}}
add_wave {{/tb_frontend/sm_wrapper_inst/rule_eop}}

# Final outputs
add_wave {{/tb_frontend/out_pkt_valid}}
add_wave {{/tb_frontend/out_pkt_data}}
add_wave {{/tb_frontend/out_pkt_channel}}
add_wave {{/tb_frontend/out_usr_valid}}
add_wave {{/tb_frontend/out_usr_data}}
add_wave {{/tb_frontend/out_meta_valid}}
add_wave {{/tb_frontend/out_meta_channel}}

# Counters
add_wave {{/tb_frontend/pkt_count}}
add_wave {{/tb_frontend/total_usr_valid_count}}


# Restart simulation to capture waves from time 0
# This is necessary because add_wave was called after launch_simulation
restart

# Run for 10us to see initial results
run 10us

puts "========================================"
puts "Simulation ready - use GUI to continue"
puts "Commands: run 100us, run all, restart"
puts "========================================"

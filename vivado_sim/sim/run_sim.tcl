# Vivado Simulation Script for First Filter
# Usage: vivado -mode batch -source run_sim.tcl

# Configuration
set project_name "first_filter_sim"
set project_dir "./project"
# Alveo U55C
set part_name "xcu55c-fsvh2892-2L-e"



# Clean previous project
file delete -force $project_dir

# Create project
create_project -force $project_name $project_dir -part $part_name

# Add source files
add_files -norecurse [list \
    ../src/struct_s.sv \
    ../src/rom_2port.sv \
    ../src/hyper_pipe.sv \
    ../src/mul_hash.sv \
    ../src/acc_hash.sv \
    ../src/hashtable.sv \
    ../src/first_filter.sv \
    ../src/hashtable_top.sv \
    ../src/frontend.sv \
    ../src/pkt_data_shift.sv \
    ../src/st_adapter_512_256.sv \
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
set_property -name {xsim.simulate.log_all_signals} -value {true} -objects [get_filesets sim_1]

# Run simulation
puts "Starting simulation..."
launch_simulation

# Run simulation
run all

# Print completion message
puts "========================================"
puts "Simulation complete!"
puts "Check ../data/first_filter_output.log for results"
puts "========================================"

# Close simulation
close_sim
close_project

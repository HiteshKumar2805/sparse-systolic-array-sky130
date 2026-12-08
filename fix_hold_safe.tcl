# 1. Load Technology and Standard Cells
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd.tlef
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd_merged.lef

# 2. Load Timing Libraries
read_liberty /workspace/flow_out/objects/binary_libs/sky130hd/sky130_fd_sc_hd__tt_025C_1v80@12800135-1796494904-ed1652ed.blib

# 3. Load the HOLD-FIXED Database from before
read_db /workspace/build/artifacts/6_final_hold_fixed.odb

# 4. Load the Timing Constraints
read_sdc /workspace/flow_out/results/sky130hd/systolic_array/base/6_final.sdc

puts "Repairing hold timing (Round 2)..."
# Run repair_timing with max iterations to ensure NO violations are left
repair_timing -hold_margin 0.0 -hold -max_iterations 10 -max_passes 10

puts "Checking min (hold) timing..."
report_checks -path_delay min -fields {slew cap input_pins} -digits 3

puts "Writing final files..."
write_db /workspace/build/artifacts/6_final_hold_fixed2.odb
write_verilog /workspace/build/artifacts/6_final_hold_fixed2.v

puts "Done!"

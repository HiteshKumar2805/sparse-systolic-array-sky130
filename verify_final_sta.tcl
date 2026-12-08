# 1. Load Technology and Standard Cells
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd.tlef
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd_merged.lef

# 2. Load Timing Libraries (The compiled binary Liberty avoids the crash)
read_liberty /workspace/flow_out/objects/binary_libs/sky130hd/sky130_fd_sc_hd__tt_025C_1v80@12800135-1796494904-ed1652ed.blib

# 3. Load the FINAL Hold-Fixed Database
read_db /workspace/build/artifacts/6_final_hold_fixed.odb

# 4. Load the Timing Constraints (100 MHz clock)
read_sdc /workspace/flow_out/results/sky130hd/systolic_array/base/6_final.sdc

# 5. Report Setup Timing (Max Path Delay)
puts "\n========================================================="
puts "=== 1. SETUP TIMING (Max Delay) ==="
puts "========================================================="
report_tns
report_wns
report_worst_slack -max
report_checks -path_delay max -fields {slew cap input_pins} -digits 3

# 6. Report Hold Timing (Min Path Delay)
puts "\n========================================================="
puts "=== 2. HOLD TIMING (Min Delay) ==="
puts "========================================================="
report_worst_slack -min
report_checks -path_delay min -fields {slew cap input_pins} -digits 3

# 7. Check for Max Slew, Cap, and Fanout Violations
puts "\n========================================================="
puts "=== 3. MAX SLEW / CAP / FANOUT ==="
puts "========================================================="
report_check_types -max_slew -max_capacitance -max_fanout -violators

# 8. Power Report
puts "\n========================================================="
puts "=== 4. POWER ==="
puts "========================================================="
report_power

puts "\n========================================================="
puts "=== STA VERIFICATION COMPLETE ==="
puts "========================================================="

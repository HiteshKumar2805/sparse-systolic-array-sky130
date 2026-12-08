read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd.tlef
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd_merged.lef
read_db /workspace/flow_out/results/sky130hd/systolic_array/base/6_final.odb
read_liberty /OpenROAD-flow-scripts/flow/platforms/sky130hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib
read_sdc /workspace/flow_out/results/sky130hd/systolic_array/base/6_final.sdc

puts "Repairing hold timing..."
repair_timing -hold_margin 0.0 -hold
puts "Hold repair complete. Re-checking..."
report_checks -path_delay min

write_db /workspace/build/artifacts/6_final_hold_fixed.odb
write_verilog /workspace/build/artifacts/6_final_hold_fixed.v

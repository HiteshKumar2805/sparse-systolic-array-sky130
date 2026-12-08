read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd.tlef
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd_merged.lef
read_db /workspace/build/artifacts/6_final_hold_fixed2.odb
read_liberty /workspace/flow_out/objects/binary_libs/sky130hd/sky130_fd_sc_hd__tt_025C_1v80@12800135-1796494904-ed1652ed.blib
read_sdc /workspace/flow_out/results/sky130hd/systolic_array/base/6_final.sdc

puts "Checking Electromigration limits..."
analyze_power_grid -net VDD -em
analyze_power_grid -net VSS -em

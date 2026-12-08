#!/usr/bin/env bash
set -e
cd "$(dirname "$0")/.."
mkdir -p build
iverilog -g2012 -o build/sim \
  tb/icg_sim_model.v \
  tb/tb_systolic_array.v \
  rtl/icg.v \
  rtl/pe.v \
  rtl/meta_encoder.v \
  rtl/switch_network.v \
  rtl/systolic_array.v
vvp build/sim | tee build/sim.log
grep -q "ALL TESTS PASSED" build/sim.log || { echo "REGRESSION FAIL"; exit 1; }
echo "REGRESSION PASS"
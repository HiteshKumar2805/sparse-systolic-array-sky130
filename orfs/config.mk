export DESIGN_NAME      = systolic_array
export PLATFORM         = sky130hd
export DESIGN_HOME     ?= /workspace
export VERILOG_FILES    = $(DESIGN_HOME)/rtl/icg.v \
                          $(DESIGN_HOME)/rtl/pe.v \
                          $(DESIGN_HOME)/rtl/systolic_array.v
export SDC_FILE         = $(DESIGN_HOME)/orfs/constraint.sdc
export DIE_AREA         = 0 0 400 400
export CORE_AREA        = 10 10 390 390
export CLOCK_PORT       = clk
export CLOCK_PERIOD     = 10.0
export SYNTH_HDL_FILES  = $(VERILOG_FILES)
export SYNTH_EXTRA_ARGS = -DSYNTHESIS
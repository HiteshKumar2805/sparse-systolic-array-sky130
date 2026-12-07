// ICG — Sky130 cell instantiation.
// This file is read by BOTH iverilog (regression) and Yosys (ORFS synthesis).
// For iverilog: the sky130_fd_sc_hd__dlclkp_1 stub is resolved by a simulation
//   model we add to tb/icg_sim_model.v (see below).
// For Yosys in ORFS: the cell resolves to the real Sky130 ICG cell.
module icg (input clk, input en, output clk_gated);
    sky130_fd_sc_hd__dlclkp_1 u_dlclkp (
        .GATE(en),
        .CLK (clk),
        .GCLK(clk_gated)
    );
endmodule

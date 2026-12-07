// Behavioral ICG (simulation + generic synthesis).
// Sky130 cell mapping (sky130_fd_sc_hd__dlclkp_1) is inferred by Yosys
// during the OpenROAD flow from this latch+AND pattern.
module icg (input clk, input en, output clk_gated);
    reg en_latch;
    always @(negedge clk) en_latch <= en;
    assign clk_gated = clk & en_latch;
endmodule

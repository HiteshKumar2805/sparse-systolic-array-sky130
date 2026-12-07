// Behavioral ICG (simulation + generic synthesis).
// Sky130 cell mapping is handled inside the OpenROAD flow,
// where sky130_fd_sc_hd__dlclkp_1 is available from the PDK.
module icg (input clk, input en, output clk_gated);
    reg en_latch;
    always @(negedge clk) en_latch <= en;
    assign clk_gated = clk & en_latch;
endmodule

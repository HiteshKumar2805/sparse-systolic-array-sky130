`ifdef SYNTHESIS
module icg (input clk, input en, output clk_gated);
    sky130_fd_sc_hd__dlclkp_1 u_dlclkp (
        .GATE(en),
        .CLK (clk),
        .GCLK(clk_gated)
    );
endmodule
`else
module icg (input clk, input en, output clk_gated);
    // Simulation bypass — real ICG exercised only in synthesized netlist
    assign clk_gated = clk;
endmodule
`endif
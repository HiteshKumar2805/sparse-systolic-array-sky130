// Simulation-only model of the Sky130 ICG cell.
// The real cell is in sky130_fd_sc_hd__dlclkp_1; this stub has identical
// functional behavior (latch + AND with glitch-free enable).
module sky130_fd_sc_hd__dlclkp_1 (input GATE, input CLK, output GCLK);
    reg en_latch;
    always @(negedge CLK) en_latch <= GATE;
    assign GCLK = CLK & en_latch;
endmodule

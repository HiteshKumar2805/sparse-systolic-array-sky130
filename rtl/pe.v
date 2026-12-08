// ============================================================================
//  pe.v  —  Processing Element for 2:4-compressed weight-stationary systolic
//           array with zero-skip integrated clock gating (ICG).
//
//  Role in the array:
//    - Each PE stores ONE weight (either a non-zero from the 2:4 group's
//      compressed pair, or a zero placeholder for a gated slot).
//    - The activation input is pre-routed by the switch network in
//      systolic_array.v. Gated PEs receive act_in = 0.
//    - mac_en = (w_reg != 0) controls:
//        * operand isolation on the multiplier
//        * the ICG that gates the multiplier pipeline register
//    - The accumulator (psum_out) is ALWAYS clocked — it must hold state
//      between valid pulses; gating it would lose accumulated values.
//
//  Pipeline depth (per PE):
//    cycle 0 : act_in captured in act_out, weight captured on load,
//              prod computed combinationally
//    cycle 1 : mult_reg captures prod (ICG-gated by mac_en)
//              psum_delay captures psum_in (if valid), valid_d1 <= valid_in
//    cycle 2 : psum_out <= psum_delay + mult_eff (if valid_d1)
//              psum_valid_out <= valid_d1
//
//  For PE(0,j) the psum_in is 0 and psum_valid_in is row_valid[0], so the
//  first-stage sum degrades to just mult_eff. Downstream PEs see the full
//  accumulation of upstream terms.
// ============================================================================

module pe #(
    parameter W    = 8,     // weight / activation width
    parameter ACCW = 16     // accumulator width
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             load,

    // Weight port (single weight — compressed pair lives across two PEs)
    input  wire [W-1:0]     w_in,

    // Activation port (pre-routed by switch network; 0 for gated slots)
    input  wire [W-1:0]     act_in,

    // Partial-sum port (from PE to the left; 0 / row_valid for j=0)
    input  wire [ACCW-1:0]  psum_in,
    input  wire             psum_valid_in,

    // Outputs to PE below / to the right
    output reg  [W-1:0]     act_out,
    output reg  [ACCW-1:0]  psum_out,
    output reg              psum_valid_out
);

    // ------------------------------------------------------------------------
    // Weight register — held stationary after load
    // ------------------------------------------------------------------------
    reg [W-1:0] w_reg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)    w_reg <= {W{1'b0}};
        else if (load) w_reg <= w_in;
    end

    // ------------------------------------------------------------------------
    // mac_en — the zero-skip signal. Static after load.
    //   mac_en = 0  →  PE holds a zero weight (a "gated slot" in its 2:4
    //                  group); multiplier is idle, ICG stops its clock,
    //                  operand isolation forces prod = 0.
    //   mac_en = 1  →  PE holds a real (compressed) weight; multiplier
    //                  runs normally.
    // ------------------------------------------------------------------------
    wire mac_en = (w_reg != {W{1'b0}});

    // ------------------------------------------------------------------------
    // Operand isolation — prevent the multiplier from toggling when idle
    // ------------------------------------------------------------------------
    wire [W-1:0]    a_iso = mac_en ? act_in : {W{1'b0}};
    wire [W-1:0]    b_iso = mac_en ? w_reg  : {W{1'b0}};
    wire [ACCW-1:0] prod  = a_iso * b_iso;      // 8x8 → 16-bit

    // ------------------------------------------------------------------------
    // ICG — gate the multiplier pipeline register's clock
    //   During simulation the ICG is bypassed by tb/icg_sim_model.v; during
    //   synthesis rtl/icg.v instantiates the Sky130 dlclkp cell directly, so
    //   the final layout contains real physical ICG cells.
    // ------------------------------------------------------------------------
    wire mult_clk;
    icg u_icg_mult (
        .clk       (clk),
        .en        (mac_en),
        .clk_gated (mult_clk)
    );

    reg [ACCW-1:0] mult_reg;
    always @(posedge mult_clk or negedge rst_n) begin
        if (!rst_n) mult_reg <= {ACCW{1'b0}};
        else        mult_reg <= prod;
    end

    // mult_eff: force 0 when the PE is gated, so the adder doesn't see a
    // stale value. (With operand isolation, prod is already 0; the AND here
    // is belt-and-braces in case ICG behaviour differs between sim and synth.)
    wire [ACCW-1:0] mult_eff = mac_en ? mult_reg : {ACCW{1'b0}};

    // ------------------------------------------------------------------------
    // Activation pipeline — ALWAYS clocked (act must propagate downward)
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) act_out <= {W{1'b0}};
        else        act_out <= act_in;
    end

    // ------------------------------------------------------------------------
    // Partial-sum pipeline — 2 stages, valid-aligned
    //   Stage 1: capture psum_in when valid
    //   Stage 2: add mult_eff, output
    // The accumulator flops are NOT ICG-gated: they must hold state between
    // valid pulses. ICG savings come from the multiplier register only.
    // ------------------------------------------------------------------------
    reg [ACCW-1:0] psum_delay;
    reg            valid_d1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            psum_delay <= {ACCW{1'b0}};
            valid_d1   <= 1'b0;
        end else begin
            if (psum_valid_in) psum_delay <= psum_in;
            valid_d1 <= psum_valid_in;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            psum_out       <= {ACCW{1'b0}};
            psum_valid_out <= 1'b0;
        end else begin
            if (valid_d1) psum_out <= psum_delay + mult_eff;
            psum_valid_out <= valid_d1;
        end
    end

endmodule
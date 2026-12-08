// ============================================================================
//  switch_network.v  —  2:4 activation router
//
//  Given the 4 skewed activations for one row (act[0..3]) and the row's
//  2-bit/3-bit metadata, route activations to the 4 physical PE columns:
//
//    Column 0 receives act at the position where w0 landed (from meta).
//    Column 1 receives act at the position where w1 landed.
//    Columns 2, 3 (or whichever are gated) receive 0.
//
//  BUT — the PEs are physically laid out as 4 columns. To keep the
//  datapath unchanged we route activations so that the "active" PEs
//  (those that received non-zero compressed weights) get the correct
//  activation, and the "gated" PEs get act = 0.
//
//  Column assignment follows the metadata encoding from meta_encoder.v:
//    meta=000 → active columns (0,1), gated (2,3)
//    meta=001 → active columns (0,2), gated (1,3)
//    meta=010 → active columns (0,3), gated (1,2)
//    meta=011 → active columns (1,2), gated (0,3)
//    meta=100 → active columns (1,3), gated (0,2)
//    meta=101 → active columns (2,3), gated (0,1)
//
//  The weight-loader in systolic_array.v places the compressed weights
//  into the SAME physical columns selected by meta, so the pair (weights,
//  activations) always lines up inside the array.
// ============================================================================

module switch_network #(
    parameter W = 8
) (
    input  wire [4*W-1:0] act_in,   // {a3, a2, a1, a0}
    input  wire [2:0]     meta,
    output wire [4*W-1:0] act_out   // {c3, c2, c1, c0}, c_i = routed activation
);

    wire [W-1:0] a0 = act_in[0*W +: W];
    wire [W-1:0] a1 = act_in[1*W +: W];
    wire [W-1:0] a2 = act_in[2*W +: W];
    wire [W-1:0] a3 = act_in[3*W +: W];

    reg [W-1:0] c0, c1, c2, c3;

    always @(*) begin
        // Safe defaults
        c0 = {W{1'b0}};
        c1 = {W{1'b0}};
        c2 = {W{1'b0}};
        c3 = {W{1'b0}};

        case (meta)
            3'b000: begin             // active (0,1)
                c0 = a0; c1 = a1;
            end
            3'b001: begin             // active (0,2)
                c0 = a0; c2 = a2;
            end
            3'b010: begin             // active (0,3)
                c0 = a0; c3 = a3;
            end
            3'b011: begin             // active (1,2)
                c1 = a1; c2 = a2;
            end
            3'b100: begin             // active (1,3)
                c1 = a1; c3 = a3;
            end
            3'b101: begin             // active (2,3)
                c2 = a2; c3 = a3;
            end
            default: begin
                c0 = {W{1'b0}};
                c1 = {W{1'b0}};
                c2 = {W{1'b0}};
                c3 = {W{1'b0}};
            end
        endcase
    end

    assign act_out = {c3, c2, c1, c0};

endmodule
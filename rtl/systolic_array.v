// ============================================================================
//  systolic_array.v  —  4x4 weight-stationary systolic array with
//                       PER-ROW 2:4 compressed sparsity + zero-skip ICG
// ============================================================================

module systolic_array #(
    parameter M = 4, K = 4, W = 8, ACCW = 16
) (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              load,
    input  wire [M*K*W-1:0]  w_in,
    input  wire [M*3-1:0]    meta_in,
    input  wire [K*W-1:0]    act_in,
    input  wire              act_valid_in,
    output wire [M*ACCW-1:0] c_out,
    output wire [M-1:0]      c_valid_out
);
    genvar i, j;
    integer k;

    // ------------------------------------------------------------------------
    // 1. Per-row compression
    // ------------------------------------------------------------------------
    wire [W-1:0] comp_w0   [0:M-1];
    wire [W-1:0] comp_w1   [0:M-1];
    wire [2:0]   comp_meta [0:M-1];
    wire         comp_ok   [0:M-1];

    generate
        for (i = 0; i < M; i = i + 1) begin : g_enc
            meta_encoder #(.W(W)) u_enc (
                .w_group (w_in[i*K*W +: K*W]),
                .w0_out  (comp_w0[i]),
                .w1_out  (comp_w1[i]),
                .meta    (comp_meta[i]),
                .ok      (comp_ok[i])
            );
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 2. Per-row compressed weight placement (reg, not wire)
    // ------------------------------------------------------------------------
    reg [W-1:0] w_placed [0:M-1][0:K-1];

    generate
        for (i = 0; i < M; i = i + 1) begin : g_wpl
            integer kk;
            always @(*) begin
                for (kk = 0; kk < K; kk = kk + 1)
                    w_placed[i][kk] = {W{1'b0}};

                case (comp_meta[i])
                    3'b000: begin w_placed[i][0] = comp_w0[i]; w_placed[i][1] = comp_w1[i]; end
                    3'b001: begin w_placed[i][0] = comp_w0[i]; w_placed[i][2] = comp_w1[i]; end
                    3'b010: begin w_placed[i][0] = comp_w0[i]; w_placed[i][3] = comp_w1[i]; end
                    3'b011: begin w_placed[i][1] = comp_w0[i]; w_placed[i][2] = comp_w1[i]; end
                    3'b100: begin w_placed[i][1] = comp_w0[i]; w_placed[i][3] = comp_w1[i]; end
                    3'b101: begin w_placed[i][2] = comp_w0[i]; w_placed[i][3] = comp_w1[i]; end
                    default: ;
                endcase
            end
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 3. Activation skew (2j-cycle delay per column)
    // ------------------------------------------------------------------------
    wire [W-1:0] act_col   [0:K-1];
    wire         act_col_v [0:K-1];

    generate
        for (j = 0; j < K; j = j + 1) begin : g_skew
            if (j == 0) begin : g0
                assign act_col[j]   = act_in[0 +: W];
                assign act_col_v[j] = act_valid_in;
            end else begin : gj
                localparam DEPTH = 2*j;
                reg [W-1:0] sreg [0:DEPTH-1];
                reg         vreg [0:DEPTH-1];
                integer kk;
                always @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        for (kk = 0; kk < DEPTH; kk = kk + 1) begin
                            sreg[kk] <= {W{1'b0}};
                            vreg[kk] <= 1'b0;
                        end
                    end else begin
                        sreg[0] <= act_in[j*W +: W];
                        vreg[0] <= act_valid_in;
                        for (kk = 1; kk < DEPTH; kk = kk + 1) begin
                            sreg[kk] <= sreg[kk-1];
                            vreg[kk] <= vreg[kk-1];
                        end
                    end
                end
                assign act_col[j]   = sreg[DEPTH-1];
                assign act_col_v[j] = vreg[DEPTH-1];
            end
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 4. Vertical activation bus (unrouted) — parallel to PE column
    // ------------------------------------------------------------------------
    wire [W-1:0] act_bus   [0:M-1][0:K-1];
    wire         act_bus_v [0:M-1][0:K-1];

    generate
        for (j = 0; j < K; j = j + 1) begin : g_bus_col
            assign act_bus[0][j]   = act_col[j];
            assign act_bus_v[0][j] = act_col_v[j];

            for (i = 1; i < M; i = i + 1) begin : g_bus_row
                reg [W-1:0] bus_reg;
                reg         bus_v_reg;
                always @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        bus_reg   <= {W{1'b0}};
                        bus_v_reg <= 1'b0;
                    end else begin
                        bus_reg   <= act_bus[i-1][j];
                        bus_v_reg <= act_bus_v[i-1][j];
                    end
                end
                assign act_bus[i][j]   = bus_reg;
                assign act_bus_v[i][j] = bus_v_reg;
            end
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 5. Per-row switch network — routes act_bus[i] to act_routed[i]
    // ------------------------------------------------------------------------
    wire [K*W-1:0] act_routed [0:M-1];

    generate
        for (i = 0; i < M; i = i + 1) begin : g_switch
            wire [K*W-1:0] bus_packed = {
                act_bus[i][3], act_bus[i][2],
                act_bus[i][1], act_bus[i][0]
            };
            switch_network #(.W(W)) u_switch (
                .act_in  (bus_packed),
                .meta    (comp_meta[i]),
                .act_out (act_routed[i])
            );
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 6. Row-direction valid
    // ------------------------------------------------------------------------
    reg [M-1:0] row_vld_sr;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) row_vld_sr <= {M{1'b0}};
        else        row_vld_sr <= {row_vld_sr[M-2:0], act_valid_in};
    end

    wire [M-1:0] row_valid;
    assign row_valid[0] = act_valid_in;
    generate
        for (i = 1; i < M; i = i + 1) begin : g_rv
            assign row_valid[i] = row_vld_sr[i-1];
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 7. PE grid
    // ------------------------------------------------------------------------
    wire [W-1:0]    act_w  [0:M-1][0:K-1];
    wire [ACCW-1:0] psum_w [0:M-1][0:K-1];
    wire            psum_v [0:M-1][0:K-1];

    generate
        for (i = 0; i < M; i = i + 1) begin : g_row
            for (j = 0; j < K; j = j + 1) begin : g_col
                wire [W-1:0]    pe_act_in;
                wire [ACCW-1:0] pe_psum_in;
                wire            pe_psum_valid;

                assign pe_act_in = act_routed[i][j*W +: W];

                if (j == 0) begin
                    assign pe_psum_in    = {ACCW{1'b0}};
                    assign pe_psum_valid = row_valid[i];
                end else begin
                    assign pe_psum_in    = psum_w[i][j-1];
                    assign pe_psum_valid = psum_v[i][j-1];
                end

                pe #(.W(W), .ACCW(ACCW)) u_pe (
                    .clk            (clk),
                    .rst_n          (rst_n),
                    .load           (load),
                    .w_in           (w_placed[i][j]),
                    .act_in         (pe_act_in),
                    .psum_in        (pe_psum_in),
                    .psum_valid_in  (pe_psum_valid),
                    .act_out        (act_w[i][j]),
                    .psum_out       (psum_w[i][j]),
                    .psum_valid_out (psum_v[i][j])
                );
            end
        end
    endgenerate

    // ------------------------------------------------------------------------
    // 8. Outputs
    // ------------------------------------------------------------------------
    generate
        for (i = 0; i < M; i = i + 1) begin : g_out
            assign c_out[i*ACCW +: ACCW] = psum_w[i][K-1];
            assign c_valid_out[i]        = psum_v[i][K-1];
        end
    endgenerate

endmodule

// ============================================================================
// meta_encoder — inlined into systolic_array.v for ORFS compatibility
// ============================================================================
// ============================================================================
//  meta_encoder.v  —  Offline 2:4 weight compression
//
//  Given a 2:4 group of 4 weights (exactly 2 non-zeros), produce:
//    - w0, w1   : the two non-zero weights (in position order)
//    - meta[2:0]: which of the 4 positions the pair came from
//
//  Metadata encoding (NVIDIA Ampere convention, C(4,2)=6 combinations):
//    3'b000 -> (pos0=0, pos1=1)
//    3'b001 -> (pos0=0, pos1=2)
//    3'b010 -> (pos0=0, pos1=3)
//    3'b011 -> (pos0=1, pos1=2)
//    3'b100 -> (pos0=1, pos1=3)
//    3'b101 -> (pos0=2, pos1=3)
//    3'b110, 3'b111 -> unused (reserved for future full-skip modes)
//
//  This is a combinational helper. It is NOT instantiated in the systolic
//  datapath — it runs once, offline, during weight loading. In a real
//  system it would live in the weight-load front end; for this project it
//  is exercised by the testbench and the Python golden model.
// ============================================================================

module meta_encoder #(
    parameter W = 8
) (
    input  wire [4*W-1:0] w_group,   // {w3, w2, w1, w0}, w0 in LSBs
    output reg  [W-1:0]   w0_out,    // first non-zero (lower position)
    output reg  [W-1:0]   w1_out,    // second non-zero (higher position)
    output reg  [2:0]     meta,
    output reg            ok         // 1 if exactly 2 non-zeros, 0 otherwise
);

    wire [W-1:0] w0 = w_group[0*W +: W];
    wire [W-1:0] w1 = w_group[1*W +: W];
    wire [W-1:0] w2 = w_group[2*W +: W];
    wire [W-1:0] w3 = w_group[3*W +: W];

    wire [3:0] nz = {w3 != 0, w2 != 0, w1 != 0, w0 != 0};

    // Case on the 4-bit non-zero mask. Only 6 patterns are legal 2:4.
    always @(*) begin
        // Defaults
        w0_out = {W{1'b0}};
        w1_out = {W{1'b0}};
        meta   = 3'b000;
        ok     = 1'b0;

        case (nz)
            // positions (0,1)
            4'b0011: begin
                w0_out = w0; w1_out = w1;
                meta   = 3'b000; ok = 1'b1;
            end
            // positions (0,2)
            4'b0101: begin
                w0_out = w0; w1_out = w2;
                meta   = 3'b001; ok = 1'b1;
            end
            // positions (0,3)
            4'b1001: begin
                w0_out = w0; w1_out = w3;
                meta   = 3'b010; ok = 1'b1;
            end
            // positions (1,2)
            4'b0110: begin
                w0_out = w1; w1_out = w2;
                meta   = 3'b011; ok = 1'b1;
            end
            // positions (1,3)
            4'b1010: begin
                w0_out = w1; w1_out = w3;
                meta   = 3'b100; ok = 1'b1;
            end
            // positions (2,3)
            4'b1100: begin
                w0_out = w2; w1_out = w3;
                meta   = 3'b101; ok = 1'b1;
            end
            default: begin
                // Invalid 2:4 pattern (nz is not exactly 2 bits set)
                w0_out = {W{1'b0}};
                w1_out = {W{1'b0}};
                meta   = 3'b000;
                ok     = 1'b0;
            end
        endcase
    end

endmodule
// ============================================================================
// switch_network — inlined into systolic_array.v for ORFS compatibility
// ============================================================================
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
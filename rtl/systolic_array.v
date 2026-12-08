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

module systolic_array #(
    parameter M = 4, K = 4, W = 8, ACCW = 16
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire              load,
    input  wire [M*K*W-1:0]  w_in,
    input  wire [K*W-1:0]    act_in,
    input  wire              act_valid_in,
    output wire [M*ACCW-1:0] c_out,
    output wire [M-1:0]      c_valid_out
);
    genvar i, j;
    integer k;

    // ------------------------------------------------------------------
    // Activation skew: column j delayed by 2*j cycles
    // Depth-0 column passes through combinationally
    // ------------------------------------------------------------------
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
                always @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        for (k = 0; k < DEPTH; k = k + 1) begin
                            sreg[k] <= {W{1'b0}};
                            vreg[k] <= 1'b0;
                        end
                    end else begin
                        sreg[0] <= act_in[j*W +: W];
                        vreg[0] <= act_valid_in;
                        for (k = 1; k < DEPTH; k = k + 1) begin
                            sreg[k] <= sreg[k-1];
                            vreg[k] <= vreg[k-1];
                        end
                    end
                end
                assign act_col[j]   = sreg[DEPTH-1];
                assign act_col_v[j] = vreg[DEPTH-1];
            end
        end
    endgenerate

    // ------------------------------------------------------------------
    // Row-direction valid: row i delayed by i cycles from act_valid_in
    // (activations enter row i one cycle after row i-1 in the array)
    // ------------------------------------------------------------------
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

    // ------------------------------------------------------------------
    // PE grid
    // ------------------------------------------------------------------
    wire [W-1:0]    act_w  [0:M-1][0:K-1];
    wire [ACCW-1:0] psum_w [0:M-1][0:K-1];
    wire            psum_v [0:M-1][0:K-1];

    generate
        for (i = 0; i < M; i = i + 1) begin : g_row
            for (j = 0; j < K; j = j + 1) begin : g_col
                wire [W-1:0]    pe_act_in;
                wire [ACCW-1:0] pe_psum_in;
                wire            pe_psum_valid;

                if (i == 0) assign pe_act_in = act_col[j];
                else        assign pe_act_in = act_w[i-1][j];

                if (j == 0) begin
                    assign pe_psum_in    = {ACCW{1'b0}};
                    assign pe_psum_valid = row_valid[i];
                end else begin
                    assign pe_psum_in    = psum_w[i][j-1];
                    assign pe_psum_valid = psum_v[i][j-1];
                end

                pe #(.W(W), .ACCW(ACCW)) u_pe (
                    .clk(clk), .rst_n(rst_n), .load(load),
                    .w_in(w_in[(i*K+j)*W +: W]),
                    .act_in(pe_act_in),
                    .psum_in(pe_psum_in),
                    .psum_valid_in(pe_psum_valid),
                    .act_out(act_w[i][j]),
                    .psum_out(psum_w[i][j]),
                    .psum_valid_out(psum_v[i][j])
                );
            end
        end
    endgenerate

    // ------------------------------------------------------------------
    // Outputs
    // ------------------------------------------------------------------
    generate
        for (i = 0; i < M; i = i + 1) begin : g_out
            assign c_out[i*ACCW +: ACCW] = psum_w[i][K-1];
            assign c_valid_out[i]        = psum_v[i][K-1];
        end
    endgenerate
endmodule
module pe #(parameter W = 8, parameter ACCW = 16) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             load,
    input  wire [W-1:0]     w_in,
    input  wire [W-1:0]     act_in,
    input  wire [ACCW-1:0]  psum_in,
    input  wire             psum_valid_in,
    output reg  [W-1:0]     act_out,
    output reg  [ACCW-1:0]  psum_out,
    output reg              psum_valid_out
);
    reg  [W-1:0] w_reg;
    wire         mac_en = (w_reg != {W{1'b0}});

    // Operand isolation: zero-weight PEs compute 0, no toggling into multiplier
    wire [W-1:0]    a_iso = mac_en ? act_in : {W{1'b0}};
    wire [W-1:0]    b_iso = mac_en ? w_reg  : {W{1'b0}};
    wire [ACCW-1:0] prod  = a_iso * b_iso;

    // ICG-gated multiplier pipeline register
    wire mult_clk;
    icg u_icg_mult (.clk(clk), .en(mac_en), .clk_gated(mult_clk));

    reg [ACCW-1:0] mult_reg;
    always @(posedge mult_clk or negedge rst_n) begin
        if (!rst_n) mult_reg <= {ACCW{1'b0}};
        else        mult_reg <= prod;
    end
    wire [ACCW-1:0] mult_eff = mac_en ? mult_reg : {ACCW{1'b0}};

    // Weight register (permanent after load)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)    w_reg <= {W{1'b0}};
        else if (load) w_reg <= w_in;
    end

    // Activation pipeline — always clocked, 1 register
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) act_out <= {W{1'b0}};
        else        act_out <= act_in;
    end

    // Partial-sum pipeline: 2-stage (delay + accumulate), valid aligned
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
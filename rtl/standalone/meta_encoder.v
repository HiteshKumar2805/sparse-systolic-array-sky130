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
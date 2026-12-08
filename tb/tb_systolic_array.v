`timescale 1ns/1ps
module tb_systolic_array;

    reg         clk, rst_n, load;
    reg [127:0] w_in;          // 16 weights x 8 bits
    reg [11:0]  meta_in;       // 4 rows x 3 bits (informational; array derives its own)
    reg [31:0]  act_in;        // 4 activations x 8 bits
    reg         act_valid_in;

    wire [63:0] c_out;         // 4 accumulators x 16 bits
    wire [3:0]  c_valid_out;

    systolic_array dut (
        .clk(clk), .rst_n(rst_n), .load(load),
        .w_in(w_in),
        .meta_in(meta_in),
        .act_in(act_in),
        .act_valid_in(act_valid_in),
        .c_out(c_out),
        .c_valid_out(c_valid_out)
    );

    always #5 clk = ~clk;

    // -----------------------------------------------------------------------
    // Test data — same 2:4 sparse matrix as before
    // -----------------------------------------------------------------------
    reg [7:0]  W [0:3][0:3];
    reg [7:0]  A [0:3];
    reg [15:0] C_exp [0:3];
    reg [15:0] C_cap [0:3];
    reg [3:0]  C_done;
    integer    i, j, cyc, errors;

    // Expected metadata per row (for internal verification)
    reg [2:0]  meta_exp [0:3];
    reg [7:0]  comp_w0_exp [0:3];
    reg [7:0]  comp_w1_exp [0:3];

    initial begin
        $dumpfile("build/dump.vcd");
        $dumpvars(0, tb_systolic_array);
    end
    initial begin
        clk = 0; rst_n = 0; load = 0;
        w_in = 0; meta_in = 0; act_in = 0; act_valid_in = 0;
        C_done = 0; errors = 0;

        // 2:4 sparse weights (exactly 2 zeros per row)
        W[0][0]=3; W[0][1]=0; W[0][2]=0; W[0][3]=5;   // positions (0,3) -> meta=010
        W[1][0]=0; W[1][1]=7; W[1][2]=2; W[1][3]=0;   // positions (1,2) -> meta=011
        W[2][0]=1; W[2][1]=0; W[2][2]=4; W[2][3]=0;   // positions (0,2) -> meta=001
        W[3][0]=0; W[3][1]=6; W[3][2]=0; W[3][3]=8;   // positions (1,3) -> meta=100
        A[0]=1; A[1]=2; A[2]=3; A[3]=4;

        // Expected metadata and compressed weights (mirror meta_encoder logic)
        meta_exp[0] = 3'b010; comp_w0_exp[0] = 3; comp_w1_exp[0] = 5;
        meta_exp[1] = 3'b011; comp_w0_exp[1] = 7; comp_w1_exp[1] = 2;
        meta_exp[2] = 3'b001; comp_w0_exp[2] = 1; comp_w1_exp[2] = 4;
        meta_exp[3] = 3'b100; comp_w0_exp[3] = 6; comp_w1_exp[3] = 8;

        // Golden model: full matrix-vector product
        for (i = 0; i < 4; i = i + 1) begin
            C_exp[i] = 0;
            for (j = 0; j < 4; j = j + 1)
                C_exp[i] = C_exp[i] + A[j] * W[i][j];
            $display("Golden C[%0d] = %0d", i, C_exp[i]);
        end

        // Pack weights for the array (raw form, encoder does the compression)
        for (i = 0; i < 4; i = i + 1)
            for (j = 0; j < 4; j = j + 1)
                w_in[(i*4+j)*8 +: 8] = W[i][j];

        // Pack expected metadata into meta_in (informational; array rederives)
        for (i = 0; i < 4; i = i + 1)
            meta_in[i*3 +: 3] = meta_exp[i];

        // -----------------------------------------------------------------------
        // Reset
        // -----------------------------------------------------------------------
        repeat(3) @(negedge clk);
        rst_n = 1;
        @(negedge clk);

        // -----------------------------------------------------------------------
        // Load weights
        // -----------------------------------------------------------------------
        load = 1;
        @(negedge clk);
        load = 0;
        @(negedge clk);

        // -----------------------------------------------------------------------
        // Verify internal compression matches expectation
        // -----------------------------------------------------------------------
        $display("\n=== Internal compression check ===");
        for (i = 0; i < 4; i = i + 1) begin
            $display("Row %0d: comp_meta=%b (exp %b), w0=%0d (exp %0d), w1=%0d (exp %0d)",
                     i,
                     dut.comp_meta[i], meta_exp[i],
                     dut.comp_w0[i],   comp_w0_exp[i],
                     dut.comp_w1[i],   comp_w1_exp[i]);
            if (dut.comp_meta[i] !== meta_exp[i] ||
                dut.comp_w0[i]   !== comp_w0_exp[i] ||
                dut.comp_w1[i]   !== comp_w1_exp[i]) begin
                $display("*** FAIL: row %0d compression mismatch", i);
                errors = errors + 1;
            end
        end

        // -----------------------------------------------------------------------
        // Drive one activation vector
        // -----------------------------------------------------------------------
        act_in       = {A[3], A[2], A[1], A[0]};
        act_valid_in = 1;
        @(negedge clk);
        act_valid_in = 0;
        act_in       = 0;

        // -----------------------------------------------------------------------
        // Capture outputs
        // -----------------------------------------------------------------------
        for (cyc = 0; cyc < 60 && (&C_done == 0); cyc = cyc + 1) begin
            @(negedge clk);
            for (i = 0; i < 4; i = i + 1) begin
                if (c_valid_out[i] && !C_done[i]) begin
                    C_cap[i]  = c_out[i*16 +: 16];
                    C_done[i] = 1;
                    $display("Cycle %0d: captured C[%0d] = %0d", cyc, i, C_cap[i]);
                end
            end
        end

        // -----------------------------------------------------------------------
        // Compare final outputs
        // -----------------------------------------------------------------------
        $display("\n=== Final output check ===");
        for (i = 0; i < 4; i = i + 1) begin
            if (C_cap[i] !== C_exp[i]) begin
                $display("*** FAIL: C[%0d] = %0d, expected %0d", i, C_cap[i], C_exp[i]);
                errors = errors + 1;
            end else
                $display("PASS: C[%0d] = %0d", i, C_cap[i]);
        end

        if (errors == 0) $display("\n=== ALL TESTS PASSED ===");
        else             $display("\n=== %0d FAILURES ===", errors);
        $finish;
    end
endmodule
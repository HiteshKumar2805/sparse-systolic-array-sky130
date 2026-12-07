`timescale 1ns/1ps
module tb_systolic_array;
    reg         clk, rst_n, load;
    reg [127:0] w_in;
    reg [31:0]  act_in;
    reg         act_valid_in;
    wire [63:0] c_out;
    wire [3:0]  c_valid_out;

    systolic_array dut (
        .clk(clk), .rst_n(rst_n), .load(load),
        .w_in(w_in), .act_in(act_in),
        .act_valid_in(act_valid_in),
        .c_out(c_out), .c_valid_out(c_valid_out)
    );

    always #5 clk = ~clk;

    reg [7:0]  W [0:3][0:3];
    reg [7:0]  A [0:3];
    reg [15:0] C_exp [0:3];
    reg [15:0] C_cap [0:3];
    reg [3:0]  C_done;
    integer    i, j, cyc, errors;

    initial begin
        clk = 0; rst_n = 0; load = 0;
        w_in = 0; act_in = 0; act_valid_in = 0;
        C_done = 0; errors = 0;

        // ---- 2:4 sparse weights (exactly 2 zeros per row) ----
        W[0][0]=3; W[0][1]=0; W[0][2]=0; W[0][3]=5;
        W[1][0]=0; W[1][1]=7; W[1][2]=2; W[1][3]=0;
        W[2][0]=1; W[2][1]=0; W[2][2]=4; W[2][3]=0;
        W[3][0]=0; W[3][1]=6; W[3][2]=0; W[3][3]=8;
        A[0]=1; A[1]=2; A[2]=3; A[3]=4;

        // ---- Golden reference ----
        for (i = 0; i < 4; i = i + 1) begin
            C_exp[i] = 0;
            for (j = 0; j < 4; j = j + 1)
                C_exp[i] = C_exp[i] + A[j] * W[i][j];
            $display("Golden C[%0d] = %0d", i, C_exp[i]);
        end

        // ---- Pack weights ----
        for (i = 0; i < 4; i = i + 1)
            for (j = 0; j < 4; j = j + 1)
                w_in[(i*4+j)*8 +: 8] = W[i][j];

        // ---- Reset (negedge-driven) ----
        repeat(3) @(negedge clk);
        rst_n = 1;
        @(negedge clk);

        // ---- Load weights (1 cycle) ----
        load = 1;
        @(negedge clk);
        load = 0;
        @(negedge clk);   // extra cycle so weights settle before activations

        // ---- Drive exactly one activation vector on one cycle ----
        act_in       = {A[3], A[2], A[1], A[0]};
        act_valid_in = 1;
        @(negedge clk);
        act_valid_in = 0;
        act_in       = 0;

        // ---- Capture at negedge (mid-cycle, fully settled) ----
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

        // ---- Compare ----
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
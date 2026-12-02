`default_nettype none

module systolic_2x2 (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       load_weight,
    input  wire [3:0] a_row0_in,
    input  wire [3:0] a_row1_in,
    output wire [7:0] c_col0_out,
    output wire [7:0] c_col1_out
);
    wire [3:0] a_00_to_01;
    wire [3:0] a_10_to_11;
    wire [3:0] a_01_unused;
    wire [3:0] a_11_unused;
    wire [7:0] psum_00_to_10;
    wire [7:0] psum_01_to_11;

    // Row 0
    simple_pe pe_00 (
        .clk         (clk),
        .rst_n       (rst_n),
        .load_weight (load_weight),
        .a_in        (a_row0_in),
        .psum_in     (8'b0),
        .a_out       (a_00_to_01),
        .psum_out    (psum_00_to_10)
    );

    simple_pe pe_01 (
        .clk         (clk),
        .rst_n       (rst_n),
        .load_weight (load_weight),
        .a_in        (a_00_to_01),
        .psum_in     (8'b0),
        .a_out       (a_01_unused),
        .psum_out    (psum_01_to_11)
    );

    // Row 1
    simple_pe pe_10 (
        .clk         (clk),
        .rst_n       (rst_n),
        .load_weight (load_weight),
        .a_in        (a_row1_in),
        .psum_in     (psum_00_to_10),
        .a_out       (a_10_to_11),
        .psum_out    (c_col0_out)
    );

    simple_pe pe_11 (
        .clk         (clk),
        .rst_n       (rst_n),
        .load_weight (load_weight),
        .a_in        (a_10_to_11),
        .psum_in     (psum_01_to_11),
        .a_out       (a_11_unused),
        .psum_out    (c_col1_out)
    );

    wire _unused = &{a_01_unused, a_11_unused, 1'b0};
endmodule
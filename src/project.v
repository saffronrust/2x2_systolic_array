`default_nettype none

module tt_um_systolic_array (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire col_select = uio_in[1];
    wire bist_en    = uio_in[2];
    wire ro_en      = uio_in[4];

    wire [7:0]  bist_ui_in;
    wire        bist_load_weight;
    wire        bist_done;
    wire [15:0] bist_misr;
    wire        ro_out;

    wire [7:0]  arr_ui_in       = bist_en ? bist_ui_in       : ui_in;
    wire        arr_load_weight = bist_en ? bist_load_weight : uio_in[0];

    wire [7:0]  c_col0_out;
    wire [7:0]  c_col1_out;

    systolic_2x2 u_systolic (
        .clk         (clk),
        .rst_n       (rst_n),
        .load_weight (arr_load_weight),
        .a_row0_in   (arr_ui_in[3:0]),
        .a_row1_in   (arr_ui_in[7:4]),
        .c_col0_out  (c_col0_out),
        .c_col1_out  (c_col1_out)
    );

    lbist u_lbist (
        .clk              (clk),
        .rst_n            (rst_n),
        .bist_en          (bist_en),
        .bist_ui_in       (bist_ui_in),
        .bist_load_weight (bist_load_weight),
        .col0_out         (c_col0_out),
        .col1_out         (c_col1_out),
        .bist_done        (bist_done),
        .misr             (bist_misr)
    );

    ring_osc u_ro (
        .ro_en  (uio_in[4]),
        .ro_sel (uio_in[6]),
        .rst_n  (rst_n),
        .ro_out (ro_out)
    );

    wire [7:0] bist_byte = col_select ? bist_misr[15:8] : bist_misr[7:0];
    wire [7:0] arr_byte  = col_select ? c_col1_out      : c_col0_out;
    assign uo_out        = bist_en    ? bist_byte       : arr_byte;

    // uio[3] = bist_done (out), uio[5] = ro_out (out)
    assign uio_oe  = 8'b0010_1000;
    assign uio_out = {2'b00, ro_out, 1'b0, bist_done, 3'b000};

    wire _unused = &{ena, uio_in[7], uio_in[5], uio_in[3], 1'b0};
endmodule
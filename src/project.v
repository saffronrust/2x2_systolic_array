`default_nettype none

module tt_um_systolic_array (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

    // Control signals
    wire load_weight_ext = uio_in[0];
    wire col_select      = uio_in[1];
    wire bist_en         = uio_in[2];
    wire ro_en           = uio_in[4];
    wire ro_sel          = uio_in[6];

    // LBIST signals
    wire [7:0] bist_ui_in;
    wire       bist_load_weight;
    wire       bist_done;
    wire [15:0] bist_sig;

    // Systolic array signals
    wire [7:0] sa_ui_in       = bist_en ? bist_ui_in       : ui_in;
    wire       sa_load_weight = bist_en ? bist_load_weight : load_weight_ext;
    wire [7:0] c_col0_out;
    wire [7:0] c_col1_out;

    // 2x2 INT4 Weight-Stationary Systolic Array
    systolic_array u_sa (
        .clk         (clk),
        .rst_n       (rst_n),
        .load_weight (sa_load_weight),
        .a_row0_in   (sa_ui_in[3:0]),
        .a_row1_in   (sa_ui_in[7:4]),
        .c_col0_out  (c_col0_out),
        .c_col1_out  (c_col1_out)
    );

    // On-chip Logic BIST (16-bit LFSR + MISR, golden signature 0xB827)
    lbist u_lbist (
        .clk              (clk),
        .rst_n            (rst_n),
        .bist_en          (bist_en),
        .c_col0_in        (c_col0_out),
        .c_col1_in        (c_col1_out),
        .bist_ui_in       (bist_ui_in),
        .bist_load_weight (bist_load_weight),
        .bist_done        (bist_done),
        .bist_sig         (bist_sig)
    );

    // Dual 31-stage Ring Oscillator (INV vs NOR2) + 16-bit divider
    wire ro_out;
    ring_osc u_ro (
        .ro_en  (ro_en),
        .ro_sel (ro_sel),
        .rst_n  (rst_n),
        .ro_out (ro_out)
    );

    // Output muxes
    assign uo_out = bist_en
        ? (col_select ? bist_sig[15:8] : bist_sig[7:0])
        : (col_select ? c_col1_out     : c_col0_out);

    // Bidirectional IO assignments: uio[3]=bist_done (out), uio[5]=ro_out (out)
    assign uio_oe  = 8'b0010_1000;
    assign uio_out = {2'b00, ro_out, 1'b0, bist_done, 3'b000};

    // Unused inputs
    wire _unused = &{ena, uio_in[7], uio_in[5], uio_in[3], 1'b0};

endmodule
`default_nettype none

module lbist (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        bist_en,

    output wire [7:0]  bist_ui_in,
    output wire        bist_load_weight,

    input  wire [7:0]  col0_out,
    input  wire [7:0]  col1_out,

    output reg         bist_done,
    output reg  [15:0] misr
);
    reg [15:0] lfsr;
    reg [9:0]  cycle_cnt;

    assign bist_ui_in       = lfsr[7:0];
    assign bist_load_weight = lfsr[8];

    // Maximal-length 16-bit Galois LFSR (x^16 + x^14 + x^13 + x^11 + 1)
    wire [15:0] lfsr_next = {1'b0, lfsr[15:1]} ^ (lfsr[0] ? 16'hB400 : 16'h0000);
    wire [15:0] misr_next = {1'b0, misr[15:1]} ^ (misr[0] ? 16'hB400 : 16'h0000) ^ {col1_out, col0_out};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr      <= 16'hACE1;
            misr      <= 16'h0000;
            cycle_cnt <= 10'd0;
            bist_done <= 1'b0;
        end else if (!bist_en) begin
            lfsr      <= 16'hACE1;
            misr      <= 16'h0000;
            cycle_cnt <= 10'd0;
            bist_done <= 1'b0;
        end else if (!bist_done) begin
            lfsr <= lfsr_next;
            misr <= misr_next;
            if (cycle_cnt == 10'd1023) begin
                bist_done <= 1'b1;
            end else begin
                cycle_cnt <= cycle_cnt + 10'd1;
            end
        end
    end
endmodule
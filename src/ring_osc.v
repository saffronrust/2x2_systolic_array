`default_nettype none

module ring_osc #(
    parameter integer INV_STAGES = 30 // 30 inverters + 1 gating NAND = 31 stages
) (
    input  wire ro_en,
    output wire ro_out
);
`ifdef COCOTB_SIM
    localparam integer DIV_BITS = 4;
`else
    localparam integer DIV_BITS = 16;
`endif

    /* verilator lint_off UNOPTFLAT */
    (* keep = "true" *) wire [INV_STAGES:0] chain;

    assign chain[0] = ~(ro_en & chain[INV_STAGES]);

    genvar i;
    generate
        for (i = 0; i < INV_STAGES; i = i + 1) begin : gen_inv
`ifdef COCOTB_SIM
            assign #1 chain[i + 1] = ~chain[i];
`else
            assign chain[i + 1] = ~chain[i];
`endif
        end
    endgenerate
    /* verilator lint_on UNOPTFLAT */

    reg [DIV_BITS-1:0] div_cnt;

    always @(posedge chain[0] or negedge ro_en) begin
        if (!ro_en)
            div_cnt <= {DIV_BITS{1'b0}};
        else
            div_cnt <= div_cnt + {{(DIV_BITS-1){1'b0}}, 1'b1};
    end

    assign ro_out = div_cnt[DIV_BITS-1];
endmodule
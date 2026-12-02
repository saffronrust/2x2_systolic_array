`default_nettype none

module ring_osc (
    input  wire ro_en,
    input  wire ro_sel,  // 0: 31-stage Inverter RO, 1: 31-stage NOR2 RO (PMOS-limited)
    input  wire rst_n,
    output wire ro_out   // Divided by 2^16 (65,536) in silicon
);
    localparam STAGES = 31;

    wire en_inv = ro_en & ~ro_sel;
    wire en_nor = ro_en &  ro_sel;

    // -------------------------------------------------------------------------
    // RO 0: 31-stage Inverter Ring Oscillator (1 feedback + 30 stages = 31 inv)
    // -------------------------------------------------------------------------
    (* keep = "true" *) wire [STAGES-1:0] inv_s;

    `if defined(SIM) || defined(COCOTB_SIM)
        assign #1 inv_s[0] = en_inv ? ~inv_s[STAGES-1] : 1'b0;
    `else
        assign inv_s[0] = en_inv & ~inv_s[STAGES-1];
    `endif

    genvar i;
    generate
        for (i = 0; i < STAGES - 1; i = i + 1) begin : gen_inv
            `if defined(SIM) || defined(COCOTB_SIM)
                assign #1 inv_s[i+1] = ~inv_s[i];
            `else
                assign inv_s[i+1] = ~inv_s[i];
            `endif
        end
    endgenerate

    // -------------------------------------------------------------------------
    // RO 1: 31-stage NOR2 Ring Oscillator (1 feedback + 30 stages = 31 inv)
    // Gating every stage with ~en_nor forces real NOR2 cells in Yosys
    // -------------------------------------------------------------------------
    (* keep = "true" *) wire [STAGES-1:0] nor_s;

    `if defined(SIM) || defined(COCOTB_SIM)
        assign #1 nor_s[0] = ~(nor_s[STAGES-1] | ~en_nor);
    `else
        assign nor_s[0] = ~(nor_s[STAGES-1] | ~en_nor);
    `endif

    generate
        for (i = 0; i < STAGES - 1; i = i + 1) begin : gen_nor
            `if defined(SIM) || defined(COCOTB_SIM)
                assign #1 nor_s[i+1] = ~(nor_s[i] | ~en_nor);
            `else
                assign nor_s[i+1] = ~(nor_s[i] | ~en_nor);
            `endif
        end
    endgenerate

    // -------------------------------------------------------------------------
    // Mux selected oscillator into shared 16-bit binary divider
    // -------------------------------------------------------------------------
    wire ro_clk = ro_sel ? nor_s[STAGES-1] : inv_s[STAGES-1];

    reg [15:0] div_cnt;
    always @(posedge ro_clk or negedge rst_n) begin
        if (!rst_n)
            div_cnt <= 16'd0;
        else
            div_cnt <= div_cnt + 16'd1;
    end

    `if defined(SIM) || defined(COCOTB_SIM)
        assign ro_out = div_cnt[2];   // Fast tap for ~2 us cocotb simulation
    `else
        assign ro_out = div_cnt[15];  // Divide by 65,536 for real silicon
    `endif

endmodule
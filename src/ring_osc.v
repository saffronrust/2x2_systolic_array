`default_nettype none

module ring_osc (
    input  wire       ro_en,
    input  wire [1:0] ro_sel,  // 2'b00: INV, 2'b01: NOR2 (PMOS), 2'b10: NAND2 (NMOS)
    input  wire       rst_n,
    output wire       ro_out   // Divided by 2^16 (65,536) in silicon
);
    localparam STAGES = 31;

    wire en_inv  = ro_en & (ro_sel == 2'b00);
    wire en_nor  = ro_en & (ro_sel == 2'b01);
    wire en_nand = ro_en & (ro_sel == 2'b10);

    // -------------------------------------------------------------------------
    // RO 0: 31-stage Inverter Ring Oscillator (clkinv_1)
    // -------------------------------------------------------------------------
    (* keep = "true" *) wire [STAGES-1:0] inv_s;

    `ifndef SYNTHESIS
        assign #1 inv_s[0] = en_inv ? ~inv_s[STAGES-1] : 1'b0;
    `else
        (* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 u_inv_fb (
            .A1 (inv_s[STAGES-1]),
            .A2 (en_inv),
            .ZN (inv_s[0])
        );
    `endif

    genvar i;
    generate
        for (i = 0; i < STAGES - 1; i = i + 1) begin : gen_inv
            `ifndef SYNTHESIS
                assign #1 inv_s[i+1] = ~inv_s[i];
            `else
                (* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__clkinv_1 u_inv (
                    .I  (inv_s[i]),
                    .ZN (inv_s[i+1])
                );
            `endif
        end
    endgenerate

    // -------------------------------------------------------------------------
    // RO 1: 31-stage NOR2 Ring Oscillator (nor2_1, PMOS-limited)
    // -------------------------------------------------------------------------
    (* keep = "true" *) wire [STAGES-1:0] nor_s;
    wire en_nor_n = ~en_nor;

    `ifndef SYNTHESIS
        assign #3 nor_s[0] = ~(nor_s[STAGES-1] | en_nor_n);
    `else
        (* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nor2_1 u_nor_fb (
            .A1 (nor_s[STAGES-1]),
            .A2 (en_nor_n),
            .ZN (nor_s[0])
        );
    `endif

    generate
        for (i = 0; i < STAGES - 1; i = i + 1) begin : gen_nor
            `ifndef SYNTHESIS
                assign #3 nor_s[i+1] = ~(nor_s[i] | ~rst_n);
            `else
                (* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nor2_1 u_nor (
                    .A1 (nor_s[i]),
                    .A2 (1'b0),
                    .ZN (nor_s[i+1])
                );
            `endif
        end
    endgenerate

    // -------------------------------------------------------------------------
    // RO 2: 31-stage NAND2 Ring Oscillator (nand2_1, NMOS-limited)
    // -------------------------------------------------------------------------
    (* keep = "true" *) wire [STAGES-1:0] nand_s;

    `ifndef SYNTHESIS
        assign #2 nand_s[0] = ~(nand_s[STAGES-1] & en_nand);
    `else
        (* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 u_nand_fb (
            .A1 (nand_s[STAGES-1]),
            .A2 (en_nand),
            .ZN (nand_s[0])
        );
    `endif

    generate
        for (i = 0; i < STAGES - 1; i = i + 1) begin : gen_nand
            `ifndef SYNTHESIS
                assign #2 nand_s[i+1] = ~(nand_s[i] & rst_n);
            `else
                (* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 u_nand (
                    .A1 (nand_s[i]),
                    .A2 (1'b1),
                    .ZN (nand_s[i+1])
                );
            `endif
        end
    endgenerate

    // -------------------------------------------------------------------------
    // Mux selected oscillator into shared 16-bit binary divider
    // -------------------------------------------------------------------------
    wire ro_clk = (ro_sel == 2'b10) ? nand_s[STAGES-1] :
                  (ro_sel == 2'b01) ? nor_s[STAGES-1]  :
                                      inv_s[STAGES-1];

    reg [15:0] div_cnt;
    always @(posedge ro_clk or negedge rst_n) begin
        if (!rst_n)
            div_cnt <= 16'd0;
        else
            div_cnt <= div_cnt + 16'd1;
    end

    `ifndef SYNTHESIS
        assign ro_out = div_cnt[2];   // Fast tap for cocotb simulation
    `else
        assign ro_out = div_cnt[15];  // Divide by 65,536 for real silicon
    `endif

endmodule
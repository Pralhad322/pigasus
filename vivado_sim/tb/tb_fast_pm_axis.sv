// Testbench for the hardware-facing AXI-stream fast pattern matcher top.
// It reuses the same 528-bit packet file as tb_frontend and checks the
// synthesized top-level wrapper counters.

`timescale 1ns / 1ps
`include "/home/palhad/pigasus/vivado_sim/src/struct_s.sv"

module tb_fast_pm_axis;

    localparam int CLK_PERIOD = 4;
    localparam string PKT_FILE = "/home/palhad/pigasus/vivado_sim/data/output.pkt";
    localparam int PKT_FILE_NB_LINES = 2200;
    localparam int FILE_WORD_WIDTH = 528;
    localparam int INPUT_GAP_CYCLES = 1;
    localparam int STOP_CNT = (PKT_FILE_NB_LINES * (INPUT_GAP_CYCLES + 16) + 5000);

    logic ap_clk;
    logic ap_rst_n;

    logic [511:0] s_axis_pkt_tdata;
    logic         s_axis_pkt_tvalid;
    logic         s_axis_pkt_tready;
    logic         s_axis_pkt_tlast;
    logic [15:0]  s_axis_pkt_tuser;

    logic [511:0] m_axis_pkt_tdata;
    logic         m_axis_pkt_tvalid;
    logic         m_axis_pkt_tready;
    logic         m_axis_pkt_tlast;
    logic [15:0]  m_axis_pkt_tuser;

    logic [511:0] m_axis_rule_tdata;
    logic         m_axis_rule_tvalid;
    logic         m_axis_rule_tready;
    logic         m_axis_rule_tlast;
    logic [15:0]  m_axis_rule_tuser;

    logic [31:0] reg_sm_pkt;
    logic [31:0] reg_sm_meta;
    logic [31:0] reg_sm_rule;
    logic [31:0] reg_sm_check_pkt;
    logic [31:0] reg_sm_check_pkt_sop;
    logic [31:0] reg_sm_nocheck_pkt;
    logic [31:0] reg_sm_bypass_af;
    logic [31:0] reg_sm_cdc_af;

    logic [FILE_WORD_WIDTH-1:0] pkt_mem [0:PKT_FILE_NB_LINES-1];
    logic [31:0] addr;
    logic [31:0] cnt;
    logic [31:0] input_gap_cnt;
    logic [31:0] pkt_count;
    logic [31:0] rule_output_count;
    logic        expected_done;

    wire pkt_sop = pkt_mem[addr][524];
    wire pkt_eop = pkt_mem[addr][520];
    wire [5:0] pkt_empty = pkt_mem[addr][517:512];
    wire [511:0] pkt_data = pkt_mem[addr][511:0];

    initial begin
        ap_clk = 1'b0;
        forever #(CLK_PERIOD / 2) ap_clk = ~ap_clk;
    end

    initial begin : init_packets
        int i;
        for (i = 0; i < PKT_FILE_NB_LINES; i++) begin
            pkt_mem[i] = '0;
        end
        $readmemh(PKT_FILE, pkt_mem, 0, PKT_FILE_NB_LINES - 1);
    end

    fast_pm_axis_top dut (
        .ap_clk                  (ap_clk),
        .ap_rst_n                (ap_rst_n),

        .s_axis_pkt_tdata        (s_axis_pkt_tdata),
        .s_axis_pkt_tvalid       (s_axis_pkt_tvalid),
        .s_axis_pkt_tready       (s_axis_pkt_tready),
        .s_axis_pkt_tlast        (s_axis_pkt_tlast),
        .s_axis_pkt_tuser        (s_axis_pkt_tuser),

        .m_axis_pkt_tdata        (m_axis_pkt_tdata),
        .m_axis_pkt_tvalid       (m_axis_pkt_tvalid),
        .m_axis_pkt_tready       (m_axis_pkt_tready),
        .m_axis_pkt_tlast        (m_axis_pkt_tlast),
        .m_axis_pkt_tuser        (m_axis_pkt_tuser),

        .m_axis_rule_tdata       (m_axis_rule_tdata),
        .m_axis_rule_tvalid      (m_axis_rule_tvalid),
        .m_axis_rule_tready      (m_axis_rule_tready),
        .m_axis_rule_tlast       (m_axis_rule_tlast),
        .m_axis_rule_tuser       (m_axis_rule_tuser),

        .reg_sm_pkt              (reg_sm_pkt),
        .reg_sm_meta             (reg_sm_meta),
        .reg_sm_rule             (reg_sm_rule),
        .reg_sm_check_pkt        (reg_sm_check_pkt),
        .reg_sm_check_pkt_sop    (reg_sm_check_pkt_sop),
        .reg_sm_nocheck_pkt      (reg_sm_nocheck_pkt),
        .reg_sm_bypass_af        (reg_sm_bypass_af),
        .reg_sm_cdc_af           (reg_sm_cdc_af)
    );

    always_ff @(posedge ap_clk) begin
        cnt <= cnt + 1'b1;

        if (cnt == 0) begin
            ap_rst_n <= 1'b0;
            addr <= 32'd0;
            s_axis_pkt_tdata <= '0;
            s_axis_pkt_tvalid <= 1'b0;
            s_axis_pkt_tlast <= 1'b0;
            s_axis_pkt_tuser <= '0;
            m_axis_pkt_tready <= 1'b1;
            m_axis_rule_tready <= 1'b1;
            input_gap_cnt <= 32'd0;
            pkt_count <= 32'd0;
            rule_output_count <= 32'd0;
            expected_done <= 1'b0;
        end else if (cnt == 35) begin
            ap_rst_n <= 1'b1;
        end else if (cnt >= 100) begin
            if (addr < PKT_FILE_NB_LINES) begin
                if (s_axis_pkt_tvalid && s_axis_pkt_tready) begin
                    if (pkt_sop) begin
                        pkt_count <= pkt_count + 1'b1;
                    end

                    if (addr < PKT_FILE_NB_LINES - 1) begin
                        addr <= addr + 1'b1;
                        input_gap_cnt <= INPUT_GAP_CYCLES;
                    end else begin
                        input_gap_cnt <= 32'd0;
                    end
                    s_axis_pkt_tvalid <= 1'b0;
                end else if (!s_axis_pkt_tvalid) begin
                    if (input_gap_cnt != 0) begin
                        input_gap_cnt <= input_gap_cnt - 1'b1;
                    end else begin
                        s_axis_pkt_tdata <= pkt_data;
                        s_axis_pkt_tlast <= pkt_eop;
                        s_axis_pkt_tuser <= {7'b0, 2'b0, pkt_empty, pkt_sop};
                        s_axis_pkt_tvalid <= 1'b1;
                    end
                end
            end else begin
                s_axis_pkt_tvalid <= 1'b0;
            end
        end

        if (m_axis_rule_tvalid && m_axis_rule_tready && m_axis_rule_tuser[0]) begin
            rule_output_count <= rule_output_count + 1'b1;
        end

        if (!expected_done &&
            (reg_sm_pkt == 32'd100) &&
            (reg_sm_meta == 32'd10) &&
            (reg_sm_rule == 32'd10) &&
            (reg_sm_check_pkt == 32'd10) &&
            (reg_sm_check_pkt_sop == 32'd10) &&
            (reg_sm_nocheck_pkt == 32'd90)) begin
            expected_done <= 1'b1;
        end

        if (expected_done || (cnt == STOP_CNT)) begin
            $display("======================================");
            $display("AXIS Wrapper Simulation Complete");
            $display("TB_INPUT_GAP_CYCLES      :\t%0d", INPUT_GAP_CYCLES);
            $display("Total packets sent       :\t%0d", pkt_count);
            $display("Total rule match outputs :\t%0d", rule_output_count);
            $display("------------");
            $display("REG_SM_PKT                :\t%0d", reg_sm_pkt);
            $display("REG_SM_META               :\t%0d", reg_sm_meta);
            $display("REG_SM_RULE               :\t%0d", reg_sm_rule);
            $display("REG_SM_CHECK_PKT          :\t%0d", reg_sm_check_pkt);
            $display("REG_SM_CHECK_PKT_SOP      :\t%0d", reg_sm_check_pkt_sop);
            $display("REG_SM_NOCHECK_PKT        :\t%0d", reg_sm_nocheck_pkt);
            $display("REG_SM_BYPASS_AF          :\t%0d", reg_sm_bypass_af);
            $display("REG_SM_CDC_AF             :\t%0d", reg_sm_cdc_af);
            $display("------------");
            $display("======================================");
            $finish;
        end
    end

endmodule

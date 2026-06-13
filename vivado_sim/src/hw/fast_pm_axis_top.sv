// Hardware-facing AXI-stream wrapper for the verified Pigasus fast pattern
// matcher path. This is the first synthesis top; PCIe/XRT memory movers can
// be added around this stream boundary later.
`include "struct_s.sv"
`timescale 1 ns / 1 ps

module fast_pm_axis_top (
    input  logic         ap_clk,
    input  logic         ap_rst_n,

    input  logic [511:0] s_axis_pkt_tdata,
    input  logic         s_axis_pkt_tvalid,
    output logic         s_axis_pkt_tready,
    input  logic         s_axis_pkt_tlast,
    input  logic [15:0]  s_axis_pkt_tuser,

    output logic [511:0] m_axis_pkt_tdata,
    output logic         m_axis_pkt_tvalid,
    input  logic         m_axis_pkt_tready,
    output logic         m_axis_pkt_tlast,
    output logic [15:0]  m_axis_pkt_tuser,

    output logic [511:0] m_axis_rule_tdata,
    output logic         m_axis_rule_tvalid,
    input  logic         m_axis_rule_tready,
    output logic         m_axis_rule_tlast,
    output logic [15:0]  m_axis_rule_tuser,

    output logic [31:0]  reg_sm_pkt,
    output logic [31:0]  reg_sm_meta,
    output logic [31:0]  reg_sm_rule,
    output logic [31:0]  reg_sm_check_pkt,
    output logic [31:0]  reg_sm_check_pkt_sop,
    output logic [31:0]  reg_sm_nocheck_pkt,
    output logic [31:0]  reg_sm_bypass_af,
    output logic [31:0]  reg_sm_cdc_af
);
    localparam int TUSER_SOP_BIT = 0;
    localparam int TUSER_EMPTY_LSB = 1;
    localparam int TUSER_CHANNEL_LSB = 7;

    logic rst;

    logic         in_pkt_sop;
    logic         in_pkt_eop;
    logic [5:0]   in_pkt_empty;
    logic         in_pkt_ready;
    logic         in_pkt_almost_full;

    metadata_t    meta_data;
    logic         meta_valid;
    logic         meta_ready;
    logic         meta_almost_full;
    logic         meta_pending;

    logic [511:0] out_pkt_data;
    logic         out_pkt_valid;
    logic         out_pkt_sop;
    logic         out_pkt_eop;
    logic [5:0]   out_pkt_empty;
    logic [1:0]   out_pkt_channel;

    metadata_t    out_meta_data;
    logic         out_meta_valid;
    logic [1:0]   out_meta_channel;

    logic [511:0] out_usr_data;
    logic         out_usr_valid;
    logic         out_usr_sop;
    logic         out_usr_eop;
    logic [5:0]   out_usr_empty;
    logic [1:0]   out_usr_channel;

    assign rst = !ap_rst_n;

    assign in_pkt_sop   = s_axis_pkt_tuser[TUSER_SOP_BIT];
    assign in_pkt_eop   = s_axis_pkt_tlast;
    assign in_pkt_empty = s_axis_pkt_tuser[TUSER_EMPTY_LSB +: 6];

    // The wrapper consumes the packet stream only when both the matcher packet
    // path and the metadata path can accept a new SOP.
    assign s_axis_pkt_tready = in_pkt_ready &
                               !(s_axis_pkt_tvalid && in_pkt_sop &&
                                 (meta_pending || meta_valid || meta_almost_full));

    assign m_axis_pkt_tdata  = out_pkt_data;
    assign m_axis_pkt_tvalid = out_pkt_valid;
    assign m_axis_pkt_tlast  = out_pkt_eop;
    assign m_axis_pkt_tuser  = {7'b0, out_pkt_channel, out_pkt_empty, out_pkt_sop};

    assign m_axis_rule_tdata  = out_usr_data;
    assign m_axis_rule_tvalid = out_usr_valid;
    assign m_axis_rule_tlast  = out_usr_eop;
    assign m_axis_rule_tuser  = {7'b0, out_usr_channel, out_usr_empty, out_usr_sop};

    always_ff @(posedge ap_clk) begin
        if (rst) begin
            meta_data    <= '0;
            meta_valid   <= 1'b0;
            meta_pending <= 1'b0;
        end else begin
            if (meta_valid && meta_ready) begin
                meta_valid   <= 1'b0;
                meta_pending <= 1'b0;
            end

            if (s_axis_pkt_tvalid && s_axis_pkt_tready && in_pkt_sop) begin
                meta_valid   <= 1'b1;
                meta_pending <= 1'b1;
                meta_data    <= '0;
                meta_data.prot         <= s_axis_pkt_tdata[327:320];
                meta_data.last_7_bytes <= 56'hffffffffffffff;
            end
        end
    end

    always_ff @(posedge ap_clk) begin
        if (rst) begin
            reg_sm_pkt           <= 32'd0;
            reg_sm_meta          <= 32'd0;
            reg_sm_rule          <= 32'd0;
            reg_sm_check_pkt     <= 32'd0;
            reg_sm_check_pkt_sop <= 32'd0;
            reg_sm_nocheck_pkt   <= 32'd0;
        end else begin
            if (out_pkt_valid && m_axis_pkt_tready && out_pkt_sop) begin
                reg_sm_pkt <= reg_sm_pkt + 1'b1;
                if (out_pkt_channel == 2'd1) begin
                    reg_sm_check_pkt     <= reg_sm_check_pkt + 1'b1;
                    reg_sm_check_pkt_sop <= reg_sm_check_pkt_sop + 1'b1;
                end else begin
                    reg_sm_nocheck_pkt <= reg_sm_nocheck_pkt + 1'b1;
                end
            end

            if (out_meta_valid) begin
                reg_sm_meta <= reg_sm_meta + 1'b1;
            end

            if (out_usr_valid && m_axis_rule_tready && out_usr_sop) begin
                reg_sm_rule <= reg_sm_rule + 1'b1;
            end
        end
    end

    string_matcher_wrapper sm_wrapper_inst (
        .clk                  (ap_clk),
        .rst                  (rst),
        .front_clk            (ap_clk),
        .front_rst            (rst),
        .back_clk             (ap_clk),
        .back_rst             (rst),

        .in_pkt_data          (s_axis_pkt_tdata),
        .in_pkt_valid         (s_axis_pkt_tvalid && s_axis_pkt_tready),
        .in_pkt_sop           (in_pkt_sop),
        .in_pkt_eop           (in_pkt_eop),
        .in_pkt_empty         (in_pkt_empty),
        .in_pkt_ready         (in_pkt_ready),
        .in_pkt_almost_full   (in_pkt_almost_full),

        .in_meta_data         (meta_data),
        .in_meta_valid        (meta_valid),
        .in_meta_ready        (meta_ready),
        .in_meta_almost_full  (meta_almost_full),

        .in_usr_data          (512'b0),
        .in_usr_valid         (1'b0),
        .in_usr_sop           (1'b0),
        .in_usr_eop           (1'b0),
        .in_usr_empty         (6'b0),
        .in_usr_ready         (),

        .out_pkt_data         (out_pkt_data),
        .out_pkt_valid        (out_pkt_valid),
        .out_pkt_sop          (out_pkt_sop),
        .out_pkt_eop          (out_pkt_eop),
        .out_pkt_empty        (out_pkt_empty),
        .out_pkt_ready        (m_axis_pkt_tready),
        .out_pkt_almost_full  (1'b0),
        .out_pkt_channel      (out_pkt_channel),

        .out_meta_data        (out_meta_data),
        .out_meta_valid       (out_meta_valid),
        .out_meta_ready       (1'b1),
        .out_meta_almost_full (1'b0),
        .out_meta_channel     (out_meta_channel),

        .out_usr_data         (out_usr_data),
        .out_usr_valid        (out_usr_valid),
        .out_usr_sop          (out_usr_sop),
        .out_usr_eop          (out_usr_eop),
        .out_usr_empty        (out_usr_empty),
        .out_usr_ready        (m_axis_rule_tready),
        .out_usr_almost_full  (1'b0),
        .out_usr_channel      (out_usr_channel),

        .sm_bypass_af         (reg_sm_bypass_af),
        .sm_cdc_af            (reg_sm_cdc_af)
    );
endmodule

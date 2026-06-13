// First XRT/Vitis-facing RTL kernel wrapper for the Pigasus fast pattern
// matcher. The host provides packet data and sideband arrays in global memory;
// this kernel streams them into fast_pm_axis_top, writes rule-match flits to
// memory, then writes one stats cacheline for host-side checking.
//
// Input memory layout:
//   pkt_data_base[i] = 512-bit packet flit data
//   pkt_meta_base[i][0]   = SOP
//   pkt_meta_base[i][1]   = EOP / TLAST
//   pkt_meta_base[i][7:2] = empty
//
// Output memory layout:
//   rule_out_base[i] = 512-bit rule output flit data, SOP-counted
//   stats_out_base[0] packs REG_SM_* counters in 32-bit lanes

`include "struct_s.sv"
`timescale 1 ns / 1 ps

module fast_pm_xrt_kernel #(
    parameter int C_ADDR_WIDTH = 64,
    parameter int C_DATA_WIDTH = 512,
    parameter int C_CTRL_ADDR_WIDTH = 8
) (
    input  logic                         ap_clk,
    input  logic                         ap_rst_n,

    output logic [C_ADDR_WIDTH-1:0]      m_axi_gmem_awaddr,
    output logic [7:0]                   m_axi_gmem_awlen,
    output logic [2:0]                   m_axi_gmem_awsize,
    output logic [1:0]                   m_axi_gmem_awburst,
    output logic                         m_axi_gmem_awvalid,
    input  logic                         m_axi_gmem_awready,
    output logic [C_DATA_WIDTH-1:0]      m_axi_gmem_wdata,
    output logic [(C_DATA_WIDTH/8)-1:0]  m_axi_gmem_wstrb,
    output logic                         m_axi_gmem_wlast,
    output logic                         m_axi_gmem_wvalid,
    input  logic                         m_axi_gmem_wready,
    input  logic [1:0]                   m_axi_gmem_bresp,
    input  logic                         m_axi_gmem_bvalid,
    output logic                         m_axi_gmem_bready,

    output logic [C_ADDR_WIDTH-1:0]      m_axi_gmem_araddr,
    output logic [7:0]                   m_axi_gmem_arlen,
    output logic [2:0]                   m_axi_gmem_arsize,
    output logic [1:0]                   m_axi_gmem_arburst,
    output logic                         m_axi_gmem_arvalid,
    input  logic                         m_axi_gmem_arready,
    input  logic [C_DATA_WIDTH-1:0]      m_axi_gmem_rdata,
    input  logic [1:0]                   m_axi_gmem_rresp,
    input  logic                         m_axi_gmem_rlast,
    input  logic                         m_axi_gmem_rvalid,
    output logic                         m_axi_gmem_rready,

    input  logic [C_CTRL_ADDR_WIDTH-1:0] s_axi_control_awaddr,
    input  logic                         s_axi_control_awvalid,
    output logic                         s_axi_control_awready,
    input  logic [31:0]                  s_axi_control_wdata,
    input  logic [3:0]                   s_axi_control_wstrb,
    input  logic                         s_axi_control_wvalid,
    output logic                         s_axi_control_wready,
    output logic [1:0]                   s_axi_control_bresp,
    output logic                         s_axi_control_bvalid,
    input  logic                         s_axi_control_bready,
    input  logic [C_CTRL_ADDR_WIDTH-1:0] s_axi_control_araddr,
    input  logic                         s_axi_control_arvalid,
    output logic                         s_axi_control_arready,
    output logic [31:0]                  s_axi_control_rdata,
    output logic [1:0]                   s_axi_control_rresp,
    output logic                         s_axi_control_rvalid,
    input  logic                         s_axi_control_rready,

    output logic                         interrupt
);
    localparam int AXI_BYTE_SHIFT = 6;

    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_CTRL          = 8'h00;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_PKT_DATA_L    = 8'h10;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_PKT_DATA_H    = 8'h14;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_PKT_META_L    = 8'h18;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_PKT_META_H    = 8'h1c;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_RULE_OUT_L    = 8'h20;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_RULE_OUT_H    = 8'h24;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_STATS_OUT_L   = 8'h28;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_STATS_OUT_H   = 8'h2c;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_PKT_FLITS     = 8'h30;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_MAX_RULES     = 8'h34;
    localparam logic [C_CTRL_ADDR_WIDTH-1:0] ADDR_DRAIN_CYCLES  = 8'h38;

    typedef enum logic [2:0] {
        RD_IDLE,
        RD_DATA_AR,
        RD_DATA_WAIT,
        RD_META_AR,
        RD_META_WAIT,
        RD_FEED,
        RD_DRAIN,
        RD_STATS
    } read_state_t;

    logic [63:0] pkt_data_base;
    logic [63:0] pkt_meta_base;
    logic [63:0] rule_out_base;
    logic [63:0] stats_out_base;
    logic [31:0] pkt_flits;
    logic [31:0] max_rule_flits;
    logic [31:0] drain_cycles;

    logic        ap_start;
    logic        ap_done;
    logic        ap_done_clear;
    logic        ap_idle;
    logic        ap_ready;
    logic        running;
    logic        stats_write_req;
    logic        stats_write_done;

    read_state_t rd_state;
    logic [31:0] input_idx;
    logic [31:0] drain_count;
    logic [C_DATA_WIDTH-1:0] pkt_data_word;
    logic [C_DATA_WIDTH-1:0] pkt_meta_word;

    logic [511:0] s_axis_pkt_tdata;
    logic         s_axis_pkt_tvalid;
    logic         s_axis_pkt_tready;
    logic         s_axis_pkt_tlast;
    logic [15:0]  s_axis_pkt_tuser;

    logic [511:0] m_axis_pkt_tdata;
    logic         m_axis_pkt_tvalid;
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

    logic        write_busy;
    logic        write_is_stats;
    logic [31:0] rule_write_count;
    logic [C_ADDR_WIDTH-1:0] write_addr_next;
    logic [C_DATA_WIDTH-1:0] write_data_next;
    logic [C_DATA_WIDTH-1:0] stats_word;

    assign interrupt = ap_done;

    assign ap_idle  = !running;
    assign ap_ready = !running;

    assign m_axi_gmem_awlen   = 8'd0;
    assign m_axi_gmem_awsize  = 3'd6;
    assign m_axi_gmem_awburst = 2'b01;
    assign m_axi_gmem_wstrb   = {(C_DATA_WIDTH/8){1'b1}};
    assign m_axi_gmem_wlast   = 1'b1;

    assign m_axi_gmem_arlen   = 8'd0;
    assign m_axi_gmem_arsize  = 3'd6;
    assign m_axi_gmem_arburst = 2'b01;

    assign m_axis_rule_tready = running && !write_busy && (rule_write_count < max_rule_flits);

    assign stats_word = {
        192'd0,
        rule_write_count,
        reg_sm_cdc_af,
        reg_sm_bypass_af,
        reg_sm_nocheck_pkt,
        reg_sm_check_pkt_sop,
        reg_sm_check_pkt,
        reg_sm_rule,
        reg_sm_meta,
        reg_sm_pkt
    };

    fast_pm_axis_top fast_pm_axis_inst (
        .ap_clk                  (ap_clk),
        .ap_rst_n                (ap_rst_n),
        .s_axis_pkt_tdata        (s_axis_pkt_tdata),
        .s_axis_pkt_tvalid       (s_axis_pkt_tvalid),
        .s_axis_pkt_tready       (s_axis_pkt_tready),
        .s_axis_pkt_tlast        (s_axis_pkt_tlast),
        .s_axis_pkt_tuser        (s_axis_pkt_tuser),
        .m_axis_pkt_tdata        (m_axis_pkt_tdata),
        .m_axis_pkt_tvalid       (m_axis_pkt_tvalid),
        .m_axis_pkt_tready       (1'b1),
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
        if (!ap_rst_n) begin
            s_axi_control_awready <= 1'b0;
            s_axi_control_wready  <= 1'b0;
            s_axi_control_bvalid  <= 1'b0;
            s_axi_control_bresp   <= 2'b00;
            ap_start              <= 1'b0;
            ap_done_clear         <= 1'b0;
            pkt_data_base         <= 64'd0;
            pkt_meta_base         <= 64'd0;
            rule_out_base         <= 64'd0;
            stats_out_base        <= 64'd0;
            pkt_flits             <= 32'd0;
            max_rule_flits        <= 32'd1024;
            drain_cycles          <= 32'd4096;
        end else begin
            s_axi_control_awready <= !s_axi_control_awready &&
                                     s_axi_control_awvalid &&
                                     s_axi_control_wvalid &&
                                     !s_axi_control_bvalid;
            s_axi_control_wready <= !s_axi_control_wready &&
                                    s_axi_control_awvalid &&
                                    s_axi_control_wvalid &&
                                    !s_axi_control_bvalid;

            ap_start      <= 1'b0;
            ap_done_clear <= 1'b0;

            if (s_axi_control_awready && s_axi_control_awvalid &&
                s_axi_control_wready && s_axi_control_wvalid) begin
                unique case (s_axi_control_awaddr)
                    ADDR_CTRL: begin
                        ap_start <= s_axi_control_wdata[0];
                        if (s_axi_control_wdata[1]) begin
                            ap_done_clear <= 1'b1;
                        end
                    end
                    ADDR_PKT_DATA_L:   pkt_data_base[31:0]  <= s_axi_control_wdata;
                    ADDR_PKT_DATA_H:   pkt_data_base[63:32] <= s_axi_control_wdata;
                    ADDR_PKT_META_L:   pkt_meta_base[31:0]  <= s_axi_control_wdata;
                    ADDR_PKT_META_H:   pkt_meta_base[63:32] <= s_axi_control_wdata;
                    ADDR_RULE_OUT_L:   rule_out_base[31:0]  <= s_axi_control_wdata;
                    ADDR_RULE_OUT_H:   rule_out_base[63:32] <= s_axi_control_wdata;
                    ADDR_STATS_OUT_L:  stats_out_base[31:0] <= s_axi_control_wdata;
                    ADDR_STATS_OUT_H:  stats_out_base[63:32] <= s_axi_control_wdata;
                    ADDR_PKT_FLITS:    pkt_flits            <= s_axi_control_wdata;
                    ADDR_MAX_RULES:    max_rule_flits       <= s_axi_control_wdata;
                    ADDR_DRAIN_CYCLES: drain_cycles         <= s_axi_control_wdata;
                    default: begin
                    end
                endcase
                s_axi_control_bvalid <= 1'b1;
            end else if (s_axi_control_bvalid && s_axi_control_bready) begin
                s_axi_control_bvalid <= 1'b0;
            end
        end
    end

    always_ff @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            s_axi_control_arready <= 1'b0;
            s_axi_control_rvalid  <= 1'b0;
            s_axi_control_rresp   <= 2'b00;
            s_axi_control_rdata   <= 32'd0;
        end else begin
            s_axi_control_arready <= !s_axi_control_arready &&
                                     s_axi_control_arvalid &&
                                     !s_axi_control_rvalid;

            if (s_axi_control_arready && s_axi_control_arvalid) begin
                unique case (s_axi_control_araddr)
                    ADDR_CTRL: begin
                        s_axi_control_rdata <= {28'd0, ap_ready, ap_idle, ap_done, running};
                    end
                    ADDR_PKT_DATA_L:   s_axi_control_rdata <= pkt_data_base[31:0];
                    ADDR_PKT_DATA_H:   s_axi_control_rdata <= pkt_data_base[63:32];
                    ADDR_PKT_META_L:   s_axi_control_rdata <= pkt_meta_base[31:0];
                    ADDR_PKT_META_H:   s_axi_control_rdata <= pkt_meta_base[63:32];
                    ADDR_RULE_OUT_L:   s_axi_control_rdata <= rule_out_base[31:0];
                    ADDR_RULE_OUT_H:   s_axi_control_rdata <= rule_out_base[63:32];
                    ADDR_STATS_OUT_L:  s_axi_control_rdata <= stats_out_base[31:0];
                    ADDR_STATS_OUT_H:  s_axi_control_rdata <= stats_out_base[63:32];
                    ADDR_PKT_FLITS:    s_axi_control_rdata <= pkt_flits;
                    ADDR_MAX_RULES:    s_axi_control_rdata <= max_rule_flits;
                    ADDR_DRAIN_CYCLES: s_axi_control_rdata <= drain_cycles;
                    default:           s_axi_control_rdata <= 32'd0;
                endcase
                s_axi_control_rvalid <= 1'b1;
            end else if (s_axi_control_rvalid && s_axi_control_rready) begin
                s_axi_control_rvalid <= 1'b0;
            end
        end
    end

    always_ff @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            running            <= 1'b0;
            ap_done            <= 1'b0;
            rd_state           <= RD_IDLE;
            input_idx          <= 32'd0;
            drain_count        <= 32'd0;
            pkt_data_word      <= '0;
            pkt_meta_word      <= '0;
            s_axis_pkt_tdata   <= '0;
            s_axis_pkt_tvalid  <= 1'b0;
            s_axis_pkt_tlast   <= 1'b0;
            s_axis_pkt_tuser   <= '0;
            m_axi_gmem_araddr  <= '0;
            m_axi_gmem_arvalid <= 1'b0;
            m_axi_gmem_rready  <= 1'b0;
            stats_write_req    <= 1'b0;
        end else begin
            stats_write_req <= 1'b0;

            if (ap_done_clear) begin
                ap_done <= 1'b0;
            end

            if (ap_start && !running) begin
                running           <= 1'b1;
                ap_done           <= 1'b0;
                rd_state          <= RD_DATA_AR;
                input_idx         <= 32'd0;
                drain_count       <= 32'd0;
                s_axis_pkt_tvalid <= 1'b0;
            end

            unique case (rd_state)
                RD_IDLE: begin
                    m_axi_gmem_arvalid <= 1'b0;
                    m_axi_gmem_rready  <= 1'b0;
                end

                RD_DATA_AR: begin
                    m_axi_gmem_araddr  <= pkt_data_base + ({32'd0, input_idx} << AXI_BYTE_SHIFT);
                    m_axi_gmem_arvalid <= 1'b1;
                    if (m_axi_gmem_arvalid && m_axi_gmem_arready) begin
                        m_axi_gmem_arvalid <= 1'b0;
                        m_axi_gmem_rready  <= 1'b1;
                        rd_state           <= RD_DATA_WAIT;
                    end
                end

                RD_DATA_WAIT: begin
                    if (m_axi_gmem_rvalid) begin
                        pkt_data_word     <= m_axi_gmem_rdata;
                        m_axi_gmem_rready <= 1'b0;
                        rd_state          <= RD_META_AR;
                    end
                end

                RD_META_AR: begin
                    m_axi_gmem_araddr  <= pkt_meta_base + ({32'd0, input_idx} << AXI_BYTE_SHIFT);
                    m_axi_gmem_arvalid <= 1'b1;
                    if (m_axi_gmem_arvalid && m_axi_gmem_arready) begin
                        m_axi_gmem_arvalid <= 1'b0;
                        m_axi_gmem_rready  <= 1'b1;
                        rd_state           <= RD_META_WAIT;
                    end
                end

                RD_META_WAIT: begin
                    if (m_axi_gmem_rvalid) begin
                        pkt_meta_word      <= m_axi_gmem_rdata;
                        m_axi_gmem_rready  <= 1'b0;
                        s_axis_pkt_tdata   <= pkt_data_word;
                        s_axis_pkt_tlast   <= m_axi_gmem_rdata[1];
                        s_axis_pkt_tuser   <= {7'd0, 2'd0, m_axi_gmem_rdata[7:2], m_axi_gmem_rdata[0]};
                        s_axis_pkt_tvalid  <= 1'b1;
                        rd_state           <= RD_FEED;
                    end
                end

                RD_FEED: begin
                    if (s_axis_pkt_tvalid && s_axis_pkt_tready) begin
                        s_axis_pkt_tvalid <= 1'b0;
                        input_idx <= input_idx + 1'b1;
                        if ((input_idx + 1'b1) >= pkt_flits) begin
                            rd_state    <= RD_DRAIN;
                            drain_count <= 32'd0;
                        end else begin
                            rd_state <= RD_DATA_AR;
                        end
                    end
                end

                RD_DRAIN: begin
                    if (!m_axis_rule_tvalid && !write_busy) begin
                        drain_count <= drain_count + 1'b1;
                    end

                    if (drain_count >= drain_cycles) begin
                        stats_write_req <= 1'b1;
                        rd_state        <= RD_STATS;
                    end
                end

                RD_STATS: begin
                    if (stats_write_done) begin
                        running  <= 1'b0;
                        ap_done  <= 1'b1;
                        rd_state <= RD_IDLE;
                    end
                end

                default: rd_state <= RD_IDLE;
            endcase
        end
    end

    always_comb begin
        write_addr_next = rule_out_base + ({32'd0, rule_write_count} << AXI_BYTE_SHIFT);
        write_data_next = m_axis_rule_tdata;
        if (stats_write_req) begin
            write_addr_next = stats_out_base;
            write_data_next = stats_word;
        end
    end

    always_ff @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            write_busy          <= 1'b0;
            write_is_stats      <= 1'b0;
            rule_write_count    <= 32'd0;
            stats_write_done    <= 1'b0;
            m_axi_gmem_awaddr   <= '0;
            m_axi_gmem_awvalid  <= 1'b0;
            m_axi_gmem_wdata    <= '0;
            m_axi_gmem_wvalid   <= 1'b0;
            m_axi_gmem_bready   <= 1'b0;
        end else begin
            stats_write_done <= 1'b0;

            if (ap_start && !running) begin
                rule_write_count <= 32'd0;
            end

            if (!write_busy) begin
                if (stats_write_req || (m_axis_rule_tvalid && m_axis_rule_tready)) begin
                    write_busy         <= 1'b1;
                    write_is_stats     <= stats_write_req;
                    m_axi_gmem_awaddr  <= write_addr_next;
                    m_axi_gmem_awvalid <= 1'b1;
                    m_axi_gmem_wdata   <= write_data_next;
                    m_axi_gmem_wvalid  <= 1'b1;
                    m_axi_gmem_bready  <= 1'b1;
                end
            end else begin
                if (m_axi_gmem_awvalid && m_axi_gmem_awready) begin
                    m_axi_gmem_awvalid <= 1'b0;
                end

                if (m_axi_gmem_wvalid && m_axi_gmem_wready) begin
                    m_axi_gmem_wvalid <= 1'b0;
                end

                if (m_axi_gmem_bvalid && m_axi_gmem_bready) begin
                    m_axi_gmem_bready <= 1'b0;
                    write_busy        <= 1'b0;
                    if (write_is_stats) begin
                        stats_write_done <= 1'b1;
                    end else begin
                        rule_write_count <= rule_write_count + 1'b1;
                    end
                end
            end
        end
    end

endmodule

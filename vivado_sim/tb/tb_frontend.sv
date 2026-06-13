// Testbench for string_matcher_wrapper (complete fast pattern matcher)
// Pipeline: Raw Packet → string_matcher_wrapper → Rule Outputs
// Modified for Vivado simulation

`timescale 1ns / 1ps
`include "/home/palhad/pigasus/vivado_sim/src/struct_s.sv"

module tb_frontend;

    //=================================================================================
    // Parameters
    //=================================================================================
    parameter CLK_PERIOD = 4;  // 250 MHz
    parameter PKT_FILE = "/home/palhad/pigasus/vivado_sim/data/output.pkt";

    //=================================================================================
    // Signals
    //=================================================================================
    logic clk;
    logic rst;
    
    // Raw packet input (512-bit) - combinationally driven from pkt_mem
    wire  [511:0] raw_pkt_data;
    logic         raw_pkt_valid;
    wire          raw_pkt_sop;
    wire          raw_pkt_eop;
    wire  [5:0]   raw_pkt_empty;
    logic         raw_pkt_ready;
    logic         raw_pkt_almost_full;
    
    // Metadata for string_matcher_wrapper
    metadata_t    meta_data;
    logic         meta_valid;
    logic         meta_ready;
    logic         meta_almost_full;
    
    // Output packet from string_matcher_wrapper
    logic [511:0] out_pkt_data;
    logic         out_pkt_valid;
    logic         out_pkt_sop;
    logic         out_pkt_eop;
    logic [5:0]   out_pkt_empty;
    logic [1:0]   out_pkt_channel;
    
    // Output metadata
    metadata_t    out_meta_data;
    logic         out_meta_valid;
    logic [1:0]   out_meta_channel;
    
    // Output user data (rule matches)
    logic [511:0] out_usr_data;
    logic         out_usr_valid;
    logic         out_usr_sop;
    logic         out_usr_eop;
    logic [5:0]   out_usr_empty;
    logic [1:0]   out_usr_channel;
    
    // Stats
    logic [31:0]  sm_bypass_af;
    logic [31:0]  sm_cdc_af;
    
    // Counters for statistics
    integer total_usr_valid_count;
    integer pkt_count;
    integer beat_count;
    integer reg_sm_pkt;
    integer reg_sm_meta;
    integer reg_sm_rule;
    integer reg_sm_check_pkt;
    integer reg_sm_check_pkt_sop;
    integer reg_sm_nocheck_pkt;
    integer sm_bypass_af_before_done;
    integer sm_bypass_af_after_done;
    
    // Metadata handshake tracking
    logic meta_pending;  // Track if metadata is waiting to be accepted

    //=================================================================================
    // Clock Generation
    //=================================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=================================================================================
    // string_matcher_wrapper Instance (complete fast pattern matcher)
    //=================================================================================
    string_matcher_wrapper sm_wrapper_inst (
        // Clocks & resets (use single clock for simulation)
        .clk(clk),
        .rst(rst),
        .front_clk(clk),
        .front_rst(rst),
        .back_clk(clk),
        .back_rst(rst),
        
        // Input packet
        .in_pkt_data(raw_pkt_data),
        .in_pkt_valid(raw_pkt_valid),
        .in_pkt_sop(raw_pkt_sop),
        .in_pkt_eop(raw_pkt_eop),
        .in_pkt_empty(raw_pkt_empty),
        .in_pkt_ready(raw_pkt_ready),
        .in_pkt_almost_full(raw_pkt_almost_full),
        
        // Input metadata
        .in_meta_data(meta_data),
        .in_meta_valid(meta_valid),
        .in_meta_ready(meta_ready),
        .in_meta_almost_full(meta_almost_full),
        
        // Input user data (tie-off, not used)
        .in_usr_data(512'b0),
        .in_usr_valid(1'b0),
        .in_usr_sop(1'b0),
        .in_usr_eop(1'b0),
        .in_usr_empty(6'b0),
        .in_usr_ready(),
        
        // Output packet
        .out_pkt_data(out_pkt_data),
        .out_pkt_valid(out_pkt_valid),
        .out_pkt_sop(out_pkt_sop),
        .out_pkt_eop(out_pkt_eop),
        .out_pkt_empty(out_pkt_empty),
        .out_pkt_ready(1'b1),
        .out_pkt_almost_full(1'b0),
        .out_pkt_channel(out_pkt_channel),
        
        // Output metadata
        .out_meta_data(out_meta_data),
        .out_meta_valid(out_meta_valid),
        .out_meta_ready(1'b1),
        .out_meta_almost_full(1'b0),
        .out_meta_channel(out_meta_channel),
        
        // Output user data (rule matches)
        .out_usr_data(out_usr_data),
        .out_usr_valid(out_usr_valid),
        .out_usr_sop(out_usr_sop),
        .out_usr_eop(out_usr_eop),
        .out_usr_empty(out_usr_empty),
        .out_usr_ready(1'b1),
        .out_usr_almost_full(1'b0),
        .out_usr_channel(out_usr_channel),
        
        // Stats
        .sm_bypass_af(sm_bypass_af),
        .sm_cdc_af(sm_cdc_af)
    );

    //=================================================================================
    // Packet reading and stimulus (Pigasus-style)
    // File format: 528 bits per line
    //   [524]     = startofpacket
    //   [520]     = endofpacket
    //   [517:512] = empty
    //   [511:0]   = data
    //=================================================================================
    localparam PKT_FILE_NB_LINES = 2200;  // Number of lines in packet file
    localparam DATA_WIDTH = 528;          // 528-bit format like Pigasus
    localparam INPUT_GAP_CYCLES = 1;      // Idle cycles after each accepted input beat
    localparam STOP_CNT = (PKT_FILE_NB_LINES * (INPUT_GAP_CYCLES + 16) + 5000);
    
    logic [DATA_WIDTH-1:0] pkt_mem [0:PKT_FILE_NB_LINES-1];
    logic [31:0] addr = 0;
    logic [31:0] cnt = 0;
    logic [31:0] input_gap_cnt = 0;
    logic        expected_done = 0;
    
    // Read packet file using $readmemh (Pigasus-style)
    initial begin : init_block
        integer i;
        for (i = 0; i < PKT_FILE_NB_LINES; i = i + 1) begin
            pkt_mem[i] = {DATA_WIDTH{1'b0}};
        end
        $readmemh(PKT_FILE, pkt_mem, 0, PKT_FILE_NB_LINES-1);
        // $display("INFO: Loaded %0d entries from %s", PKT_FILE_NB_LINES, PKT_FILE);
        // $display("DEBUG: pkt_mem[0] = %h", pkt_mem[0]);
    end
    
    // Combinational assignments for packet signals (Pigasus-style)
    assign raw_pkt_sop   = pkt_mem[addr][524];
    assign raw_pkt_eop   = pkt_mem[addr][520];
    assign raw_pkt_empty = pkt_mem[addr][517:512];
    assign raw_pkt_data  = pkt_mem[addr][511:0];
    
    //=================================================================================
    // Header parsing - same bit positions as Pigasus parser.sv
    // Extract protocol from IP header (byte 23 = IP protocol field)
    //=================================================================================
    // From parser.sv line 87: ip_prot = in_pkt_data[128*2+71:128*2+64] = bits [327:320]
    wire [7:0] ip_prot = raw_pkt_data[327:320];
    // Determine if packet is TCP or UDP based on IP protocol field
    wire is_tcp = (ip_prot == PROT_TCP);  // 0x06
    wire is_udp = (ip_prot == PROT_UDP);  // 0x11

    // Main clocked stimulus process - Fixed metadata timing
    // Key fix: Keep meta_valid HIGH until meta_ready accepts it
    always @(posedge clk) begin
        cnt <= cnt + 1;
        
        if (cnt == 0) begin
            // Initial reset
            rst <= 1;
            addr <= 0;
            raw_pkt_valid <= 0;
            meta_valid <= 0;
            meta_pending <= 0;
            meta_data <= 0;
            input_gap_cnt <= 0;
            expected_done <= 0;
            pkt_count <= 0;
            beat_count <= 0;
            total_usr_valid_count <= 0;
            reg_sm_pkt <= 0;
            reg_sm_meta <= 0;
            reg_sm_rule <= 0;
            reg_sm_check_pkt <= 0;
            reg_sm_check_pkt_sop <= 0;
            reg_sm_nocheck_pkt <= 0;
            sm_bypass_af_before_done <= 0;
            sm_bypass_af_after_done <= 0;
        end else if (cnt == 35) begin
            // Release reset
            rst <= 0;
            // $display("INFO: Starting simulation at time %0t", $time);
            // $display("INFO: Using string_matcher_wrapper (complete fast pattern matcher)");
        end else if (cnt >= 100) begin
            // Handle metadata handshake - keep valid until ready accepts
            if (meta_valid && meta_ready) begin
                // Metadata was accepted
                meta_pending <= 0;
                meta_valid <= 0;
                // $display("DEBUG: meta_ready accepted metadata at time %0t", $time);
            end
            
            // Pace the input stream so the standalone wrapper does not overfill the
            // bypass FIFO faster than the matcher/traffic-manager path can drain it.
            if (addr < PKT_FILE_NB_LINES) begin
                // On SOP, assert metadata and hold until accepted
                // Extract protocol from IP header (same as Pigasus parser.sv)
                if (raw_pkt_sop && raw_pkt_valid && !meta_pending && !meta_valid) begin
                    meta_valid <= 1;
                    meta_pending <= 1;
                    // Set protocol from IP header field (bits 327:320)
                    meta_data.prot <= ip_prot;  // Use actual protocol from packet
                    // Set last_7_bytes to all 1s (like Pigasus does for new flows)
                    meta_data.last_7_bytes <= 56'hffffffffffffff;
                    // $display("DEBUG: Asserting meta_valid for SOP at addr=%0d time=%0t, prot=%h (TCP=%b, UDP=%b)", 
                    //          addr, $time, ip_prot, is_tcp, is_udp);
                end
                
                // Advance address when packet is accepted
                if (raw_pkt_valid && raw_pkt_ready) begin
                    if (addr < PKT_FILE_NB_LINES - 1) begin
                        addr <= addr + 1;
                        input_gap_cnt <= INPUT_GAP_CYCLES;
                    end else begin
                        input_gap_cnt <= 0;
                    end
                    raw_pkt_valid <= 0;
                end else if (!raw_pkt_valid) begin
                    if (input_gap_cnt != 0) begin
                        input_gap_cnt <= input_gap_cnt - 1;
                        raw_pkt_valid <= 0;
                    end else begin
                        raw_pkt_valid <= 1;
                    end
                end
            end else begin
                raw_pkt_valid <= 0;
                input_gap_cnt <= 0;
            end
        end
        
        // Count input packets only when the SOP beat is accepted.
        if (raw_pkt_valid && raw_pkt_ready && raw_pkt_sop) begin
            pkt_count <= pkt_count + 1;
            // if (pkt_count < 3) begin
            //     $display("DEBUG: Sending pkt[%0d] at time %0t, sop=%b eop=%b data=%h", 
            //         pkt_count, $time, raw_pkt_sop, raw_pkt_eop, raw_pkt_data);
            // end
        end
        
        if (!expected_done &&
            (reg_sm_pkt == 100) &&
            (reg_sm_meta == 10) &&
            (reg_sm_rule == 10) &&
            (reg_sm_check_pkt == 10) &&
            (reg_sm_check_pkt_sop == 10) &&
            (reg_sm_nocheck_pkt == 90)) begin
            expected_done <= 1;
        end

        if (sm_wrapper_inst.pkt_almost_full) begin
            if (expected_done) begin
                sm_bypass_af_after_done <= sm_bypass_af_after_done + 1;
            end else begin
                sm_bypass_af_before_done <= sm_bypass_af_before_done + 1;
            end
        end

        // Stop simulation as soon as the expected SM counters are observed, or at timeout.
        if (expected_done || (cnt == STOP_CNT)) begin
            $display("======================================");
            $display("Simulation Complete");
            $display("TB_INPUT_GAP_CYCLES      :\t%0d", INPUT_GAP_CYCLES);
            $display("Total packets sent: %0d", pkt_count);
            $display("Total rule match outputs: %0d", total_usr_valid_count);
            $display("------------");
            $display("REG_SM_PKT                :\t%0d", reg_sm_pkt);
            $display("REG_SM_META               :\t%0d", reg_sm_meta);
            $display("REG_SM_RULE               :\t%0d", reg_sm_rule);
            $display("REG_SM_CHECK_PKT          :\t%0d", reg_sm_check_pkt);
            $display("REG_SM_CHECK_PKT_SOP      :\t%0d", reg_sm_check_pkt_sop);
            $display("REG_SM_NOCHECK_PKT        :\t%0d", reg_sm_nocheck_pkt);
            $display("REG_SM_BYPASS_AF          :\t%0d", sm_bypass_af);
            $display("REG_SM_BYPASS_AF_PRE_DONE :\t%0d", sm_bypass_af_before_done);
            $display("REG_SM_BYPASS_AF_POST_DONE:\t%0d", sm_bypass_af_after_done);
            $display("REG_SM_CDC_AF             :\t%0d", sm_cdc_af);
            $display("------------");
            $display("======================================");
            $finish;
        end
    end

    //=================================================================================
    // Output monitoring
    //=================================================================================
    always @(posedge clk) begin
        if (!rst) begin
            // Count valid rule output packets. A rule result may span multiple beats;
            // Pigasus REG_SM_RULE counts the SOP packet event.
            if (out_usr_valid) begin
                if (out_usr_sop) begin
                    total_usr_valid_count = total_usr_valid_count + 1;
                    reg_sm_rule <= reg_sm_rule + 1;
                end
                // $display("RULE_MATCH at time %0t: sop=%b eop=%b data=%h", 
                //     $time, out_usr_sop, out_usr_eop, out_usr_data);
                // $fdisplay(log_fd, "RULE: time=%0t sop=%b eop=%b data=%h", 
                //     $time, out_usr_sop, out_usr_eop, out_usr_data);
            end
            
            // Monitor output packets
            if (out_pkt_valid && out_pkt_sop) begin
                reg_sm_pkt <= reg_sm_pkt + 1;
                if (out_pkt_channel == 1) begin
                    reg_sm_check_pkt <= reg_sm_check_pkt + 1;
                    reg_sm_check_pkt_sop <= reg_sm_check_pkt_sop + 1;
                end else begin
                    reg_sm_nocheck_pkt <= reg_sm_nocheck_pkt + 1;
                end
                // $display("OUT_PKT at time %0t: sop=%b eop=%b channel=%d", 
                //     $time, out_pkt_sop, out_pkt_eop, out_pkt_channel);
            end
            
            // Monitor output metadata
            if (out_meta_valid) begin
                reg_sm_meta <= reg_sm_meta + 1;
                // $display("OUT_META at time %0t: channel=%d prot=%h", 
                //     $time, out_meta_channel, out_meta_data.prot);
            end
        end
    end

endmodule

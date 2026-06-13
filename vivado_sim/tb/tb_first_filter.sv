// Testbench for first_filter module
// Reads packets from output.pkt and feeds 256-bit data directly to first_filter
// Modified for Vivado simulation

`timescale 1ns / 1ps
`include "struct_s.sv"

module tb_first_filter;

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter CLK_PERIOD = 10;  // 100 MHz clock
    parameter PKT_FILE = "../data/output.pkt";
    parameter MAX_FLITS = 65536;  // Maximum number of flits to read
    
    // TCP Header offset: 14 (Eth) + 20 (IP) + 20 (TCP) = 54 bytes
    // But packet file uses 512-bit (64 byte) flits, so header is in first flit
    parameter HEADER_BYTES = 54;
    
    //=========================================================================
    // Clock and Reset
    //=========================================================================
    logic clk;
    logic rst;
    
    // Clock generation
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end
    
    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic [FP_DWIDTH-1:0]   in_data;
    logic                   in_valid;
    logic                   in_sop;
    logic                   in_eop;
    logic [FP_EWIDTH-1:0]   in_empty;
    
    logic [FP_DWIDTH-1:0]   out_data;
    logic                   out_valid;
    
    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    first_filter dut (
        .clk        (clk),
        .rst        (rst),
        .in_data    (in_data),
        .in_valid   (in_valid),
        .in_sop     (in_sop),
        .in_eop     (in_eop),
        .in_empty   (in_empty),
        .out_data   (out_data),
        .out_valid  (out_valid)
    );
    
    //=========================================================================
    // Packet Memory and Loading
    //=========================================================================
    // The packet file format from Pigasus:
    // Each line is 520 bits: 4 bits control + 4 bits empty + 512 bits data
    // Control: [3]=sop, [2]=eop, [1:0]=channel/reserved
    // First 4 hex chars = control+empty, remaining 128 hex chars = data
    
    logic [519:0] pkt_mem [0:MAX_FLITS-1];
    
    // Extracted fields from each flit
    logic [3:0]   flit_ctrl;
    logic [3:0]   flit_empty_nibble;
    logic [5:0]   flit_empty;
    logic [511:0] flit_data;
    logic         flit_sop;
    logic         flit_eop;
    
    integer num_flits;
    integer flit_idx;
    integer output_count;
    
    // File handle for output logging
    integer log_file;
    
    //=========================================================================
    // Load Packet File
    //=========================================================================
    initial begin
        $readmemh(PKT_FILE, pkt_mem);
        
        // Count valid flits (non-zero entries)
        num_flits = 0;
        for (int i = 0; i < MAX_FLITS; i++) begin
            if (pkt_mem[i] !== 0 && pkt_mem[i] !== 'x)
                num_flits = i + 1;
        end
        $display("[TB] Loaded %0d flits from %s", num_flits, PKT_FILE);
    end
    
    //=========================================================================
    // 512-bit to 256-bit Conversion
    //=========================================================================
    // The first_filter expects 256-bit input, but packet data is 512-bit
    // We'll split each 512-bit flit into two 256-bit beats
    
    typedef enum {
        ST_IDLE,
        ST_FIRST_HALF,
        ST_SECOND_HALF,
        ST_DONE
    } state_t;
    
    state_t state;
    logic [255:0] first_half_data;
    logic [255:0] second_half_data;
    logic pending_eop;
    logic pending_sop;
    logic [5:0] pending_empty;
    
    //=========================================================================
    // Main Stimulus
    //=========================================================================
    initial begin
        // Initialize signals
        in_data = 0;
        in_valid = 0;
        in_sop = 0;
        in_eop = 0;
        in_empty = 0;
        rst = 1;
        flit_idx = 0;
        output_count = 0;
        state = ST_IDLE;
        
        // Open log file
        log_file = $fopen("../data/first_filter_output.log", "w");
        if (log_file == 0) begin
            $display("[TB] ERROR: Cannot open output log file");
            $finish;
        end
        $fwrite(log_file, "# First Filter Output Log\n");
        $fwrite(log_file, "# Time, out_valid, out_data (hex)\n");
        
        // Wait for memory init
        #100;
        
        // Release reset
        @(posedge clk);
        rst = 0;
        $display("[TB] Reset released at time %0t", $time);
        
        #100;
        
        // Process all flits
        while (flit_idx < num_flits) begin
            // Read flit from memory
            // Format: [519:516] = control, [515:512] = empty nibble, [511:0] = data
            flit_ctrl = pkt_mem[flit_idx][519:516];
            flit_empty_nibble = pkt_mem[flit_idx][515:512];
            flit_empty = {2'b00, flit_empty_nibble};  // Extend to 6 bits
            flit_data = pkt_mem[flit_idx][511:0];
            flit_sop = flit_ctrl[0];  // Bit 0 is SOP based on Pigasus format
            flit_eop = flit_ctrl[2];  // Bit 2 is EOP based on Pigasus format
            
            // Debug: print flit info
            if (flit_sop || flit_eop) begin
                $display("[TB] Flit %0d: sop=%b, eop=%b, empty=%0d", 
                         flit_idx, flit_sop, flit_eop, flit_empty);
            end
            
            // Split 512-bit flit into two 256-bit halves
            // Data is big-endian: MSB first
            first_half_data = flit_data[511:256];   // Upper half
            second_half_data = flit_data[255:0];    // Lower half
            
            // Send first half (upper 256 bits)
            @(posedge clk);
            in_data = first_half_data;
            in_valid = 1;
            in_sop = flit_sop;  // SOP on first beat
            // EOP only if data fits entirely in first half (empty >= 32)
            if (flit_eop && flit_empty >= 32) begin
                in_eop = 1;
                in_empty = flit_empty - 32;  // Adjust empty for 256-bit
            end else begin
                in_eop = 0;
                in_empty = 0;
            end
            
            // Send second half (lower 256 bits) only if needed
            if (!(flit_eop && flit_empty >= 32)) begin
                @(posedge clk);
                in_data = second_half_data;
                in_valid = 1;
                in_sop = 0;
                in_eop = flit_eop;
                in_empty = flit_eop ? flit_empty : 0;
            end
            
            flit_idx++;
        end
        
        // Deassert valid
        @(posedge clk);
        in_valid = 0;
        in_sop = 0;
        in_eop = 0;
        
        // Wait for pipeline to flush
        repeat(20) @(posedge clk);
        
        // Close log and finish
        $fclose(log_file);
        $display("[TB] Simulation complete. %0d output samples captured.", output_count);
        $display("[TB] Output log written to first_filter_output.log");
        $finish;
    end
    
    //=========================================================================
    // Output Monitoring
    //=========================================================================
    always @(posedge clk) begin
        if (out_valid && !rst) begin
            output_count++;
            $fwrite(log_file, "%0t, 1, %064h\n", $time, out_data);
            
            // Print to console for first few outputs
            if (output_count <= 10) begin
                $display("[TB] Output %0d: out_data = %064h", output_count, out_data);
            end
        end
    end
    
    //=========================================================================
    // Timeout Watchdog
    //=========================================================================
    initial begin
        #1000000;  // 1ms timeout
        $display("[TB] ERROR: Simulation timeout!");
        $finish;
    end

endmodule

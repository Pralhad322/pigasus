// Behavioral Dual-Port ROM for Vivado/Xilinx
// Replaces Intel altera_syncram
//
// This is a simple synchronous read dual-port ROM
// with one-cycle read latency.

`timescale 1ns / 1ps

module rom_2port #(
    parameter DWIDTH = 64,
    parameter AWIDTH = 13,
    parameter MEM_SIZE = 8192,
    parameter INIT_FILE = "match_table.mem"
)(
    input  wire [AWIDTH-1:0] address_a,
    input  wire [AWIDTH-1:0] address_b,
    input  wire              clock,
    output reg  [DWIDTH-1:0] q_a,
    output reg  [DWIDTH-1:0] q_b
);

    // Memory array
    reg [DWIDTH-1:0] mem [0:MEM_SIZE-1];
    
    // Initialize memory from file
    initial begin
        // Use $readmemh for hex format
        $readmemh(INIT_FILE, mem);
        
        // Debug: report initialization
        $display("[rom_2port] Loaded %s with %0d entries of %0d bits", 
                 INIT_FILE, MEM_SIZE, DWIDTH);
    end
    
    // Synchronous read with registered output (1 cycle latency)
    always @(posedge clock) begin
        q_a <= mem[address_a];
        q_b <= mem[address_b];
    end

endmodule

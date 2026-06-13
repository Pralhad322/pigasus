// Behavioral dual-port ROM for Vivado simulation
// Replaces Intel/Altera altera_syncram primitive
// Loads memory from .ver files using $readmemh
`timescale 1 ps / 1 ps

module rom_2port (
    address_a,
    address_b,
    clock,
    q_a,
    q_b
);

    parameter DWIDTH = 16;
    parameter AWIDTH = 15;
    parameter MEM_SIZE = 32768;
    parameter INIT_FILE = "./hashtable0.mif";
    
    input  [AWIDTH-1:0]  address_a;
    input  [AWIDTH-1:0]  address_b;
    input                clock;
    output reg [DWIDTH-1:0]  q_a;
    output reg [DWIDTH-1:0]  q_b;

    // Memory array
    reg [DWIDTH-1:0] mem [0:MEM_SIZE-1];
    integer i;
    
    // Registered addresses for output pipeline
    reg [AWIDTH-1:0] addr_a_r;
    reg [AWIDTH-1:0] addr_b_r;
    
    // Initialize memory from INIT_FILE
    // The INIT_FILE parameter will be provided with correct .ver path from instantiation
    initial begin
        // Initialize to all zeros first
        for (i = 0; i < MEM_SIZE; i = i + 1) begin
            mem[i] = {DWIDTH{1'b0}};
        end
        
        // Load from file - expects .ver format (Verilog hex format with @address)
        $readmemh(INIT_FILE, mem);
    end
    
    // Dual-port read with output register (matches Altera behavior)
    always @(posedge clock) begin
        addr_a_r <= address_a;
        addr_b_r <= address_b;
    end
    
    always @(posedge clock) begin
        q_a <= mem[addr_a_r];
        q_b <= mem[addr_b_r];
    end

endmodule

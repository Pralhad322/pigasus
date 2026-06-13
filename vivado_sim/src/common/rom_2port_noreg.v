// Behavioral dual-port ROM (no output register) for Vivado simulation
// Replaces Intel/Altera altera_syncram primitive
// Loads memory using $readmemh
`timescale 1 ps / 1 ps

module rom_2port_noreg (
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
    
    // Initialize memory from INIT_FILE
    initial begin
        // Initialize to zeros first
        for (i = 0; i < MEM_SIZE; i = i + 1) begin
            mem[i] = {DWIDTH{1'b0}};
        end
        
        // Load from .ver file
        $readmemh(INIT_FILE, mem);
    end
    
    // Dual-port read without output register
    always @(posedge clock) begin
        q_a <= mem[address_a];
        q_b <= mem[address_b];
    end

endmodule

// Behavioral single-clock packet FIFO for Vivado simulation
// Replaces Intel fifo_pkt_wrapper_infill
`timescale 1 ps / 1 ps

module fifo_pkt_wrapper_infill #(
    parameter SYMBOLS_PER_BEAT   = 64,
    parameter BITS_PER_SYMBOL    = 8,
    parameter FIFO_DEPTH         = 512,
    parameter CHANNEL_WIDTH      = 0,
    parameter ERROR_WIDTH        = 0,
    parameter USE_PACKETS        = 1
) (
    input  wire         clk,
    input  wire         reset,
    input  wire         csr_address,
    input  wire         csr_read,
    input  wire         csr_write,
    output wire [31:0]  csr_readdata,
    input  wire [31:0]  csr_writedata,
    input  wire [SYMBOLS_PER_BEAT*BITS_PER_SYMBOL-1:0] in_data,
    input  wire         in_valid,
    output wire         in_ready,
    input  wire         in_startofpacket,
    input  wire         in_endofpacket,
    input  wire [5:0]   in_empty,
    output wire [SYMBOLS_PER_BEAT*BITS_PER_SYMBOL-1:0] out_data,
    output wire         out_valid,
    input  wire         out_ready,
    output wire         out_startofpacket,
    output wire         out_endofpacket,
    output wire [5:0]   out_empty
);

localparam DATA_WIDTH = SYMBOLS_PER_BEAT * BITS_PER_SYMBOL;
localparam FIFO_WIDTH = DATA_WIDTH + 1 + 1 + 6; // data + sop + eop + empty

// FIFO storage
reg [FIFO_WIDTH-1:0] fifo_mem [0:FIFO_DEPTH-1];
reg [$clog2(FIFO_DEPTH):0] wr_ptr = 0;
reg [$clog2(FIFO_DEPTH):0] rd_ptr = 0;
reg [$clog2(FIFO_DEPTH):0] count = 0;

wire fifo_full = (count >= FIFO_DEPTH - 2);
wire fifo_empty = (count == 0);

assign in_ready = !fifo_full;
assign out_valid = !fifo_empty;
assign csr_readdata = {{(32-$clog2(FIFO_DEPTH)-1){1'b0}}, count};

// Pack input
wire [FIFO_WIDTH-1:0] fifo_in = {in_empty, in_endofpacket, in_startofpacket, in_data};

// Unpack output
wire [FIFO_WIDTH-1:0] fifo_out = fifo_mem[rd_ptr[$clog2(FIFO_DEPTH)-1:0]];
assign out_data = fifo_out[DATA_WIDTH-1:0];
assign out_startofpacket = fifo_out[DATA_WIDTH];
assign out_endofpacket = fifo_out[DATA_WIDTH+1];
assign out_empty = fifo_out[DATA_WIDTH+7:DATA_WIDTH+2];

// FIFO logic (single clock domain)
always @(posedge clk) begin
    if (reset) begin
        wr_ptr <= 0;
        rd_ptr <= 0;
        count <= 0;
    end else begin
        // Write
        if (in_valid && in_ready) begin
            fifo_mem[wr_ptr[$clog2(FIFO_DEPTH)-1:0]] <= fifo_in;
            wr_ptr <= wr_ptr + 1;
        end
        // Read
        if (out_valid && out_ready) begin
            rd_ptr <= rd_ptr + 1;
        end
        // Count update
        case ({in_valid && in_ready, out_valid && out_ready})
            2'b10: count <= count + 1;
            2'b01: count <= count - 1;
            default: count <= count;
        endcase
    end
end

endmodule

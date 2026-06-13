// Behavioral dual-clock FIFO for Vivado simulation
// Replaces Intel dc_fifo_wrapper_infill
`timescale 1 ps / 1 ps

module dc_fifo_wrapper_infill #(
    parameter SYMBOLS_PER_BEAT   = 64,
    parameter BITS_PER_SYMBOL    = 8,
    parameter FIFO_DEPTH         = 512,
    parameter CHANNEL_WIDTH      = 0,
    parameter ERROR_WIDTH        = 0,
    parameter USE_PACKETS        = 1,
    parameter USE_IN_FILL_LEVEL  = 1,
    parameter USE_OUT_FILL_LEVEL = 0,
    parameter WR_SYNC_DEPTH      = 3,
    parameter RD_SYNC_DEPTH      = 3
) (
    input  wire         in_clk,
    input  wire         in_reset_n,
    input  wire         out_clk,
    input  wire         out_reset_n,
    input  wire         in_csr_address,
    input  wire         in_csr_read,
    input  wire         in_csr_write,
    output wire [31:0]  in_csr_readdata,
    input  wire [31:0]  in_csr_writedata,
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

// Synchronization for dual clock (simplified for simulation)
reg [$clog2(FIFO_DEPTH):0] wr_ptr_sync1, wr_ptr_sync2;
reg [$clog2(FIFO_DEPTH):0] rd_ptr_sync1, rd_ptr_sync2;

wire fifo_full = (count >= FIFO_DEPTH - 2);
wire fifo_empty = (count == 0);

assign in_ready = !fifo_full;
assign out_valid = !fifo_empty;
assign in_csr_readdata = {{(32-$clog2(FIFO_DEPTH)-1){1'b0}}, count};

// Pack input
wire [FIFO_WIDTH-1:0] fifo_in = {in_empty, in_endofpacket, in_startofpacket, in_data};

// Unpack output
wire [FIFO_WIDTH-1:0] fifo_out = fifo_mem[rd_ptr[$clog2(FIFO_DEPTH)-1:0]];
assign out_data = fifo_out[DATA_WIDTH-1:0];
assign out_startofpacket = fifo_out[DATA_WIDTH];
assign out_endofpacket = fifo_out[DATA_WIDTH+1];
assign out_empty = fifo_out[DATA_WIDTH+7:DATA_WIDTH+2];

// Write logic (in_clk domain)
always @(posedge in_clk or negedge in_reset_n) begin
    if (!in_reset_n) begin
        wr_ptr <= 0;
    end else if (in_valid && in_ready) begin
        fifo_mem[wr_ptr[$clog2(FIFO_DEPTH)-1:0]] <= fifo_in;
        wr_ptr <= wr_ptr + 1;
    end
end

// Read logic (out_clk domain)
always @(posedge out_clk or negedge out_reset_n) begin
    if (!out_reset_n) begin
        rd_ptr <= 0;
    end else if (out_valid && out_ready) begin
        rd_ptr <= rd_ptr + 1;
    end
end

// Count logic (simplified - assumes clocks are close in frequency)
always @(posedge in_clk or negedge in_reset_n) begin
    if (!in_reset_n) begin
        count <= 0;
    end else begin
        case ({in_valid && in_ready, out_valid && out_ready})
            2'b10: count <= count + 1;
            2'b01: count <= (count > 0) ? count - 1 : 0;
            default: count <= count;
        endcase
    end
end

endmodule

// Behavioral single-clock packet FIFO (MLAB variant) for Vivado simulation
// Replaces Intel fifo_pkt_wrapper_infill_mlab
`timescale 1 ps / 1 ps

module fifo_pkt_wrapper_infill_mlab #(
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

// Instantiate base behavioral model
fifo_pkt_wrapper_infill #(
    .SYMBOLS_PER_BEAT(SYMBOLS_PER_BEAT),
    .BITS_PER_SYMBOL(BITS_PER_SYMBOL),
    .FIFO_DEPTH(FIFO_DEPTH),
    .CHANNEL_WIDTH(CHANNEL_WIDTH),
    .ERROR_WIDTH(ERROR_WIDTH),
    .USE_PACKETS(USE_PACKETS)
) base_fifo (
    .clk(clk),
    .reset(reset),
    .csr_address(csr_address),
    .csr_read(csr_read),
    .csr_write(csr_write),
    .csr_readdata(csr_readdata),
    .csr_writedata(csr_writedata),
    .in_data(in_data),
    .in_valid(in_valid),
    .in_ready(in_ready),
    .in_startofpacket(in_startofpacket),
    .in_endofpacket(in_endofpacket),
    .in_empty(in_empty),
    .out_data(out_data),
    .out_valid(out_valid),
    .out_ready(out_ready),
    .out_startofpacket(out_startofpacket),
    .out_endofpacket(out_endofpacket),
    .out_empty(out_empty)
);

endmodule

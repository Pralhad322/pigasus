// Behavioral single-clock FIFO (MLAB variant, no packet signals) for Vivado simulation
// Replaces Intel fifo_wrapper_infill_mlab
`timescale 1 ps / 1 ps

module fifo_wrapper_infill_mlab #(
    parameter SYMBOLS_PER_BEAT   = 64,
    parameter BITS_PER_SYMBOL    = 8,
    parameter FIFO_DEPTH         = 512,
    parameter CHANNEL_WIDTH      = 0,
    parameter ERROR_WIDTH        = 0,
    parameter USE_PACKETS        = 0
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
    output wire [SYMBOLS_PER_BEAT*BITS_PER_SYMBOL-1:0] out_data,
    output wire         out_valid,
    input  wire         out_ready
);

// Instantiate base behavioral model
fifo_wrapper_infill #(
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
    .out_data(out_data),
    .out_valid(out_valid),
    .out_ready(out_ready)
);

endmodule

// Behavioral dual-clock FIFO (MLAB variant) for Vivado simulation
// Replaces Intel dc_fifo_wrapper_infill_mlab
`timescale 1 ps / 1 ps

module dc_fifo_wrapper_infill_mlab #(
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

// Instantiate the base behavioral model
dc_fifo_wrapper_infill #(
    .SYMBOLS_PER_BEAT(SYMBOLS_PER_BEAT),
    .BITS_PER_SYMBOL(BITS_PER_SYMBOL),
    .FIFO_DEPTH(FIFO_DEPTH),
    .CHANNEL_WIDTH(CHANNEL_WIDTH),
    .ERROR_WIDTH(ERROR_WIDTH),
    .USE_PACKETS(USE_PACKETS),
    .USE_IN_FILL_LEVEL(USE_IN_FILL_LEVEL),
    .USE_OUT_FILL_LEVEL(USE_OUT_FILL_LEVEL),
    .WR_SYNC_DEPTH(WR_SYNC_DEPTH),
    .RD_SYNC_DEPTH(RD_SYNC_DEPTH)
) base_fifo (
    .in_clk(in_clk),
    .in_reset_n(in_reset_n),
    .out_clk(out_clk),
    .out_reset_n(out_reset_n),
    .in_csr_address(in_csr_address),
    .in_csr_read(in_csr_read),
    .in_csr_write(in_csr_write),
    .in_csr_readdata(in_csr_readdata),
    .in_csr_writedata(in_csr_writedata),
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

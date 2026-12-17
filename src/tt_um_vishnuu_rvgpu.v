// Tiny Tapeout IHP wrapper: RV32E CPU + 4-lane 16-bit GPU,
// ROM firmware, host-loaded vector buffers over UART.
// SPDX-License-Identifier: Apache-2.0
`default_nettype none
module tt_um_vishnuu_rvgpu (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire        halted, fault, gpu_busy, uart_tx;
    wire [31:0] debug_code;

    soc_rom u_soc (
        .clk(clk),
        .rst_n(rst_n & ena),
        .uart_rx_pin(ui_in[0]),
        .uart_tx_pin(uart_tx),
        .halted(halted),
        .fault(fault),
        .gpu_busy(gpu_busy),
        .debug_code(debug_code)
    );

    // ui[0] UART_RX; uo[0] UART_TX, uo[4] GPU_BUSY, uo[5] HALTED,
    // uo[6] FAULT, uo[7] DEBUG0; uio[7:0] debug_code[7:0] (output)
    assign uo_out  = {debug_code[0], fault, halted, gpu_busy,
                      3'b000, uart_tx};
    assign uio_out = debug_code[7:0];
    assign uio_oe  = 8'hFF;

    wire _unused = &{ui_in[7:1], uio_in, debug_code[31:8], 1'b0};
endmodule
`default_nettype wire

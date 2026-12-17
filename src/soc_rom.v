// Tiny Tapeout SoC v0.3: ROM firmware + host-loaded vector buffers.
// Host protocol over UART (115200 8N1 at 20 MHz):
//   'A' + 64 bytes : load A[0..31] little-endian 16-bit
//   'B' + 64 bytes : load B[0..31]
//   'O' + 1 byte   : select GPU op (0 ADD 1 SUB 2 AND 3 OR 4 XOR 5 SHL1 6 SHR1)
//   'R'            : run (release CPU from reset; ROM launches GPU)
//   'C'            : read back C[0..31] as 64 bytes little-endian
//   'S'            : read status byte {halted, fault, gpu_busy}
// A/B buffers are consumed by a run; reload before running again.
`default_nettype none
module soc_rom #(parameter BAUD_DIV = 174) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        uart_rx_pin,
    output wire        uart_tx_pin,
    output wire        halted,
    output wire        fault,
    output wire        gpu_busy,
    output reg  [31:0] debug_code
);
    // ---- vector buffers (shift registers, 32 x 16-bit each) ----
    reg [511:0] a_buf, b_buf, c_buf;
    wire [63:0] c_lanes;
    wire        gpu_shift;

    // ---- host UART ----
    wire [7:0] rx_data;
    wire       rx_valid;
    reg  [7:0] tx_data;
    reg        tx_start;
    wire       tx_busy;

    uart_rx #(.BAUD_DIV(BAUD_DIV)) u_rx (
        .clk(clk), .rst_n(rst_n), .rx(uart_rx_pin),
        .data(rx_data), .valid(rx_valid));
    uart_tx #(.BAUD_DIV(BAUD_DIV)) u_tx (
        .clk(clk), .rst_n(rst_n), .data(tx_data), .start(tx_start),
        .tx(uart_tx_pin), .busy(tx_busy));

    // ---- host loader FSM ----
    localparam H_CMD = 3'd0, H_LOAD_A = 3'd1, H_LOAD_B = 3'd2,
               H_OP = 3'd3, H_SEND_C = 3'd4, H_SEND_WAIT = 3'd5,
               H_SEND_S = 3'd6;
    reg [2:0]  h_state;
    reg [6:0]  byte_cnt;
    reg [7:0]  low_byte;
    reg [2:0]  host_op;
    reg        run_latch;
    reg        send_is_status;

    wire load_elem = rx_valid && byte_cnt[0];
    wire [15:0] load_word = {rx_data, low_byte};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            h_state <= H_CMD; byte_cnt <= 0; low_byte <= 0;
            host_op <= 0; run_latch <= 1'b0; tx_start <= 1'b0;
            tx_data <= 0; send_is_status <= 1'b0;
        end else begin
            tx_start <= 1'b0;

            case (h_state)
                H_CMD: if (rx_valid) begin
                    byte_cnt <= 0;
                    case (rx_data)
                        8'h41: begin h_state <= H_LOAD_A; run_latch <= 1'b0; end
                        8'h42: begin h_state <= H_LOAD_B; run_latch <= 1'b0; end
                        8'h4F: h_state <= H_OP;
                        8'h52: run_latch <= 1'b1;               // 'R'
                        8'h43: begin h_state <= H_SEND_C; send_is_status <= 1'b0; end
                        8'h53: begin h_state <= H_SEND_S; send_is_status <= 1'b1; end
                        default: begin end
                    endcase
                end
                H_LOAD_A, H_LOAD_B: if (rx_valid) begin
                    if (!byte_cnt[0]) begin
                        low_byte <= rx_data;
                    end
                    if (byte_cnt == 7'd63)
                        h_state <= H_CMD;
                    else
                        byte_cnt <= byte_cnt + 7'd1;
                end
                H_OP: if (rx_valid) begin
                    host_op <= rx_data[2:0];
                    h_state <= H_CMD;
                end
                H_SEND_C: if (!tx_busy) begin
                    tx_data <= c_buf[7:0];
                    tx_start <= 1'b1;
                    h_state <= H_SEND_WAIT;
                end
                H_SEND_S: if (!tx_busy) begin
                    tx_data <= {5'd0, halted, fault, gpu_busy};
                    tx_start <= 1'b1;
                    h_state <= H_SEND_WAIT;
                end
                H_SEND_WAIT: if (!tx_busy && !tx_start) begin
                    if (send_is_status || byte_cnt == 7'd63) begin
                        h_state <= H_CMD;
                        byte_cnt <= 0;
                    end else begin
                        byte_cnt <= byte_cnt + 7'd1;
                        h_state <= H_SEND_C;
                    end
                end
                default: h_state <= H_CMD;
            endcase
        end
    end

    // ---- vector buffer shifts (enable-style for area) ----
    wire load_a_elem = (h_state == H_LOAD_A) && rx_valid && byte_cnt[0];
    wire load_b_elem = (h_state == H_LOAD_B) && rx_valid && byte_cnt[0];
    wire send_c_byte = (h_state == H_SEND_C) && !tx_busy;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_buf <= 0; b_buf <= 0; c_buf <= 0;
        end else begin
            if (load_a_elem)
                a_buf <= {load_word, a_buf[511:16]};
            else if (gpu_shift)
                a_buf <= {64'd0, a_buf[511:64]};
            if (load_b_elem)
                b_buf <= {load_word, b_buf[511:16]};
            else if (gpu_shift)
                b_buf <= {64'd0, b_buf[511:64]};
            if (gpu_shift)
                c_buf <= {c_lanes, c_buf[511:64]};
            else if (send_c_byte)
                c_buf <= {8'd0, c_buf[511:8]};
        end
    end

    // ---- CPU + ROM ----
    wire [31:0] imem_addr, imem_rdata;
    firmware_rom u_rom (.addr(imem_addr), .data(imem_rdata));

    wire [31:0] bus_addr, bus_wdata;
    wire        bus_we;
    wire [3:0]  bus_be;
    reg  [31:0] bus_rdata;
    wire [31:0] gpu_mmio_rdata;
    wire        is_mmio = bus_addr[31:28] == 4'h1;

    always @* begin
        if (bus_addr[5:0] == 6'h20)
            bus_rdata = debug_code;
        else if (bus_addr[5:0] == 6'h34)
            bus_rdata = {29'd0, host_op};
        else
            bus_rdata = gpu_mmio_rdata;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            debug_code <= 32'd0;
        else if (bus_we && is_mmio && bus_addr[5:0] == 6'h20)
            debug_code <= bus_wdata;
    end

    cpu_rv32e_small u_cpu (
        .clk(clk), .rst_n(rst_n & run_latch),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .bus_addr(bus_addr), .bus_we(bus_we), .bus_be(bus_be),
        .bus_wdata(bus_wdata), .bus_rdata(bus_rdata),
        .bus_ready(1'b1), .halted(halted), .fault(fault));

    gpu_stream4 u_gpu (
        .clk(clk), .rst_n(rst_n & run_latch),
        .mmio_we(bus_we && is_mmio),
        .mmio_addr(bus_addr[5:0]),
        .mmio_wdata(bus_wdata),
        .mmio_rdata(gpu_mmio_rdata),
        .a_lanes(a_buf[63:0]),
        .b_lanes(b_buf[63:0]),
        .c_lanes(c_lanes),
        .shift_en(gpu_shift),
        .busy(gpu_busy));

    wire _unused = &{bus_be, load_elem, 1'b0};
endmodule
`default_nettype wire

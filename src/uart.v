// Minimal 8N1 UART. BAUD_DIV = clk_hz / baud (20 MHz / 115200 = 174).
`default_nettype none
module uart_rx #(parameter BAUD_DIV = 174) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        valid
);
    reg [15:0] cnt;
    reg [3:0]  bit_idx;
    reg        busy;
    reg [7:0]  shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt <= 0; bit_idx <= 0; busy <= 1'b0; valid <= 1'b0;
            data <= 0; shift <= 0;
        end else begin
            valid <= 1'b0;
            if (!busy) begin
                if (!rx) begin
                    busy <= 1'b1;
                    cnt <= BAUD_DIV / 2;
                    bit_idx <= 0;
                end
            end else if (cnt != 0) begin
                cnt <= cnt - 16'd1;
            end else begin
                cnt <= BAUD_DIV - 1;
                if (bit_idx == 0) begin
                    bit_idx <= 1;              // start bit centre passed
                end else if (bit_idx <= 8) begin
                    shift[bit_idx - 1] <= rx;
                    bit_idx <= bit_idx + 4'd1;
                end else begin
                    busy <= 1'b0;
                    data <= shift;
                    valid <= 1'b1;
                end
            end
        end
    end
endmodule

module uart_tx #(parameter BAUD_DIV = 174) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] data,
    input  wire       start,
    output reg        tx,
    output reg        busy
);
    reg [15:0] cnt;
    reg [3:0]  bit_idx;
    reg [9:0]  shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt <= 0; bit_idx <= 0; busy <= 1'b0; tx <= 1'b1; shift <= 10'h3FF;
        end else if (!busy) begin
            tx <= 1'b1;
            if (start) begin
                shift <= {1'b1, data, 1'b0};
                busy <= 1'b1;
                cnt <= BAUD_DIV - 1;
                bit_idx <= 0;
                tx <= 1'b0;
            end
        end else if (cnt != 0) begin
            cnt <= cnt - 16'd1;
        end else begin
            cnt <= BAUD_DIV - 1;
            if (bit_idx == 9) begin
                busy <= 1'b0;
                tx <= 1'b1;
            end else begin
                bit_idx <= bit_idx + 4'd1;
                shift <= {1'b1, shift[9:1]};
                tx <= shift[1];
            end
        end
    end
endmodule
`default_nettype wire

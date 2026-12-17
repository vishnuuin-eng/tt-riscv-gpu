// Streaming GPU core: 4 lanes x 16-bit over shift-register vector buffers.
// A/B buffers shift right by 4 elements per cycle; results shift into C.
// Ops: 0 ADD, 1 SUB, 2 AND, 3 OR, 4 XOR, 5 SHL1, 6 SHR1, 7 ADD
`default_nettype none
module gpu_stream4 (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         mmio_we,
    input  wire [5:0]   mmio_addr,
    input  wire [31:0]  mmio_wdata,
    output reg  [31:0]  mmio_rdata,
    input  wire [63:0]  a_lanes,
    input  wire [63:0]  b_lanes,
    output wire [63:0]  c_lanes,
    output wire         shift_en,
    output wire         busy
);
    reg [15:0] reg_len;
    reg [2:0]  reg_op;
    reg [15:0] idx;
    reg [15:0] cycles;
    reg        running, done;

    assign busy = running;
    assign shift_en = running;
    wire start_pulse = mmio_we && (mmio_addr == 6'h14) && mmio_wdata[0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_len <= 0; reg_op <= 0; idx <= 0; cycles <= 0;
            running <= 1'b0; done <= 1'b0;
        end else begin
            if (mmio_we && !running) begin
                case (mmio_addr)
                    6'h0C: reg_len <= mmio_wdata[15:0];
                    6'h10: reg_op  <= mmio_wdata[2:0];
                    default: begin end
                endcase
            end
            if (start_pulse && !running) begin
                idx <= 0; cycles <= 0;
                done <= (reg_len == 0);
                running <= (reg_len != 0);
            end else if (running) begin
                cycles <= cycles + 16'd1;
                if (idx + 16'd4 >= reg_len) begin
                    running <= 1'b0; done <= 1'b1;
                end else begin
                    idx <= idx + 16'd4;
                end
            end
        end
    end

    always @* begin
        case (mmio_addr)
            6'h0C: mmio_rdata = {16'd0, reg_len};
            6'h10: mmio_rdata = {29'd0, reg_op};
            6'h18: mmio_rdata = {30'd0, done, running};
            6'h1C: mmio_rdata = {16'd0, cycles};
            default: mmio_rdata = 32'd0;
        endcase
    end

    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : lane
            wire [15:0] a = a_lanes[g*16 +: 16];
            wire [15:0] b = b_lanes[g*16 +: 16];
            reg  [15:0] r;
            always @* begin
                case (reg_op)
                    3'd0: r = a + b;
                    3'd1: r = a - b;
                    3'd2: r = a & b;
                    3'd3: r = a | b;
                    3'd4: r = a ^ b;
                    3'd5: r = {a[14:0], 1'b0};
                    3'd6: r = {1'b0, a[15:1]};
                    default: r = a + b;
                endcase
            end
            assign c_lanes[g*16 +: 16] = r;
        end
    endgenerate
endmodule
`default_nettype wire

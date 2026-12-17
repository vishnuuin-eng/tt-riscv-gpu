// Tiny Tapeout-sized multicycle RV32E core (16 registers,
// iterative 1-bit-per-cycle shifts instead of a barrel shifter).
// Original: simple multicycle RV32I core for the CPU+GPU SoC v0.1.
// Supports LUI, AUIPC, JAL, JALR, branches, loads, stores, OP-IMM, OP.
// ECALL/EBREAK halt. No M/C extensions, interrupts, or privilege modes yet.
`default_nettype none
module cpu_rv32e_small (
    input  wire        clk,
    input  wire        rst_n,
    // instruction memory (async read)
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_rdata,
    // data bus
    output wire [31:0] bus_addr,
    output wire        bus_we,
    output wire [3:0]  bus_be,
    output wire [31:0] bus_wdata,
    input  wire [31:0] bus_rdata,
    input  wire        bus_ready,
    output reg         halted,
    output reg         fault
);
    localparam S_FETCH = 3'd0, S_EXEC = 3'd1, S_MEM = 3'd2, S_HALT = 3'd3, S_SHIFT = 3'd4;
    reg [2:0]  state;
    reg [31:0] shift_reg;
    reg [4:0]  shift_cnt;
    reg [31:0] pc;
    reg [31:0] instr;
    reg [31:0] regs [0:15];

    assign imem_addr = pc;

    wire [6:0] opcode = instr[6:0];
    wire [4:0] rd     = instr[11:7];
    wire [2:0] funct3 = instr[14:12];
    wire [4:0] rs1    = instr[19:15];
    wire [4:0] rs2    = instr[24:20];
    wire [6:0] funct7 = instr[31:25];

    wire [31:0] rs1_val = (rs1[3:0] == 4'd0) ? 32'd0 : regs[rs1[3:0]];
    wire [31:0] rs2_val = (rs2[3:0] == 4'd0) ? 32'd0 : regs[rs2[3:0]];

    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7],
                         instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'd0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12],
                         instr[20], instr[30:21], 1'b0};

    wire is_lui    = opcode == 7'b0110111;
    wire is_auipc  = opcode == 7'b0010111;
    wire is_jal    = opcode == 7'b1101111;
    wire is_jalr   = opcode == 7'b1100111;
    wire is_branch = opcode == 7'b1100011;
    wire is_load   = opcode == 7'b0000011;
    wire is_store  = opcode == 7'b0100011;
    wire is_opimm  = opcode == 7'b0010011;
    wire is_op     = opcode == 7'b0110011;
    wire is_system = opcode == 7'b1110011;
    wire is_fence  = opcode == 7'b0001111;

    // ALU
    wire [31:0] alu_b = is_op ? rs2_val : imm_i;
    reg  [31:0] alu_result;
    always @* begin
        case (funct3)
            3'b000: alu_result = (is_op && funct7[5]) ? rs1_val - alu_b
                                                      : rs1_val + alu_b;
            3'b001: alu_result = shift_reg;
            3'b010: alu_result = ($signed(rs1_val) < $signed(alu_b)) ? 32'd1 : 32'd0;
            3'b011: alu_result = (rs1_val < alu_b) ? 32'd1 : 32'd0;
            3'b100: alu_result = rs1_val ^ alu_b;
            3'b101: alu_result = shift_reg;
            3'b110: alu_result = rs1_val | alu_b;
            3'b111: alu_result = rs1_val & alu_b;
            default: alu_result = 32'd0;
        endcase
    end

    wire is_shift = (is_op || is_opimm) && (funct3 == 3'b001 || funct3 == 3'b101);
    wire [31:0] shift_next = (funct3 == 3'b001) ? {shift_reg[30:0], 1'b0} :
                             funct7[5] ? {shift_reg[31], shift_reg[31:1]}
                                       : {1'b0, shift_reg[31:1]};

    reg branch_taken;
    always @* begin
        case (funct3)
            3'b000: branch_taken = rs1_val == rs2_val;
            3'b001: branch_taken = rs1_val != rs2_val;
            3'b100: branch_taken = $signed(rs1_val) < $signed(rs2_val);
            3'b101: branch_taken = $signed(rs1_val) >= $signed(rs2_val);
            3'b110: branch_taken = rs1_val < rs2_val;
            3'b111: branch_taken = rs1_val >= rs2_val;
            default: branch_taken = 1'b0;
        endcase
    end

    wire [31:0] mem_addr = rs1_val + (is_store ? imm_s : imm_i);
    assign bus_addr  = mem_addr;
    assign bus_we    = (state == S_MEM) && is_store;
    assign bus_wdata = rs2_val << (8 * mem_addr[1:0]);
    assign bus_be    = (funct3 == 3'b000) ? (4'b0001 << mem_addr[1:0]) :
                       (funct3 == 3'b001) ? (4'b0011 << mem_addr[1:0]) :
                                            4'b1111;

    // load data extraction
    wire [31:0] load_shifted = bus_rdata >> (8 * mem_addr[1:0]);
    reg  [31:0] load_data;
    always @* begin
        case (funct3)
            3'b000: load_data = {{24{load_shifted[7]}}, load_shifted[7:0]};
            3'b001: load_data = {{16{load_shifted[15]}}, load_shifted[15:0]};
            3'b100: load_data = {24'd0, load_shifted[7:0]};
            3'b101: load_data = {16'd0, load_shifted[15:0]};
            default: load_data = load_shifted;
        endcase
    end

    wire writes_rd = is_lui || is_auipc || is_jal || is_jalr ||
                     is_opimm || is_op || is_load;
    reg [31:0] wb_data;
    always @* begin
        if (is_lui)        wb_data = imm_u;
        else if (is_auipc) wb_data = pc + imm_u;
        else if (is_jal || is_jalr) wb_data = pc + 32'd4;
        else if (is_load)  wb_data = load_data;
        else               wb_data = alu_result;
    end

    wire [31:0] next_pc = is_jal ? pc + imm_j :
                          is_jalr ? (rs1_val + imm_i) & ~32'd1 :
                          (is_branch && branch_taken) ? pc + imm_b :
                          pc + 32'd4;

    wire known = is_lui || is_auipc || is_jal || is_jalr || is_branch ||
                 is_load || is_store || is_opimm || is_op || is_system ||
                 is_fence;

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state  <= S_FETCH;
            pc     <= 32'd0;
            instr  <= 32'd0;
            halted <= 1'b0;
            fault  <= 1'b0;
            shift_reg <= 32'd0;
            shift_cnt <= 5'd0;
            for (i = 0; i < 16; i = i + 1) regs[i] <= 32'd0;
        end else begin
            case (state)
                S_FETCH: begin
                    instr <= imem_rdata;
                    state <= S_EXEC;
                end
                S_EXEC: begin
                    if (!known) begin
                        fault  <= 1'b1;
                        halted <= 1'b1;
                        state  <= S_HALT;
                    end else if (is_system) begin
                        halted <= 1'b1;
                        state  <= S_HALT;
                    end else if (is_shift && alu_b[4:0] != 5'd0) begin
                        shift_reg <= rs1_val;
                        shift_cnt <= alu_b[4:0];
                        state <= S_SHIFT;
                    end else if (is_load || is_store) begin
                        state <= S_MEM;
                    end else begin
                        if (writes_rd && rd[3:0] != 4'd0) regs[rd[3:0]] <= wb_data;
                        pc    <= next_pc;
                        state <= S_FETCH;
                    end
                end
                S_MEM: begin
                    if (bus_ready) begin
                        if (is_load && rd[3:0] != 4'd0) regs[rd[3:0]] <= wb_data;
                        pc    <= pc + 32'd4;
                        state <= S_FETCH;
                    end
                end
                S_SHIFT: begin
                    if (shift_cnt == 5'd1) begin
                        if (rd[3:0] != 4'd0) regs[rd[3:0]] <= shift_next;
                        pc    <= pc + 32'd4;
                        state <= S_FETCH;
                    end else begin
                        shift_reg <= shift_next;
                        shift_cnt <= shift_cnt - 5'd1;
                    end
                end
                default: state <= S_HALT;
            endcase
        end
    end
endmodule
`default_nettype wire

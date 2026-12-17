// ROM firmware generated from sw/rom_main.S - do not edit by hand.
`default_nettype none
module firmware_rom (input wire [31:0] addr, output reg [31:0] data);
    always @* begin
        case (addr[7:2])
            6'd0: data = 32'h100002b7;
            6'd1: data = 32'h00000313;
            6'd2: data = 32'h0062a023;
            6'd3: data = 32'h02000313;
            6'd4: data = 32'h0062a223;
            6'd5: data = 32'h04000313;
            6'd6: data = 32'h0062a423;
            6'd7: data = 32'h02000313;
            6'd8: data = 32'h0062a623;
            6'd9: data = 32'h0342a303;
            6'd10: data = 32'h0062a823;
            6'd11: data = 32'h00100313;
            6'd12: data = 32'h0062aa23;
            6'd13: data = 32'h0182a303;
            6'd14: data = 32'h00237313;
            6'd15: data = 32'hfe030ce3;
            6'd16: data = 32'h00006337;
            6'd17: data = 32'h00d30313;
            6'd18: data = 32'h0262a023;
            6'd19: data = 32'h00000073;
            default: data = 32'h00000073; // ecall
        endcase
    end
endmodule
`default_nettype wire

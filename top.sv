// Code your design here
// Code your design here

module riscvsingle( input  logic  clk, reset,
                    output logic [31:0] PC,
                    input  logic [31:0] Instr,
                    output logic        MemWrite,
                    output logic [31:0] ALUResult, WriteData,
                    input  logic [31:0] ReadData);

logic ALUSrc, RegWrite, Jump, Zero, PCSrc;
logic [1:0] ResultSrc, ImmSrc;
logic [2:0] ALUControl;

controller c(Instr[6:0], Instr[14:12], Instr[30], Zero,
             ResultSrc, MemWrite, PCSrc,
             ALUSrc, RegWrite, Jump,
             ImmSrc, ALUControl);

datapath dp(clk, reset, ResultSrc, PCSrc,
            ALUSrc, RegWrite,
            ImmSrc, ALUControl,
            Zero, PC, Instr,
            ALUResult, WriteData, ReadData);
endmodule

// Controller module
module controller(input logic [6:0]  op,
                  input logic [2:0]  funct3,
                  input logic        funct7b5,
                  input logic        Zero,
                  output logic [1:0] ResultSrc,
                  output logic       MemWrite,
                  output logic       PCSrc, ALUSrc,
                  output logic       RegWrite, Jump,
                  output logic [1:0] ImmSrc,
                  output logic [2:0] ALUControl);
    logic [1:0] ALUOp;
    logic       Branch;

    maindec md(op, ResultSrc, MemWrite, Branch,
               ALUSrc, RegWrite, Jump, ImmSrc, ALUOp);

    aludec ad(op[5], funct3, funct7b5, ALUOp, ALUControl);

    
    assign PCSrc = Branch & Zero | Jump;
endmodule

module maindec( input  logic [6:0] op,
                output logic [1:0] ResultSrc,
                output logic       MemWrite,
                output logic       Branch, ALUSrc,
                output logic       RegWrite, Jump,
                output logic [1:0] ImmSrc,
                output logic [1:0] ALUOp);

logic [10:0] controls;

assign {RegWrite, ImmSrc, ALUSrc, MemWrite,
        ResultSrc, Branch, ALUOp, Jump} = controls;

always_comb 
    case(op)
        7'b0000011: controls = 11'b1_00_1_0_01_0_00_0; // lw
        7'b0100011: controls = 11'b0_01_1_1_00_0_00_0; // sw
        7'b0110011: controls = 11'b1_xx_0_0_00_0_10_0; // R-type
        7'b1100011: controls = 11'b0_10_0_0_00_1_01_0; // beq
        7'b0010011: controls = 11'b1_00_1_0_00_0_10_0; // I-type ALU
        7'b1101111: controls = 11'b1_11_0_0_10_0_00_1; // jal
        default:    controls = 11'bx_xx_x_x_xx_x_xx_x; // ???
    endcase
endmodule

module aludec(input  logic       opb5,
              input  logic [2:0] funct3,
              input  logic       funct7b5,
              input  logic [1:0] ALUOp,
              output logic [2:0] ALUControl);

logic RtypeSub;

assign RtypeSub = funct7b5 & opb5; 

always_comb
    case(ALUOp)
        2'b00:          ALUControl = 3'b000; // addition
        2'b01:          ALUControl = 3'b001; // subtraction

        default: case(funct3)
                    3'b000: if (RtypeSub)
                                ALUControl = 3'b001; // sub
                            else
                                ALUControl = 3'b000; // add, addi
                    3'b010:     ALUControl = 3'b101; // slt, slti
                    3'b110:     ALUControl = 3'b011; // or, ori
                    3'b111:     ALUControl = 3'b010; // and, andi
                    default:    ALUControl = 3'bxxx; // ???
                  endcase
    endcase
endmodule

// Datapath
module datapath(input  logic        clk, reset,
                input  logic [1:0]  ResultSrc,
                input  logic        PCSrc, ALUSrc,
                input  logic        RegWrite,
                input  logic [1:0]  ImmSrc,
                input  logic [2:0]  ALUControl,
                output logic        Zero,
                output logic [31:0] PC,
                input  logic [31:0] Instr,
                output logic [31:0] ALUResult, WriteData,
                input  logic [31:0] ReadData);

    logic [31:0] PCNext, PCPlus4, PCTarget;
    logic [31:0] ImmExt;
    logic [31:0] SrcA, SrcB;
    logic [31:0] Result;

    // next PC logic
    flopr #(32) pcreg(clk, reset, PCNext, PC);
    adder       pcadd4(PC, 32'd4, PCPlus4);
    adder       pcaddbranch(PC, ImmExt, PCTarget);
    mux2 #(32)  pcmux(PCPlus4, PCTarget, PCSrc, PCNext);

    // register file logic
    regfile     rf(clk, RegWrite, Instr[19:15], Instr[24:20],
                   Instr[11:7], Result, SrcA, WriteData);
    extend      ext(Instr[31:7], ImmSrc, ImmExt);

    // ALU logic
    mux2 #(32)  srcbmux(WriteData, ImmExt, ALUSrc, SrcB);
    alu         alu(SrcA, SrcB, ALUControl, ALUResult, Zero);
    mux3 #(32)  resultmux(ALUResult, ReadData, PCPlus4, ResultSrc, Result);
endmodule

// Adder
module adder(input [31:0]  a,b, 
             output [31:0] y);

    assign y = a + b;
endmodule

// Extend Unit
module extend(
    input  logic [31:7] instr,
    input  logic [1:0]  immsrc,
    output logic [31:0] immext
);

    always_comb
        case (immsrc)

            2'b00: immext = {{20{instr[31]}}, instr[31:20]};

            2'b01: immext = {{20{instr[31]}}, instr[31:25], instr[11:7]};

            2'b10: immext = {{20{instr[31]}}, instr[7], instr[30:25],
                             instr[11:8], 1'b0};

            2'b11: immext = {{12{instr[31]}}, instr[19:12], instr[20],
                             instr[30:21], 1'b0};

            default: immext = 32'bx;   

        endcase
endmodule

module flopr #(parameter WIDTH = 8) (
    input  logic               clk, reset,
    input  logic [WIDTH-1:0]   d,
    output logic [WIDTH-1:0]   q
);

    always_ff @(posedge clk, posedge reset)
        if (reset)
            q <= 0;
        else
            q <= d;
endmodule

module flopenr #(parameter WIDTH = 8) (
    input  logic               clk, reset, en,
    input  logic [WIDTH-1:0]   d,
    output logic [WIDTH-1:0]   q
);

    always_ff @(posedge clk, posedge reset)
        if (reset)
            q <= 0;
        else if (en)
            q <= d;
endmodule

module mux2 #(parameter WIDTH = 8) (
    input  logic [WIDTH-1:0] d0, d1,
    input  logic             s,
    output logic [WIDTH-1:0] y
);

    assign y = s ? d1 : d0;

endmodule

module mux3 #(parameter WIDTH = 8) (
    input  logic [WIDTH-1:0] d0, d1, d2,
    input  logic [1:0]       s,
    output logic [WIDTH-1:0] y
);

    assign y = s[1] ? d2 :
               (s[0] ? d1 : d0);

endmodule
module top(
    input  logic        MAX10_CLK1_50, 

     input  logic [9:0]	SW, 
     input  logic        KEY,  
     output logic [9:0] 	LEDR, 
    output logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,
    output logic        MemWrite
);

    logic clk;
    logic [31:0] PC, Instr, ReadData;
    logic [31:0] LEDR_BASE = 32'hFF200000;
    logic [31:0] HEX3_HEX0_BASE = 32'hFF200020;
    logic [31:0] HEX5_HEX4_BASE = 32'hFF200030;
    logic [31:0] SW_BASE        = 32'hFF200040;  
    logic [31:0] cpu_read_data;
    
    logic [31:0] WriteData, DataAdr; 
    
    logic [31:0] HEX3HEX0; 
    logic [15:0] HEX5HEX4;

    assign clk = MAX10_CLK1_50;

    assign cpu_read_data = (DataAdr == SW_BASE) ? {22'd0, SW} : ReadData;

    function [7:0] seg7_decoder;
        input [3:0] hex;
        begin
            case(hex)
                4'h0: seg7_decoder = 8'b11000000; // 0
                4'h1: seg7_decoder = 8'b11111001; // 1
                4'h2: seg7_decoder = 8'b10100100; // 2
                4'h3: seg7_decoder = 8'b10110000; // 3
                4'h4: seg7_decoder = 8'b10011001; // 4
                4'h5: seg7_decoder = 8'b10010010; // 5
                4'h6: seg7_decoder = 8'b10000010; // 6
                4'h7: seg7_decoder = 8'b11111000; // 7
                4'h8: seg7_decoder = 8'b10000000; // 8
                4'h9: seg7_decoder = 8'b10010000; // 9
                4'hA: seg7_decoder = 8'b10001000; // A
                4'hB: seg7_decoder = 8'b10000011; // b
                4'hC: seg7_decoder = 8'b11000110; // C
                4'hD: seg7_decoder = 8'b10100001; // d
                4'hE: seg7_decoder = 8'b10000110; // E
                4'hF: seg7_decoder = 8'b10001110; // F
                default: seg7_decoder = 8'b11111111; // blank
            endcase
        end
    endfunction
 
    always_ff @(posedge clk) begin
        if (~KEY) begin
            LEDR      <= 10'd0;
            HEX3HEX0  <= 32'd0;
            HEX5HEX4  <= 16'd0;
        end else if (MemWrite) begin
            if (DataAdr == LEDR_BASE) begin
                LEDR <= WriteData[9:0];
            end else if (DataAdr == HEX3_HEX0_BASE) begin
              HEX3HEX0 <= WriteData;
            end else if (DataAdr == HEX5_HEX4_BASE) begin
              HEX5HEX4 <= WriteData[15:0];
            end
        end
    end

    assign HEX0 = seg7_decoder(HEX3HEX0[3:0]);
    assign HEX1 = seg7_decoder(HEX3HEX0[7:4]);
    assign HEX2 = seg7_decoder(HEX3HEX0[11:8]);
    assign HEX3 = seg7_decoder(HEX3HEX0[15:12]);
    assign HEX4 = seg7_decoder(HEX5HEX4[3:0]);
    assign HEX5 = seg7_decoder(HEX5HEX4[7:4]);

    riscvsingle rvsingle(
        clk, ~KEY, 
        PC, Instr, MemWrite,
        DataAdr, WriteData, cpu_read_data
    );

    imem imem(PC, Instr);
    dmem dmem(clk, MemWrite, DataAdr, WriteData, ReadData);

endmodule
module imem(
    input  logic [31:0] a,
    output logic [31:0] rd
);

    logic [31:0] RAM[63:0];

    initial
      $readmemh("imem.txt", RAM);

    assign rd = RAM[a[31:2]];   

endmodule

module dmem(
    input  logic        clk, we,
    input  logic [31:0] a, wd,
    output logic [31:0] rd
);

    logic [31:0] RAM[63:0];
	initial
      $readmemh("dmem.txt", RAM);
  
    assign rd = RAM[a[31:2]];   // word aligned

  	
    always_ff @(posedge clk)
        if (we)
            RAM[a[31:2]] <= wd;

endmodule

module regfile(
    input  logic        clk,
    input  logic        we3,            // write enable
    input  logic [4:0]  a1, a2, a3,     // read addr1, read addr2, write addr
    input  logic [31:0] wd3,            // write data
    output logic [31:0] rd1, rd2);      // read data

    logic [31:0] rf[31:0];

  	always_ff @(posedge clk)
        if(we3 && (a3 != 5'd0))
            rf[a3] <= wd3;

    assign rd1 = (a1 != 5'd0) ? rf[a1] : 32'd0;
    assign rd2 = (a2 != 5'd0) ? rf[a2] : 32'd0;
endmodule

module alu(input  logic [31:0] a, b,
           input  logic [2:0]  alucontrol,
           output logic [31:0] result,
           output logic        zero);

  logic [31:0] condinvb, sum;
  logic        v;              // overflow
  logic        isAddSub;       // true when is add or subtract operation

  assign condinvb = alucontrol[0] ? ~b : b;
  assign sum = a + condinvb + alucontrol[0];
  assign isAddSub = ~alucontrol[2] & ~alucontrol[1] |
                    ~alucontrol[1] & alucontrol[0];

  always_comb
    case (alucontrol)
      3'b000:  result = sum;         // add
      3'b001:  result = sum;         // subtract
      3'b010:  result = a & b;       // and
      3'b011:  result = a | b;       // or
      3'b100:  result = a ^ b;       // xor
      3'b101:  result = sum[31] ^ v; // slt
      3'b110:  result = a << b[4:0]; // sll
      3'b111:  result = a >> b[4:0]; // srl
      default: result = 32'bx;
    endcase

  assign zero = (result == 32'b0);
  assign v = ~(alucontrol[0] ^ a[31] ^ b[31]) & (a[31] ^ sum[31]) & isAddSub;
  
endmodule




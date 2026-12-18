// ============================================================
// ex_stage.sv — ALU, forwarding muxes, branch resolution,
// and misprediction recovery.
// ============================================================
module ex_stage import rv32i_pkg::*; (
    input  ctrl_t       ctrl,
    input  logic [31:0] pc,
    input  logic [31:0] rs1_data,
    input  logic [31:0] rs2_data,
    input  logic [31:0] imm,
    input  logic        pred_taken,
    input  logic [31:0] pred_target,
    input  logic [1:0]  fwd_a_sel,
    input  logic [1:0]  fwd_b_sel,
    input  logic [31:0] fwd_exmem_data,
    input  logic [31:0] fwd_memwb_data,
    output logic [31:0] alu_result,
    output logic [31:0] store_data,
    output logic [31:0] jump_target,
    output logic        jump_taken,
    output logic        branch_resolved,
    output logic        branch_taken_out,
    output logic [31:0] branch_target_out,
    output logic        branch_mispred
);

  logic [31:0] rs1_fwd, rs2_fwd;
  logic [31:0] op_a, op_b;

  always_comb begin
    unique case (fwd_a_sel)
      2'b01:   rs1_fwd = fwd_exmem_data;
      2'b10:   rs1_fwd = fwd_memwb_data;
      default: rs1_fwd = rs1_data;
    endcase
    unique case (fwd_b_sel)
      2'b01:   rs2_fwd = fwd_exmem_data;
      2'b10:   rs2_fwd = fwd_memwb_data;
      default: rs2_fwd = rs2_data;
    endcase
  end

  assign store_data = rs2_fwd;

  always_comb begin
    op_a = (ctrl.opa_sel == OP_A_PC)  ? pc  : rs1_fwd;
    op_b = (ctrl.opb_sel == OP_B_IMM) ? imm : rs2_fwd;
  end

  alu alu_inst (
      .op    (ctrl.alu_op),
      .a     (op_a),
      .b     (op_b),
      .result(alu_result)
  );

  logic        branch_cond;
  logic        branch_taken;
  logic [31:0] branch_target;
  logic [31:0] fallthrough_pc;
  logic        mispredict;

  always_comb begin
    unique case (ctrl.branch_funct3)
      3'b000:  branch_cond = (rs1_fwd == rs2_fwd);                   // BEQ
      3'b001:  branch_cond = (rs1_fwd != rs2_fwd);                   // BNE
      3'b100:  branch_cond = ($signed(rs1_fwd) <  $signed(rs2_fwd)); // BLT
      3'b101:  branch_cond = ($signed(rs1_fwd) >= $signed(rs2_fwd)); // BGE
      3'b110:  branch_cond = (rs1_fwd <  rs2_fwd);                   // BLTU
      3'b111:  branch_cond = (rs1_fwd >= rs2_fwd);                   // BGEU
      default: branch_cond = 1'b0;
    endcase
  end

  assign branch_taken   = ctrl.is_branch && branch_cond;
  assign branch_target  = pc + imm;
  assign fallthrough_pc = pc + 32'd4;

  always_comb begin
    if (ctrl.is_branch) begin
      if (branch_taken)
        mispredict = (!pred_taken) || (pred_target != branch_target);
      else
        mispredict = pred_taken;
    end else begin
      mispredict = 1'b0;
    end
  end

  assign branch_resolved   = ctrl.is_branch;
  assign branch_taken_out  = branch_taken;
  assign branch_target_out = branch_target;
  assign branch_mispred    = mispredict;

  // Redirect PC and flush wrong-path stages on JAL/JALR or branch misprediction
  always_comb begin
    jump_taken = ctrl.is_jump || mispredict;
    if (ctrl.is_jump && (ctrl.opa_sel == OP_A_RS1))
      jump_target = (rs1_fwd + imm) & ~32'd1;
    else if (ctrl.is_jump)
      jump_target = pc + imm;
    else if (branch_taken)
      jump_target = branch_target;
    else
      jump_target = fallthrough_pc;
  end

endmodule : ex_stage

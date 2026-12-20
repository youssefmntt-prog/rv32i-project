// ============================================================
// core_top.sv — 5-stage in-order RV32I pipeline top level.
//
// Retirement is observed by tb/tb_core.sv via hierarchical
// references into the MEM/WB registers (memwb_*_q). Do not
// rename those signals without updating tb/tb_core.sv.
// ============================================================
module core_top import rv32i_pkg::*; (
    input logic clk,
    input logic rst_n,
    input logic static_mode,
    input logic mem_ideal      // 1 = ideal 1-cycle memory (CPI baseline), 0 = TLB + cache
);

  // ================= IF =================
  logic [31:0] if_pc, if_instr;
  logic        stall_if, stall_id, bubble_ex;
  logic        hz_stall_if, hz_stall_id;   // load-use stall from hazard_unit
  logic        mem_stall;                  // MEM stage busy (cache/TLB miss)
  logic        jump_taken_ex;
  assign stall_if = hz_stall_if || mem_stall;
  assign stall_id = hz_stall_id || mem_stall;
  logic [31:0] jump_target_ex;

  // Exceptions / redirect (Phase 2 Part B)
  logic        exc_valid;
  logic        redirect_taken;
  logic        redirect_go;
  logic [31:0] redirect_target;

  logic        if_pred_taken;
  logic [31:0] if_pred_target;
  logic        ex_branch_resolved;
  logic        ex_branch_taken;
  logic [31:0] ex_branch_target;
  logic        ex_branch_mispred;
  logic        idex_valid_q;
  logic [31:0] idex_pc_q;

  branch_predictor #(.ENTRIES(64)) branch_predictor_inst (
      .clk          (clk),
      .rst_n        (rst_n),
      .static_mode  (static_mode),
      .fetch_pc     (if_pc),
      .pred_taken   (if_pred_taken),
      .pred_target  (if_pred_target),
      .update_en    (idex_valid_q && ex_branch_resolved && !exc_valid && !mem_stall),
      .update_pc    (idex_pc_q),
      .update_taken (ex_branch_taken),
      .update_target(ex_branch_target)
  );

  if_stage if_stage_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .stall         (stall_if),
      .pc_sel_jump   (redirect_go),
      .pc_jump_target(redirect_target),
      .pred_taken    (if_pred_taken),
      .pred_target   (if_pred_target),
      .pc_out        (if_pc),
      .instr_out     (if_instr)
  );

  // ============== IF/ID register ==============
  logic        ifid_valid_q;
  logic [31:0] ifid_pc_q, ifid_instr_q;
  logic        ifid_pred_taken_q;
  logic [31:0] ifid_pred_target_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ifid_valid_q       <= 1'b0;
      ifid_pc_q          <= 32'd0;
      ifid_instr_q       <= 32'h0000_0013; // NOP
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (redirect_go) begin
      ifid_valid_q       <= 1'b0;
      ifid_pc_q          <= 32'd0;
      ifid_instr_q       <= 32'h0000_0013;
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (!stall_id) begin
      ifid_valid_q       <= 1'b1;
      ifid_pc_q          <= if_pc;
      ifid_instr_q       <= if_instr;
      ifid_pred_taken_q  <= if_pred_taken;
      ifid_pred_target_q <= if_pred_target;
    end
  end

  // ================= ID =================
  logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
  logic [31:0] id_rs1_data, id_rs2_data, id_imm;
  ctrl_t       id_ctrl;

  logic [4:0]  wb_rd_addr;
  logic [31:0] wb_rd_data;
  logic        wb_rd_we;

  id_stage id_stage_inst (
      .clk       (clk),
      .instr     (ifid_instr_q),
      .wb_rd_addr(wb_rd_addr),
      .wb_rd_data(wb_rd_data),
      .wb_rd_we  (wb_rd_we),
      .rs1_addr  (id_rs1_addr),
      .rs2_addr  (id_rs2_addr),
      .rd_addr   (id_rd_addr),
      .rs1_data  (id_rs1_data),
      .rs2_data  (id_rs2_data),
      .imm       (id_imm),
      .ctrl      (id_ctrl)
  );

  // ============== ID/EX register ==============
  logic [31:0] idex_rs1_q, idex_rs2_q, idex_imm_q;
  logic [4:0]  idex_rs1_addr_q, idex_rs2_addr_q, idex_rd_addr_q;
  ctrl_t       idex_ctrl_q;
  logic        idex_pred_taken_q;
  logic [31:0] idex_pred_target_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      idex_valid_q       <= 1'b0;
      idex_ctrl_q        <= '0;
      idex_pc_q          <= 32'd0;
      idex_rs1_q         <= 32'd0;
      idex_rs2_q         <= 32'd0;
      idex_imm_q         <= 32'd0;
      idex_rs1_addr_q    <= 5'd0;
      idex_rs2_addr_q    <= 5'd0;
      idex_rd_addr_q     <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else if (mem_stall) begin
      // MEM stage busy: keep the instruction in EX where it is
    end else if (redirect_go || bubble_ex) begin
      idex_valid_q       <= 1'b0;
      idex_ctrl_q        <= '0;
      idex_pc_q          <= 32'd0;
      idex_rs1_q         <= 32'd0;
      idex_rs2_q         <= 32'd0;
      idex_imm_q         <= 32'd0;
      idex_rs1_addr_q    <= 5'd0;
      idex_rs2_addr_q    <= 5'd0;
      idex_rd_addr_q     <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else begin
      idex_valid_q       <= ifid_valid_q;
      idex_ctrl_q        <= ifid_valid_q ? id_ctrl : '0;
      idex_pc_q          <= ifid_pc_q;
      idex_rs1_q         <= id_rs1_data;
      idex_rs2_q         <= id_rs2_data;
      idex_imm_q         <= id_imm;
      idex_rs1_addr_q    <= id_rs1_addr;
      idex_rs2_addr_q    <= id_rs2_addr;
      idex_rd_addr_q     <= id_rd_addr;
      idex_pred_taken_q  <= ifid_valid_q ? ifid_pred_taken_q : 1'b0;
      idex_pred_target_q <= ifid_pred_target_q;
    end
  end

  // ================= EX =================
  logic [31:0] ex_alu_result, ex_store_data;
  logic [1:0]  fwd_a_sel, fwd_b_sel;
  logic [31:0] exmem_alu_result_q, exmem_pc4_q, exmem_fwd_data, memwb_wb_data_q;
  ctrl_t       exmem_ctrl_q;

  // Forward PC+4 for JAL/JALR, otherwise ALU result
  assign exmem_fwd_data = (exmem_ctrl_q.wb_sel == WB_PC4) ? exmem_pc4_q : exmem_alu_result_q;

  ex_stage ex_stage_inst (
      .ctrl             (idex_ctrl_q),
      .pc               (idex_pc_q),
      .rs1_data         (idex_rs1_q),
      .rs2_data         (idex_rs2_q),
      .imm              (idex_imm_q),
      .pred_taken       (idex_pred_taken_q),
      .pred_target      (idex_pred_target_q),
      .fwd_a_sel        (fwd_a_sel),
      .fwd_b_sel        (fwd_b_sel),
      .fwd_exmem_data   (exmem_fwd_data),
      .fwd_memwb_data   (memwb_wb_data_q),
      .alu_result       (ex_alu_result),
      .store_data       (ex_store_data),
      .jump_target      (jump_target_ex),
      .jump_taken       (jump_taken_ex),
      .branch_resolved  (ex_branch_resolved),
      .branch_taken_out (ex_branch_taken),
      .branch_target_out(ex_branch_target),
      .branch_mispred   (ex_branch_mispred)
  );

  // ============== EX/MEM register ==============
  logic        exmem_valid_q;
  logic [31:0] exmem_store_data_q;
  logic [4:0]  exmem_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      exmem_valid_q      <= 1'b0;
      exmem_ctrl_q       <= '0;
      exmem_alu_result_q <= 32'd0;
      exmem_store_data_q <= 32'd0;
      exmem_pc4_q        <= 32'd0;
      exmem_rd_addr_q    <= 5'd0;
    end else if (exc_valid) begin
      // Faulting instr is in MEM: squash the younger instr in EX
      exmem_valid_q      <= 1'b0;
      exmem_ctrl_q       <= '0;
      exmem_alu_result_q <= 32'd0;
      exmem_store_data_q <= 32'd0;
      exmem_pc4_q        <= 32'd0;
      exmem_rd_addr_q    <= 5'd0;
    end else if (!mem_stall) begin
      exmem_valid_q      <= idex_valid_q;
      exmem_ctrl_q       <= idex_ctrl_q;
      exmem_alu_result_q <= ex_alu_result;
      exmem_store_data_q <= ex_store_data;
      exmem_pc4_q        <= idex_pc_q + 32'd4;
      exmem_rd_addr_q    <= idex_rd_addr_q;
    end
  end

  // ================= Exceptions (Phase 2 Part B) =================
  // Taken when the faulting instruction is in MEM: older instrs in WB
  // retire normally, younger ones in IF/ID/EX are squashed.
  localparam logic [31:0] TRAP_VECTOR = 32'h0000_0004;

  logic        mem_misalign;
  logic [3:0]  exc_cause;
  logic [31:0] mepc_q;
  logic [3:0]  mcause_q;

  always_comb begin
    mem_misalign = 1'b0;
    if (exmem_ctrl_q.mem_read || exmem_ctrl_q.mem_write) begin
      case (exmem_ctrl_q.mem_size)
        2'b10:   mem_misalign = (exmem_alu_result_q[1:0] != 2'b00);
        2'b01:   mem_misalign = exmem_alu_result_q[0];
        default: mem_misalign = 1'b0;
      endcase
    end
  end

  always_comb begin
    exc_valid = 1'b0;
    exc_cause = 4'd0;
    if (exmem_valid_q) begin
      if (exmem_ctrl_q.illegal) begin
        exc_valid = 1'b1;
        exc_cause = 4'd2;   // illegal instruction
      end else if (exmem_ctrl_q.is_ecall) begin
        exc_valid = 1'b1;
        exc_cause = 4'd11;  // ECALL
      end else if (mem_misalign) begin
        exc_valid = 1'b1;
        exc_cause = exmem_ctrl_q.mem_write ? 4'd6 : 4'd4;  // store / load misaligned
      end
    end
  end

  assign redirect_taken  = exc_valid || jump_taken_ex;
  assign redirect_target = exc_valid ? TRAP_VECTOR : jump_target_ex;
  // An exception always redirects; a branch only when EX is allowed to advance.
  assign redirect_go     = exc_valid || (jump_taken_ex && !mem_stall);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mepc_q   <= 32'd0;
      mcause_q <= 4'd0;
    end else if (exc_valid) begin
      mepc_q   <= exmem_pc4_q - 32'd4;
      mcause_q <= exc_cause;
    end
  end

  // ================= MEM =================
  logic [31:0] mem_rdata;

  mem_stage mem_stage_inst (
      .clk       (clk),
      .rst_n     (rst_n),
      .mem_ideal (mem_ideal),
      .valid     (exmem_valid_q && !exc_valid),
      .ctrl      (exmem_ctrl_q),
      .alu_result(exmem_alu_result_q),
      .store_data(exmem_store_data_q),
      .mem_rdata (mem_rdata),
      .mem_stall (mem_stall)
  );

  // ============== MEM/WB register ==============
  logic        memwb_valid_q;
  logic        memwb_stale_q;   // MEM/WB is held during a stall: already retired, still forwardable
  ctrl_t       memwb_ctrl_q;
  logic [31:0] memwb_alu_result_q, memwb_mem_rdata_q, memwb_pc4_q;
  logic [31:0] memwb_store_addr_q, memwb_store_data_q;
  logic [4:0]  memwb_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      memwb_valid_q       <= 1'b0;
      memwb_ctrl_q        <= '0;
      memwb_alu_result_q  <= 32'd0;
      memwb_mem_rdata_q   <= 32'd0;
      memwb_pc4_q         <= 32'd0;
      memwb_rd_addr_q     <= 5'd0;
      memwb_store_addr_q  <= 32'd0;
      memwb_store_data_q  <= 32'd0;
      memwb_stale_q       <= 1'b0;
    end else if (mem_stall) begin
      // Freeze MEM/WB. Its instruction was written back this cycle,
      // so mark it stale so it is not retired/written a second time,
      // but keep its data so it can still be forwarded to EX.
      memwb_stale_q       <= 1'b1;
    end else begin
      memwb_stale_q       <= 1'b0;
      memwb_valid_q       <= exmem_valid_q && !exc_valid;
      memwb_ctrl_q        <= exmem_ctrl_q;
      memwb_alu_result_q  <= exmem_alu_result_q;
      memwb_mem_rdata_q   <= mem_rdata;
      memwb_pc4_q         <= exmem_pc4_q;
      memwb_rd_addr_q     <= exmem_rd_addr_q;
      memwb_store_addr_q  <= exmem_alu_result_q;
      memwb_store_data_q  <= exmem_store_data_q;
    end
  end

  // ================= WB =================
  wb_stage wb_stage_inst (
      .ctrl      (memwb_ctrl_q),
      .alu_result(memwb_alu_result_q),
      .mem_rdata (memwb_mem_rdata_q),
      .pc_plus4  (memwb_pc4_q),
      .wb_data   (memwb_wb_data_q)
  );

  assign wb_rd_addr = memwb_rd_addr_q;
  assign wb_rd_data = memwb_wb_data_q;
  assign wb_rd_we   = memwb_valid_q && !memwb_stale_q && memwb_ctrl_q.reg_write;

  // ================= Hazard Unit =================
  hazard_unit hazard_unit_inst (
      .id_rs1_addr    (id_rs1_addr),
      .id_rs2_addr    (id_rs2_addr),
      .idex_rs1_addr  (idex_rs1_addr_q),
      .idex_rs2_addr  (idex_rs2_addr_q),
      .idex_rd_addr   (idex_rd_addr_q),
      .idex_mem_read  (idex_valid_q && idex_ctrl_q.mem_read),
      .exmem_rd_addr  (exmem_rd_addr_q),
      .exmem_reg_write(exmem_valid_q && exmem_ctrl_q.reg_write),
      .memwb_rd_addr  (memwb_rd_addr_q),
      .memwb_reg_write(memwb_valid_q && memwb_ctrl_q.reg_write),
      .fwd_a_sel      (fwd_a_sel),
      .fwd_b_sel      (fwd_b_sel),
      .stall_if       (hz_stall_if),
      .stall_id       (hz_stall_id),
      .bubble_ex      (bubble_ex)
  );

endmodule : core_top

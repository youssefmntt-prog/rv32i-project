// ============================================================
// pipeline_checker.sv — Bonus: assertions + functional coverage.
//
// Attached to core_top with `bind` (bottom of this file), so no
// RTL file is modified. It only observes signals.
//   make test      -> assertions are active (--assert)
//   make coverage  -> assertions + coverage over all programs
// ============================================================
`define CHECK(name, prop) \
  name: assert property (@(posedge clk) disable iff (!rst_n) prop) \
    else $error(`"ASSERTION FAILED: name`");

`define COVER(name, expr) \
  name: cover property (@(posedge clk) disable iff (!rst_n) (expr));

module pipeline_checker import rv32i_pkg::*; (
    input logic        clk,
    input logic        rst_n,
    // IF / ID
    input logic [31:0] if_pc,
    input logic        ifid_valid,
    input logic [31:0] ifid_pc,
    input logic [31:0] ifid_instr,
    input logic [4:0]  id_rs1,
    input logic [4:0]  id_rs2,
    input logic [31:0] id_rs1_data,
    input logic [31:0] id_rs2_data,
    // EX
    input logic        idex_valid,
    input ctrl_t       idex_ctrl,
    input logic [31:0] idex_pc,
    input logic [4:0]  idex_rs1,
    input logic [4:0]  idex_rs2,
    input logic [4:0]  idex_rd,
    input logic        idex_pred_taken,
    input logic        branch_taken,
    input logic [31:0] branch_target,
    input logic [31:0] jump_target,
    input logic [1:0]  fwd_a,
    input logic [1:0]  fwd_b,
    // MEM
    input logic        exmem_valid,
    input ctrl_t       exmem_ctrl,
    input logic [4:0]  exmem_rd,
    input logic [31:0] exmem_addr,
    // WB
    input logic        memwb_valid,
    input logic        memwb_stale,
    input ctrl_t       memwb_ctrl,
    input logic [4:0]  memwb_rd,
    input logic [31:0] memwb_pc4,
    input logic        wb_we,
    // Control
    input logic        hz_stall,
    input logic        stall_id,
    input logic        bubble_ex,
    input logic        mem_stall,
    input logic        redirect_go,
    input logic [31:0] redirect_target,
    input logic        jump_taken,
    input logic        exc_valid,
    input logic [3:0]  exc_cause,
    // Memory hierarchy
    input logic        hier_op,
    input logic        ideal_we,
    input logic        tlb_hit,
    input logic        tlb_refill,
    input logic        tlb_access_done,
    input logic        page_fault,
    input logic        perm_fault,
    input logic        ptw_req,
    input logic        cache_mem_req,
    input logic [1:0]  cache_state,     // 0 IDLE, 1 REFILL, 2 WRITE
    input logic        cache_hit,
    input logic        cache_set_valid,
    input logic        cache_after_refill
);

  localparam logic [31:0] TRAP_PC   = 32'h0000_0004;
  localparam int          MAX_STALL = 32;  // worst legal miss is about 21 cycles
  localparam int          TLB_SIZE  = 4;

  // ================= Shadow pipeline =================
  // Each fetched instruction gets an ID and its correct next PC.
  // They move through the same enables as the real registers.
  int unsigned id_ifid, id_idex, id_exmem, id_memwb, next_id, last_id;
  logic [31:0] npc_exmem, npc_memwb, expected_pc;
  logic        have_expected;
  logic        retire;
  logic [31:0] retire_pc;

  assign retire    = memwb_valid && !memwb_stale;
  assign retire_pc = memwb_pc4 - 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      {id_ifid, id_idex, id_exmem, id_memwb, last_id} <= '0;
      next_id       <= 1;
      npc_exmem     <= '0;
      npc_memwb     <= '0;
      expected_pc   <= '0;
      have_expected <= 1'b0;
    end else begin
      if (redirect_go) id_ifid <= 0;
      else if (!stall_id) begin
        id_ifid <= next_id;
        next_id <= next_id + 1;
      end

      if (!mem_stall) begin
        id_idex   <= (redirect_go || bubble_ex) ? 0 : id_ifid;
        id_memwb  <= exc_valid ? 0 : id_exmem;
        npc_exmem <= idex_ctrl.is_jump ? jump_target :
                     branch_taken      ? branch_target : idex_pc + 32'd4;
        npc_memwb <= npc_exmem;
      end

      if (exc_valid)       id_exmem <= 0;
      else if (!mem_stall) id_exmem <= id_idex;

      if (retire) begin
        last_id       <= id_memwb;
        expected_pc   <= npc_memwb;
        have_expected <= 1'b1;
      end
      if (exc_valid) begin   // wins over retire: handler comes next
        expected_pc   <= TRAP_PC;
        have_expected <= 1'b1;
      end
    end
  end

  int stall_count, refill_count;
  logic walked;   // the current access needed a page table walk

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      stall_count  <= 0;
      refill_count <= 0;
      walked       <= 1'b0;
    end else begin
      stall_count <= mem_stall ? stall_count + 1 : 0;
      if (tlb_refill) refill_count <= refill_count + 1;
      if (tlb_refill)           walked <= 1'b1;
      else if (tlb_access_done) walked <= 1'b0;
    end
  end

  // ================= Assertions =================
  // --- Retirement ---
  // Invariant 1: no instruction retires twice (IDs strictly increase)
  `CHECK(a_no_double_retire, (retire && id_memwb != 0) |-> id_memwb > last_id)
  // ... and a squashed slot (ID 0) never retires
  `CHECK(a_no_squashed_retire, retire |-> id_memwb != 0)
  // Invariant 2: retirement follows program order (no wrong-path retire)
  `CHECK(a_retire_order, (retire && have_expected) |-> retire_pc == expected_pc)
  `CHECK(a_no_write_when_stale, wb_we |-> retire)

  // --- Forwarding ---
  // Invariant 3: never forward from a squashed or non-writing slot
  `CHECK(a_fwd_a_exmem, fwd_a == 2'b01 |->
         exmem_valid && exmem_ctrl.reg_write && exmem_rd != 0 && exmem_rd == idex_rs1)
  `CHECK(a_fwd_b_exmem, fwd_b == 2'b01 |->
         exmem_valid && exmem_ctrl.reg_write && exmem_rd != 0 && exmem_rd == idex_rs2)
  `CHECK(a_fwd_a_memwb, fwd_a == 2'b10 |->
         memwb_valid && memwb_ctrl.reg_write && memwb_rd != 0 && memwb_rd == idex_rs1)
  `CHECK(a_fwd_b_memwb, fwd_b == 2'b10 |->
         memwb_valid && memwb_ctrl.reg_write && memwb_rd != 0 && memwb_rd == idex_rs2)
  // ... and never miss the youngest producer
  `CHECK(a_fwd_a_needed, (exmem_valid && exmem_ctrl.reg_write && exmem_rd != 0 &&
                          exmem_rd == idex_rs1) |-> fwd_a == 2'b01)
  `CHECK(a_fwd_b_needed, (exmem_valid && exmem_ctrl.reg_write && exmem_rd != 0 &&
                          exmem_rd == idex_rs2) |-> fwd_b == 2'b01)
  // Load data does not exist yet in EX/MEM
  `CHECK(a_no_load_fwd_from_exmem,
         (idex_valid && (fwd_a == 2'b01 || fwd_b == 2'b01)) |-> !exmem_ctrl.mem_read)

  // --- Stalls and bubbles ---
  `CHECK(a_loaduse_bubble, (bubble_ex && !mem_stall) |=> !idex_valid)
  `CHECK(a_loaduse_one_cycle, (hz_stall && !mem_stall) |=> !hz_stall)
  `CHECK(a_loaduse_hold, (hz_stall && !mem_stall && !redirect_go) |=>
         $stable(if_pc) && $stable(ifid_pc) && $stable(ifid_instr))
  `CHECK(a_bubble_ex_inert, !idex_valid |->
         !(idex_ctrl.reg_write || idex_ctrl.mem_read || idex_ctrl.mem_write ||
           idex_ctrl.is_jump || idex_ctrl.is_branch))
  `CHECK(a_bubble_mem_inert, !exmem_valid |->
         !(exmem_ctrl.reg_write || exmem_ctrl.mem_read || exmem_ctrl.mem_write))
  `CHECK(a_memstall_freeze, mem_stall |=>
         $stable(if_pc) && $stable(ifid_pc) && $stable(idex_pc) &&
         $stable(exmem_addr) && $stable(exmem_valid) && memwb_stale)
  // Invariant 4: a memory stall always ends
  `CHECK(a_memstall_bounded, stall_count < MAX_STALL)

  // --- Redirects and exceptions ---
  `CHECK(a_redirect_pc, redirect_go |=> if_pc == $past(redirect_target))
  `CHECK(a_redirect_flush, redirect_go |=> !ifid_valid && !idex_valid)
  // Invariant 5: bounded exception redirect (same cycle, PC updated next cycle)
  `CHECK(a_exc_redirect, exc_valid |-> redirect_go && redirect_target == TRAP_PC)
  `CHECK(a_exc_pc, exc_valid |=> if_pc == TRAP_PC)
  `CHECK(a_exc_flush, exc_valid |=>
         !ifid_valid && !idex_valid && !exmem_valid && !memwb_valid)
  `CHECK(a_exc_no_mem_access, exc_valid |-> !ideal_we && !hier_op && !mem_stall)

  // --- Architectural state and memory hierarchy ---
  `CHECK(a_x0_rs1, id_rs1 == 0 |-> id_rs1_data == 0)
  `CHECK(a_x0_rs2, id_rs2 == 0 |-> id_rs2_data == 0)
  `CHECK(a_mem_port_exclusive, !(ptw_req && cache_mem_req))
  // The design has no page-fault trap, so these must never happen
  `CHECK(a_no_page_fault, !page_fault)
  `CHECK(a_no_perm_fault, !perm_fault)

  // ================= Functional coverage =================
  logic ex_go;   // a real instruction leaves EX this cycle
  assign ex_go = idex_valid && !mem_stall && !exc_valid;

  // Hazards
  `COVER(haz_fwd_a_exmem,   ex_go && fwd_a == 2'b01)
  `COVER(haz_fwd_b_exmem,   ex_go && fwd_b == 2'b01)
  `COVER(haz_fwd_a_memwb,   ex_go && fwd_a == 2'b10)
  `COVER(haz_fwd_b_memwb,   ex_go && fwd_b == 2'b10)
  `COVER(haz_fwd_priority,  ex_go && fwd_a == 2'b01 && memwb_valid &&
                            memwb_ctrl.reg_write && memwb_rd == idex_rs1)
  `COVER(haz_fwd_from_held_wb, ex_go && memwb_stale &&
                            (fwd_a == 2'b10 || fwd_b == 2'b10))
  `COVER(haz_x0_no_forward, ex_go && exmem_valid && exmem_ctrl.reg_write &&
                            exmem_rd == 0 && idex_rs1 == 0)
  `COVER(haz_loaduse_rs1,   hz_stall && !mem_stall && ifid_valid && id_rs1 == idex_rd)
  `COVER(haz_loaduse_rs2,   hz_stall && !mem_stall && ifid_valid && id_rs2 == idex_rd)
  `COVER(haz_wb_to_id_bypass, wb_we && memwb_rd != 0 && ifid_valid && !stall_id &&
                            (memwb_rd == id_rs1 || memwb_rd == id_rs2))
  `COVER(haz_loaduse_during_miss, hz_stall && mem_stall)

  // Branches: every condition, taken and not taken
  `COVER(br_beq_taken,   ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b000 &&  branch_taken)
  `COVER(br_beq_ntaken,  ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b000 && !branch_taken)
  `COVER(br_bne_taken,   ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b001 &&  branch_taken)
  `COVER(br_bne_ntaken,  ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b001 && !branch_taken)
  `COVER(br_blt_taken,   ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b100 &&  branch_taken)
  `COVER(br_blt_ntaken,  ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b100 && !branch_taken)
  `COVER(br_bge_taken,   ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b101 &&  branch_taken)
  `COVER(br_bge_ntaken,  ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b101 && !branch_taken)
  `COVER(br_bltu_taken,  ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b110 &&  branch_taken)
  `COVER(br_bltu_ntaken, ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b110 && !branch_taken)
  `COVER(br_bgeu_taken,  ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b111 &&  branch_taken)
  `COVER(br_bgeu_ntaken, ex_go && idex_ctrl.is_branch && idex_ctrl.branch_funct3 == 3'b111 && !branch_taken)
  `COVER(br_jal,         ex_go && idex_ctrl.is_jump && idex_ctrl.opa_sel == OP_A_PC)
  `COVER(br_jalr,        ex_go && idex_ctrl.is_jump && idex_ctrl.opa_sel == OP_A_RS1)

  // Predictor outcomes
  `COVER(bp_correct_taken,  ex_go && idex_ctrl.is_branch &&  idex_pred_taken &&  branch_taken && !jump_taken)
  `COVER(bp_correct_ntaken, ex_go && idex_ctrl.is_branch && !idex_pred_taken && !branch_taken)
  `COVER(bp_miss_was_taken,  ex_go && idex_ctrl.is_branch && !idex_pred_taken &&  branch_taken)
  `COVER(bp_miss_was_ntaken, ex_go && idex_ctrl.is_branch &&  idex_pred_taken && !branch_taken)

  // Exceptions
  `COVER(exc_illegal,          exc_valid && exc_cause == 4'd2)
  `COVER(exc_ecall,            exc_valid && exc_cause == 4'd11)
  `COVER(exc_load_misaligned,  exc_valid && exc_cause == 4'd4)
  `COVER(exc_store_misaligned, exc_valid && exc_cause == 4'd6)
  `COVER(exc_with_older_in_wb, exc_valid && retire)
  `COVER(exc_over_taken_jump,  exc_valid && jump_taken)

  // Access sizes that complete
  `COVER(mem_lb, exmem_valid && !exc_valid && !mem_stall && exmem_ctrl.mem_read  && exmem_ctrl.mem_size == 2'b00)
  `COVER(mem_lh, exmem_valid && !exc_valid && !mem_stall && exmem_ctrl.mem_read  && exmem_ctrl.mem_size == 2'b01)
  `COVER(mem_lw, exmem_valid && !exc_valid && !mem_stall && exmem_ctrl.mem_read  && exmem_ctrl.mem_size == 2'b10)
  `COVER(mem_sb, exmem_valid && !exc_valid && !mem_stall && exmem_ctrl.mem_write && exmem_ctrl.mem_size == 2'b00)
  `COVER(mem_sh, exmem_valid && !exc_valid && !mem_stall && exmem_ctrl.mem_write && exmem_ctrl.mem_size == 2'b01)
  `COVER(mem_sw, exmem_valid && !exc_valid && !mem_stall && exmem_ctrl.mem_write && exmem_ctrl.mem_size == 2'b10)

  // Cache
  logic cache_lookup;
  assign cache_lookup = hier_op && tlb_hit && cache_state == 2'd0;
  `COVER(cache_load_hit,   cache_lookup && !exmem_ctrl.mem_write &&  cache_hit && !cache_after_refill)
  `COVER(cache_load_miss,  cache_lookup && !exmem_ctrl.mem_write && !cache_hit)
  `COVER(cache_evict_line, cache_lookup && !exmem_ctrl.mem_write && !cache_hit && cache_set_valid)
  `COVER(cache_store_hit,  cache_lookup &&  exmem_ctrl.mem_write &&  cache_hit)
  `COVER(cache_store_miss, cache_lookup &&  exmem_ctrl.mem_write && !cache_hit)

  // TLB
  `COVER(tlb_hit_no_walk, tlb_access_done && !walked)
  `COVER(tlb_miss_refill, tlb_refill)
  `COVER(tlb_replacement, tlb_refill && refill_count >= TLB_SIZE)

endmodule : pipeline_checker

bind core_top pipeline_checker checker_inst (
    .clk(clk), .rst_n(rst_n),
    .if_pc(if_pc), .ifid_valid(ifid_valid_q), .ifid_pc(ifid_pc_q), .ifid_instr(ifid_instr_q),
    .id_rs1(id_rs1_addr), .id_rs2(id_rs2_addr),
    .id_rs1_data(id_rs1_data), .id_rs2_data(id_rs2_data),
    .idex_valid(idex_valid_q), .idex_ctrl(idex_ctrl_q), .idex_pc(idex_pc_q),
    .idex_rs1(idex_rs1_addr_q), .idex_rs2(idex_rs2_addr_q), .idex_rd(idex_rd_addr_q),
    .idex_pred_taken(idex_pred_taken_q),
    .branch_taken(ex_branch_taken), .branch_target(ex_branch_target),
    .jump_target(jump_target_ex), .fwd_a(fwd_a_sel), .fwd_b(fwd_b_sel),
    .exmem_valid(exmem_valid_q), .exmem_ctrl(exmem_ctrl_q),
    .exmem_rd(exmem_rd_addr_q), .exmem_addr(exmem_alu_result_q),
    .memwb_valid(memwb_valid_q), .memwb_stale(memwb_stale_q), .memwb_ctrl(memwb_ctrl_q),
    .memwb_rd(memwb_rd_addr_q), .memwb_pc4(memwb_pc4_q), .wb_we(wb_rd_we),
    .hz_stall(hz_stall_id), .stall_id(stall_id), .bubble_ex(bubble_ex),
    .mem_stall(mem_stall), .redirect_go(redirect_go), .redirect_target(redirect_target),
    .jump_taken(jump_taken_ex), .exc_valid(exc_valid), .exc_cause(exc_cause),
    .hier_op(mem_stage_inst.hier_op),
    .ideal_we(mem_stage_inst.ideal_dmem.we),
    .tlb_hit(mem_stage_inst.tlb_hit),
    .tlb_refill(mem_stage_inst.refill_en),
    .tlb_access_done(mem_stage_inst.access_done),
    .page_fault(mem_stage_inst.ptw_page_fault),
    .perm_fault(mem_stage_inst.tlb_perm_fault),
    .ptw_req(mem_stage_inst.ptw_req_valid),
    .cache_mem_req(mem_stage_inst.c_mem_valid),
    .cache_state(mem_stage_inst.cache_inst.state_q),
    .cache_hit(mem_stage_inst.cache_inst.hit),
    .cache_set_valid(mem_stage_inst.cache_inst.valid_q[mem_stage_inst.cache_inst.index]),
    .cache_after_refill(mem_stage_inst.cache_inst.refilled_q)
);

// ============================================================
// tb_core.sv — Verilator 5+ self-checking testbench harness.
//
// Optional plusargs:
//   +STATIC_PRED       Force static always-not-taken prediction
//   +IDEAL_MEM         Bypass TLB + cache (ideal 1-cycle memory baseline)
// ============================================================
`timescale 1ns/1ps

module tb_core;

  logic clk              = 1'b0;
  logic rst_n            = 1'b0;
  logic static_pred_mode = 1'b0;
  logic mem_ideal_mode   = 1'b0;

  core_top dut (
      .clk        (clk),
      .rst_n      (rst_n),
      .static_mode(static_pred_mode),
      .mem_ideal  (mem_ideal_mode)
  );

  always #5 clk <= ~clk;

  integer trace_fd;
  string  program_hex;
  int     max_cycles;
  int     cycle_count   = 0;
  int     retired_count = 0;
  int     branch_count  = 0;
  int     mispred_count = 0;

  initial begin
    if (!$value$plusargs("PROGRAM=%s", program_hex))
      program_hex = "tb/programs/sample_hazards.hex";
    if (!$value$plusargs("MAX_CYCLES=%d", max_cycles))
      max_cycles = 1000;
    static_pred_mode = $test$plusargs("STATIC_PRED");
    mem_ideal_mode   = $test$plusargs("IDEAL_MEM");

    $dumpfile("dump.vcd");
    $dumpvars(0, tb_core);

    $readmemh(program_hex, dut.if_stage_inst.imem_inst.mem);

    trace_fd = $fopen("retire_log.txt", "w");
    if (trace_fd == 0) begin
      $fatal(1, "ERROR: could not open retire_log.txt for writing");
    end

    rst_n = 1'b0;
    repeat (2) @(posedge clk);

    // Identity-map page table (VPN v -> PPN v, valid + writable) at 0x3F00.
    // PTE format: | PPN | ... | bit1 writable | bit0 valid |
    for (int v = 0; v < 64; v++) begin
      for (int b = 0; b < 4; b++) begin
        dut.mem_stage_inst.slow_mem_inst.dmem_inst.mem[14'h3F00 + 14'(v * 4 + b)] =
            8'(((v << 8) | 3) >> (8 * b));
      end
    end

    rst_n = 1'b1;

    while (cycle_count < max_cycles) begin
      @(posedge clk);
      cycle_count++;
    end

    $fclose(trace_fd);
    $display("tb_core: reached MAX_CYCLES (%0d) on %s", max_cycles, program_hex);
    $finish;
  end

  logic [31:0] retire_pc;
  assign retire_pc = dut.memwb_pc4_q - 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      retired_count <= 0;
      branch_count  <= 0;
      mispred_count <= 0;
    end else begin
      if (dut.idex_valid_q && dut.ex_branch_resolved && !dut.mem_stall)
        branch_count <= branch_count + 1;
      if (dut.idex_valid_q && dut.ex_branch_mispred && !dut.mem_stall)
        mispred_count <= mispred_count + 1;

      if (dut.memwb_valid_q && !dut.memwb_stale_q) begin
        retired_count <= retired_count + 1;
        if (dut.memwb_ctrl_q.is_ebreak) begin
          int  total_retired;
          real cpi_val;
          real mispred_pct;
          real chit_pct, thit_pct;
          int  c_acc, t_acc;
          total_retired = retired_count + 1;
          cpi_val       = real'(cycle_count) / real'(total_retired);
          mispred_pct   = (branch_count > 0) ? (100.0 * real'(mispred_count) / real'(branch_count)) : 0.0;
          c_acc = int'(dut.mem_stage_inst.cache_hit_count) + int'(dut.mem_stage_inst.cache_miss_count);
          t_acc = int'(dut.mem_stage_inst.tlb_access_count);
          chit_pct = (c_acc > 0) ? 100.0 * real'(dut.mem_stage_inst.cache_hit_count) / real'(c_acc) : 0.0;
          thit_pct = (t_acc > 0) ? 100.0 * real'(t_acc - int'(dut.mem_stage_inst.tlb_miss_count)) / real'(t_acc) : 0.0;
          $fclose(trace_fd);
          $display("tb_core: EBREAK retired at PC=0x%08h after %0d cycles (%s)",
                   retire_pc, cycle_count, program_hex);
          $display("tb_core: STATS mode=%s cycles=%0d retired=%0d branches=%0d mispreds=%0d CPI=%0.3f mispred_rate=%0.2f%%",
                   static_pred_mode ? "STATIC" : "DYNAMIC",
                   cycle_count, total_retired, branch_count, mispred_count, cpi_val, mispred_pct);
          $display("tb_core: MEMSTATS mem=%s cycles=%0d retired=%0d CPI=%0.3f cache_hits=%0d cache_misses=%0d cache_hit_rate=%0.2f%% tlb_accesses=%0d tlb_misses=%0d tlb_hit_rate=%0.2f%%",
                   mem_ideal_mode ? "IDEAL" : "CACHE+TLB",
                   cycle_count, total_retired, cpi_val,
                   dut.mem_stage_inst.cache_hit_count, dut.mem_stage_inst.cache_miss_count, chit_pct,
                   dut.mem_stage_inst.tlb_access_count, dut.mem_stage_inst.tlb_miss_count, thit_pct);
          $finish;
        end else if (dut.memwb_ctrl_q.reg_write && (dut.memwb_rd_addr_q != 5'd0)) begin
          $fdisplay(trace_fd, "%08h R %0d %08h",
                    retire_pc, dut.memwb_rd_addr_q, dut.memwb_wb_data_q);
        end else if (dut.memwb_ctrl_q.mem_write) begin
          $fdisplay(trace_fd, "%08h M %08h %08h %0d",
                    retire_pc, dut.memwb_store_addr_q, dut.memwb_store_data_q,
                    dut.memwb_ctrl_q.mem_size);
        end
      end
    end
  end

endmodule : tb_core

// ============================================================
// mem_stage.sv — Data memory stage (Phase 3 memory hierarchy).
//
//   EX/MEM  -->  TLB --(paddr)--> cache --> slow_mem (backing store)
//                 |  miss                      ^
//                 +--> page table walker ------+   (shares slow_mem)
//
// * mem_ideal = 1 : bypass everything and use the old ideal 1-cycle
//                   dmem (used as the CPI baseline).
// * mem_ideal = 0 : every load/store is translated by the TLB and
//                   served by the cache. A TLB miss or a cache miss
//                   raises mem_stall, which freezes the pipeline.
// ============================================================
module mem_stage import rv32i_pkg::*; (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        mem_ideal,
    input  logic        valid,
    input  ctrl_t       ctrl,
    input  logic [31:0] alu_result,   // Virtual byte address
    input  logic [31:0] store_data,
    output logic [31:0] mem_rdata,
    output logic        mem_stall     // 1 = MEM stage not finished yet
);

  localparam int PAGE_BITS = 8;
  localparam int VPN_W     = 32 - PAGE_BITS;

  logic op_valid;   // this instruction is a load/store
  logic hier_op;    // ... and goes through the TLB + cache
  assign op_valid = valid && (ctrl.mem_read || ctrl.mem_write);
  assign hier_op  = op_valid && !mem_ideal;

  // ---------------- Ideal memory (baseline) ----------------
  logic [31:0] ideal_rdata;
  dmem #(.BYTES(16384)) ideal_dmem (
      .clk        (clk),
      .addr       (alu_result),
      .wdata      (store_data),
      .we         (valid && ctrl.mem_write && mem_ideal),
      .size       (ctrl.mem_size),
      .is_unsigned(ctrl.mem_unsigned),
      .rdata      (ideal_rdata)
  );

  // ---------------- TLB + page table walker ----------------
  logic            tlb_hit, tlb_perm_fault;
  logic [31:0]     paddr;
  logic            refill_en, refill_writable, ptw_page_fault;
  logic [VPN_W-1:0] refill_vpn, refill_ppn;
  logic [31:0]     tlb_access_count, tlb_miss_count;
  logic            access_done;

  tlb #(.ENTRIES(4), .PAGE_BITS(PAGE_BITS)) tlb_inst (
      .clk            (clk),
      .rst_n          (rst_n),
      .lookup_valid   (hier_op),
      .lookup_we      (ctrl.mem_write),
      .vaddr          (alu_result),
      .tlb_hit        (tlb_hit),
      .perm_fault     (tlb_perm_fault),
      .paddr          (paddr),
      .refill_en      (refill_en),
      .refill_vpn     (refill_vpn),
      .refill_ppn     (refill_ppn),
      .refill_writable(refill_writable),
      .access_done    (access_done),
      .access_count   (tlb_access_count),
      .miss_count     (tlb_miss_count)
  );

  logic        ptw_req_valid;
  logic [31:0] ptw_req_addr;
  logic [31:0] bk_rdata;
  logic        bk_ready;

  ptw #(.PAGE_BITS(PAGE_BITS)) ptw_inst (
      .miss           (hier_op && !tlb_hit),
      .vaddr          (alu_result),
      .mem_req_valid  (ptw_req_valid),
      .mem_req_addr   (ptw_req_addr),
      .mem_resp_rdata (bk_rdata),
      .mem_resp_ready (bk_ready),
      .refill_en      (refill_en),
      .refill_vpn     (refill_vpn),
      .refill_ppn     (refill_ppn),
      .refill_writable(refill_writable),
      .page_fault     (ptw_page_fault)
  );

  // ---------------- Cache ----------------
  logic [31:0] cache_rdata;
  logic        cache_ready;
  logic        c_mem_valid, c_mem_we;
  logic [31:0] c_mem_addr, c_mem_wdata;
  logic [1:0]  c_mem_size;
  logic [31:0] cache_hit_count, cache_miss_count;

  cache #(.NUM_SETS(16), .BLOCK_SIZE(16)) cache_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .req_valid     (hier_op && tlb_hit),   // only after translation
      .req_we        (ctrl.mem_write),
      .req_addr      (paddr),
      .req_wdata     (store_data),
      .req_size      (ctrl.mem_size),
      .req_unsigned  (ctrl.mem_unsigned),
      .resp_rdata    (cache_rdata),
      .resp_ready    (cache_ready),
      .mem_req_valid (c_mem_valid),
      .mem_req_we    (c_mem_we),
      .mem_req_addr  (c_mem_addr),
      .mem_req_wdata (c_mem_wdata),
      .mem_req_size  (c_mem_size),
      .mem_resp_rdata(bk_rdata),
      .mem_resp_ready(bk_ready),
      .hit_count     (cache_hit_count),
      .miss_count    (cache_miss_count)
  );

  // ---------------- Backing memory shared by cache and PTW ----------------
  // The cache only issues requests when the TLB hit, and the PTW only
  // while the TLB misses, so the two never compete for slow_mem.
  slow_mem #(.LATENCY(4)) slow_mem_inst (
      .clk       (clk),
      .rst_n     (rst_n),
      .req_valid (ptw_req_valid | c_mem_valid),
      .req_we    (ptw_req_valid ? 1'b0 : c_mem_we),
      .req_addr  (ptw_req_valid ? ptw_req_addr : c_mem_addr),
      .req_wdata (c_mem_wdata),
      .req_size  (ptw_req_valid ? 2'b10 : c_mem_size),
      .resp_rdata(bk_rdata),
      .resp_ready(bk_ready)
  );

  // ---------------- Outputs ----------------
  assign mem_stall   = hier_op && !(tlb_hit && cache_ready);
  assign access_done = hier_op && !mem_stall;      // once per finished access
  assign mem_rdata   = mem_ideal ? ideal_rdata : cache_rdata;

endmodule : mem_stage

// tlb.sv - Phase 3 TLB: fully associative, FIFO replacement.
module tlb #(
    parameter int ENTRIES   = 4,
    parameter int PAGE_BITS = 8    // 256-byte pages
) (
    input  logic        clk,
    input  logic        rst_n,

    // Lookup (combinational)
    input  logic        lookup_valid,
    input  logic        lookup_we,
    input  logic [31:0] vaddr,
    output logic        tlb_hit,
    output logic        perm_fault,    // store to a read-only page
    output logic [31:0] paddr,

    // Refill from the page table walker
    input  logic        refill_en,
    input  logic [31-PAGE_BITS:0] refill_vpn,
    input  logic [31-PAGE_BITS:0] refill_ppn,
    input  logic        refill_writable,

    // Statistics
    input  logic        access_done,   // pulse once per finished access
    output logic [31:0] access_count,
    output logic [31:0] miss_count
);

  localparam int VPN_W = 32 - PAGE_BITS;
  localparam int PTR_W = $clog2(ENTRIES);

  logic             valid_q    [ENTRIES];
  logic             writable_q [ENTRIES];
  logic [VPN_W-1:0] vpn_q      [ENTRIES];
  logic [VPN_W-1:0] ppn_q      [ENTRIES];
  logic [PTR_W-1:0] fifo_q;

  logic [VPN_W-1:0] vpn;
  assign vpn = vaddr[31:PAGE_BITS];

  // Compare against all entries at once
  logic             match, writable;
  logic [VPN_W-1:0] ppn;
  always_comb begin
    match    = 1'b0;
    writable = 1'b0;
    ppn      = '0;
    for (int i = 0; i < ENTRIES; i++) begin
      if (valid_q[i] && vpn_q[i] == vpn) begin
        match    = 1'b1;
        writable = writable_q[i];
        ppn      = ppn_q[i];
      end
    end
  end

  assign tlb_hit    = lookup_valid && match;
  assign perm_fault = tlb_hit && lookup_we && !writable;
  assign paddr      = {ppn, vaddr[PAGE_BITS-1:0]};

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      fifo_q       <= '0;
      access_count <= 32'd0;
      miss_count   <= 32'd0;
      for (int i = 0; i < ENTRIES; i++) valid_q[i] <= 1'b0;
    end else begin
      if (access_done) access_count <= access_count + 1;
      if (refill_en) begin
        valid_q[fifo_q]    <= 1'b1;
        writable_q[fifo_q] <= refill_writable;
        vpn_q[fifo_q]      <= refill_vpn;
        ppn_q[fifo_q]      <= refill_ppn;
        fifo_q     <= (fifo_q == PTR_W'(ENTRIES - 1)) ? '0 : fifo_q + 1'b1;
        miss_count <= miss_count + 1;
      end
    end
  end

endmodule : tlb

// ptw.sv - Single-level page table walker.
// PTE address = PT_BASE + 4 * VPN
// PTE format  = | PPN (upper bits) | ... | bit1 writable | bit0 valid |
module ptw #(
    parameter int          PAGE_BITS = 8,
    parameter logic [31:0] PT_BASE   = 32'h0000_3F00
) (
    input  logic        miss,          // lookup_valid && !tlb_hit
    input  logic [31:0] vaddr,

    output logic        mem_req_valid,
    output logic [31:0] mem_req_addr,
    input  logic [31:0] mem_resp_rdata,
    input  logic        mem_resp_ready,

    output logic        refill_en,
    output logic [31-PAGE_BITS:0] refill_vpn,
    output logic [31-PAGE_BITS:0] refill_ppn,
    output logic        refill_writable,
    output logic        page_fault
);

  assign mem_req_valid = miss;
  assign mem_req_addr  = PT_BASE + {{(PAGE_BITS-2){1'b0}}, vaddr[31:PAGE_BITS], 2'b00};

  assign refill_en       = miss && mem_resp_ready && mem_resp_rdata[0];
  assign page_fault      = miss && mem_resp_ready && !mem_resp_rdata[0];
  assign refill_vpn      = vaddr[31:PAGE_BITS];
  assign refill_ppn      = mem_resp_rdata[31:PAGE_BITS];
  assign refill_writable = mem_resp_rdata[1];

endmodule : ptw

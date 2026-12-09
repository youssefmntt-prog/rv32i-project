// tb_tlb.sv - Self-checking unit test for the TLB and page table walker.
`timescale 1ns/1ps
module tb_tlb;
  logic clk = 1'b0, rst_n = 1'b0;
  always #5 clk <= ~clk;

  logic        lookup_valid, lookup_we, hit, perm_fault, access_done;
  logic [31:0] vaddr, paddr, accesses, misses;
  logic        mv, mr, refill_en, refill_w, page_fault;
  logic [31:0] ma, mrd;
  logic [23:0] rvpn, rppn;
  int          errors = 0;

  tlb dut (
      .clk, .rst_n, .lookup_valid, .lookup_we, .vaddr, .tlb_hit(hit),
      .perm_fault, .paddr, .refill_en, .refill_vpn(rvpn), .refill_ppn(rppn),
      .refill_writable(refill_w), .access_done,
      .access_count(accesses), .miss_count(misses));

  ptw walker (
      .miss(lookup_valid && !hit), .vaddr,
      .mem_req_valid(mv), .mem_req_addr(ma),
      .mem_resp_rdata(mrd), .mem_resp_ready(mr),
      .refill_en, .refill_vpn(rvpn), .refill_ppn(rppn),
      .refill_writable(refill_w), .page_fault);

  slow_mem mem_inst (
      .clk, .rst_n, .req_valid(mv), .req_we(1'b0), .req_addr(ma),
      .req_wdata(32'd0), .req_size(2'b10), .resp_rdata(mrd), .resp_ready(mr));

  int          stall;
  logic        faulted, denied;
  logic [31:0] pa;

  // Write one page table entry straight into memory
  task automatic set_pte(input int vpn, input int ppn, input logic w,
                         input logic v);
    logic [31:0] pte;
    pte = (ppn << 8) | {30'd0, w, v};
    for (int b = 0; b < 4; b++)
      mem_inst.dmem_inst.mem[14'h3F00 + 14'(vpn * 4 + b)] = pte[8*b +: 8];
  endtask

  task automatic access(input logic [31:0] addr, input logic we);
    @(negedge clk);
    lookup_valid = 1'b1; lookup_we = we; vaddr = addr;
    stall = 0; faulted = 1'b0;
    #1;
    while (!hit && !faulted) begin
      if (page_fault) faulted = 1'b1;
      else begin
        @(negedge clk);
        stall++;
        #1;
      end
    end
    pa = paddr; denied = perm_fault;
    access_done = !faulted;
    @(posedge clk);
    #1 lookup_valid = 1'b0;
    access_done = 1'b0;
  endtask

  task automatic check(input string name, input logic ok);
    if (ok) $display("PASS  %s", name);
    else begin
      $display("FAIL  %s (paddr=%08h stall=%0d)", name, pa, stall);
      errors++;
    end
  endtask

  initial begin
    $dumpfile("tlb.vcd");
    $dumpvars(0, tb_tlb);
    lookup_valid = 0; lookup_we = 0; vaddr = 0; access_done = 0;
    #1;
    for (int i = 0; i < 6; i++) set_pte(i, i + 8, 1'b1, 1'b1); // page i -> i+8
    set_pte(6, 14, 1'b0, 1'b1);   // read-only
    set_pte(7, 0,  1'b0, 1'b0);   // invalid
    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    access(32'h004, 0); check("first access misses and walks", stall > 0 && pa == 32'h804);
    access(32'h0F0, 0); check("same page hits", stall == 0 && pa == 32'h8F0);
    access(32'h100, 0); check("page 1 misses", stall > 0 && pa == 32'h900);
    access(32'h200, 0); check("page 2 misses", stall > 0);
    access(32'h300, 0); check("page 3 misses", stall > 0);
    access(32'h000, 0); check("all 4 entries still hit", stall == 0);
    access(32'h400, 0); check("page 4 misses and evicts", stall > 0);
    access(32'h000, 0); check("FIFO removed the oldest (page 0)", stall > 0);
    access(32'h600, 0); check("read-only page can be read", !denied && pa == 32'hE00);
    access(32'h600, 1); check("store to read-only page is denied", denied);
    access(32'h700, 0); check("invalid PTE gives page fault", faulted);

    $display("tlb accesses=%0d misses=%0d", accesses, misses);
    if (errors == 0) $display("ALL TLB TESTS PASSED!");
    else             $display("%0d TLB TEST(S) FAILED", errors);
    $finish;
  end
endmodule : tb_tlb

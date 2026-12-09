// tb_cache.sv - Self-checking unit test for the cache.
`timescale 1ns/1ps
module tb_cache;
  logic clk = 1'b0, rst_n = 1'b0;
  always #5 clk <= ~clk;

  logic        req_valid, req_we, req_unsigned, resp_ready;
  logic [31:0] req_addr, req_wdata, resp_rdata;
  logic [1:0]  req_size;
  logic        mv, mwe, mr;
  logic [31:0] ma, mwd, mrd, hits, misses;
  logic [1:0]  msz;
  int          errors = 0;

  cache dut (
      .clk, .rst_n, .req_valid, .req_we, .req_addr, .req_wdata, .req_size,
      .req_unsigned, .resp_rdata, .resp_ready,
      .mem_req_valid(mv), .mem_req_we(mwe), .mem_req_addr(ma),
      .mem_req_wdata(mwd), .mem_req_size(msz),
      .mem_resp_rdata(mrd), .mem_resp_ready(mr),
      .hit_count(hits), .miss_count(misses));

  slow_mem mem_inst (
      .clk, .rst_n, .req_valid(mv), .req_we(mwe), .req_addr(ma),
      .req_wdata(mwd), .req_size(msz), .resp_rdata(mrd), .resp_ready(mr));

  logic [31:0] rd;
  int          stall;

  task automatic access(input logic we, input logic [31:0] addr,
                        input logic [31:0] wdata, input logic [1:0] size,
                        input logic uns);
    @(negedge clk);
    req_valid = 1'b1; req_we = we; req_addr = addr;
    req_wdata = wdata; req_size = size; req_unsigned = uns;
    stall = 0;
    #1;
    while (!resp_ready) begin
      @(negedge clk);
      stall++;
      #1;
    end
    rd = resp_rdata;
    @(posedge clk);
    #1 req_valid = 1'b0;
  endtask

  task automatic check(input string name, input logic ok);
    if (ok) $display("PASS  %s", name);
    else begin
      $display("FAIL  %s (rdata=%08h stall=%0d)", name, rd, stall);
      errors++;
    end
  endtask

  logic [31:0] ref_mem [256];
  int          idx, bad;
  logic [31:0] val;

  initial begin
    $dumpfile("cache.vcd");
    $dumpvars(0, tb_cache);
    req_valid = 0; req_we = 0; req_addr = 0; req_wdata = 0;
    req_size = 2'b10; req_unsigned = 0;
    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    access(0, 32'h000, 0, 2'b10, 0); check("cold miss stalls",          stall > 0);
    access(0, 32'h000, 0, 2'b10, 0); check("same address hits",         stall == 0);
    access(0, 32'h00C, 0, 2'b10, 0); check("same line hits (spatial)",  stall == 0);
    access(0, 32'h100, 0, 2'b10, 0); check("same index other tag misses", stall > 0);
    access(0, 32'h000, 0, 2'b10, 0); check("evicted line misses again", stall > 0);

    access(1, 32'h004, 32'h8765_43F1, 2'b10, 0);
    access(0, 32'h004, 0, 2'b10, 0);
    check("write hit updates cache", rd == 32'h8765_43F1 && stall == 0);
    access(0, 32'h004, 0, 2'b00, 0); check("signed byte",   rd == 32'hFFFF_FFF1);
    access(0, 32'h004, 0, 2'b00, 1); check("unsigned byte", rd == 32'h0000_00F1);
    access(0, 32'h006, 0, 2'b01, 0); check("signed half",   rd == 32'hFFFF_8765);
    access(1, 32'h005, 32'h0000_00AA, 2'b00, 0);
    access(0, 32'h004, 0, 2'b10, 0); check("byte store merges", rd == 32'h8765_AAF1);

    access(1, 32'h200, 32'h1234_5678, 2'b10, 0);
    access(0, 32'h200, 0, 2'b10, 0);
    check("write miss does not allocate", rd == 32'h1234_5678 && stall > 0);

    // Random reads and writes over 1 KB, compared with a reference array
    for (int i = 0; i < 256; i++) begin
      access(1, 32'h400 + i * 4, i, 2'b10, 0);
      ref_mem[i] = i;
    end
    bad = 0;
    for (int i = 0; i < 2000; i++) begin
      idx = $urandom_range(0, 255);
      if ($urandom_range(0, 1) == 1) begin
        val = $urandom();
        access(1, 32'h400 + idx * 4, val, 2'b10, 0);
        ref_mem[idx] = val;
      end else begin
        access(0, 32'h400 + idx * 4, 0, 2'b10, 0);
        if (rd !== ref_mem[idx]) bad++;
      end
    end
    check("2000 random accesses match", bad == 0);

    $display("cache hits=%0d misses=%0d", hits, misses);
    if (errors == 0) $display("ALL CACHE TESTS PASSED!");
    else             $display("%0d CACHE TEST(S) FAILED", errors);
    $finish;
  end
endmodule : tb_cache

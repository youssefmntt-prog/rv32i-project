// slow_mem.sv - Backing memory: dmem that answers after LATENCY cycles.
module slow_mem #(
    parameter int LATENCY = 4
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        req_valid,
    input  logic        req_we,
    input  logic [31:0] req_addr,
    input  logic [31:0] req_wdata,
    input  logic [1:0]  req_size,
    output logic [31:0] resp_rdata,
    output logic        resp_ready
);

  int count_q;

  assign resp_ready = req_valid && (count_q == LATENCY - 1);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)                        count_q <= 0;
    else if (!req_valid || resp_ready) count_q <= 0;
    else                               count_q <= count_q + 1;
  end

  dmem #(.BYTES(16384)) dmem_inst (
      .clk        (clk),
      .addr       (req_addr),
      .wdata      (req_wdata),
      .we         (resp_ready && req_we),
      .size       (req_size),
      .is_unsigned(1'b1),
      .rdata      (resp_rdata)
  );

endmodule : slow_mem

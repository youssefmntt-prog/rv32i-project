// ============================================================
// branch_predictor.sv — 64-entry 2-bit saturating BHT + BTB
// (with optional static_mode=1 override for baseline CPI runs)
// ============================================================
module branch_predictor #(
    parameter int ENTRIES = 64
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        static_mode,   // 1 = force static always-not-taken

    // Fetch-stage prediction query
    input  logic [31:0] fetch_pc,
    output logic        pred_taken,
    output logic [31:0] pred_target,

    // Execute-stage resolution update
    input  logic        update_en,
    input  logic [31:0] update_pc,
    input  logic        update_taken,
    input  logic [31:0] update_target
);

  localparam int IDX_BITS = $clog2(ENTRIES);
  localparam int TAG_BITS = 32 - IDX_BITS - 2;

  logic [1:0]          bht        [0:ENTRIES-1];
  logic                btb_valid  [0:ENTRIES-1];
  logic [TAG_BITS-1:0] btb_tag    [0:ENTRIES-1];
  logic [31:0]         btb_target [0:ENTRIES-1];

  logic [IDX_BITS-1:0] fetch_idx, update_idx;
  logic [TAG_BITS-1:0] fetch_tag, update_tag;
  logic                btb_hit;

  assign fetch_idx  = fetch_pc[IDX_BITS+1:2];
  assign fetch_tag  = fetch_pc[31:IDX_BITS+2];
  assign update_idx = update_pc[IDX_BITS+1:2];
  assign update_tag = update_pc[31:IDX_BITS+2];

  // Combinational lookup in IF stage
  assign btb_hit     = btb_valid[fetch_idx] && (btb_tag[fetch_idx] == fetch_tag);
  assign pred_taken  = static_mode ? 1'b0 : (btb_hit && bht[fetch_idx][1]);
  assign pred_target = pred_taken ? btb_target[fetch_idx] : (fetch_pc + 32'd4);

  // Synchronous update when a conditional branch resolves in EX
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < ENTRIES; i++) begin
        bht[i]        <= 2'b01;
        btb_valid[i]  <= 1'b0;
        btb_tag[i]    <= '0;
        btb_target[i] <= 32'd0;
      end
    end else if (update_en) begin
      if (update_taken) begin
        if (bht[update_idx] != 2'b11)
          bht[update_idx] <= bht[update_idx] + 2'd1;
        btb_valid[update_idx]  <= 1'b1;
        btb_tag[update_idx]    <= update_tag;
        btb_target[update_idx] <= update_target;
      end else begin
        if (bht[update_idx] != 2'b00)
          bht[update_idx] <= bht[update_idx] - 2'd1;
      end
    end
  end

endmodule : branch_predictor

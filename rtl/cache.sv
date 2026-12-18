// cache.sv - Phase 3 data cache.
// Direct-mapped, write-through, no-write-allocate.
// The CPU holds the request stable until resp_ready = 1.
// Accesses are assumed to be naturally aligned.
module cache #(
    parameter int NUM_SETS   = 16,
    parameter int BLOCK_SIZE = 16   // bytes per line
) (
    input  logic        clk,
    input  logic        rst_n,

    // CPU side
    input  logic        req_valid,
    input  logic        req_we,
    input  logic [31:0] req_addr,
    input  logic [31:0] req_wdata,
    input  logic [1:0]  req_size,      // 00 byte, 01 half, 10 word
    input  logic        req_unsigned,
    output logic [31:0] resp_rdata,
    output logic        resp_ready,

    // Memory side
    output logic        mem_req_valid,
    output logic        mem_req_we,
    output logic [31:0] mem_req_addr,
    output logic [31:0] mem_req_wdata,
    output logic [1:0]  mem_req_size,
    input  logic [31:0] mem_resp_rdata,
    input  logic        mem_resp_ready,

    // Statistics
    output logic [31:0] hit_count,
    output logic [31:0] miss_count
);

  localparam int WORDS    = BLOCK_SIZE / 4;
  localparam int OFFSET_W = $clog2(BLOCK_SIZE);
  localparam int INDEX_W  = $clog2(NUM_SETS);
  localparam int TAG_W    = 32 - INDEX_W - OFFSET_W;
  localparam int WORD_W   = $clog2(WORDS);

  logic             valid_q [NUM_SETS];
  logic [TAG_W-1:0] tag_q   [NUM_SETS];
  logic [31:0]      data_q  [NUM_SETS][WORDS];

  // Address split: | tag | index | offset |
  logic [TAG_W-1:0]   tag;
  logic [INDEX_W-1:0] index;
  logic [WORD_W-1:0]  word_sel;
  assign tag      = req_addr[31 -: TAG_W];
  assign index    = req_addr[OFFSET_W +: INDEX_W];
  assign word_sel = req_addr[2 +: WORD_W];

  logic hit;
  assign hit = valid_q[index] && (tag_q[index] == tag);

  typedef enum logic [1:0] {IDLE, REFILL, WRITE} state_t;
  state_t            state_q;
  logic [WORD_W-1:0] fill_q;      // which word of the line is being fetched
  logic              refilled_q;  // do not count the access after a miss as a hit

  // ---------- Read data: pick byte/half and extend ----------
  logic [31:0] shifted;
  assign shifted = data_q[index][word_sel] >> {req_addr[1:0], 3'b000};

  always_comb begin
    case (req_size)
      2'b00:   resp_rdata = {{24{!req_unsigned && shifted[7]}},  shifted[7:0]};
      2'b01:   resp_rdata = {{16{!req_unsigned && shifted[15]}}, shifted[15:0]};
      default: resp_rdata = shifted;
    endcase
  end

  // ---------- Write data: merge byte/half into the cached word ----------
  logic [31:0] wmask, merged;
  always_comb begin
    case (req_size)
      2'b00:   wmask = 32'h0000_00FF << {req_addr[1:0], 3'b000};
      2'b01:   wmask = 32'h0000_FFFF << {req_addr[1:0], 3'b000};
      default: wmask = 32'hFFFF_FFFF;
    endcase
    merged = (data_q[index][word_sel] & ~wmask) |
             ((req_wdata << {req_addr[1:0], 3'b000}) & wmask);
  end

  // ---------- Outputs ----------
  assign resp_ready = (state_q == IDLE  && req_valid && !req_we && hit) ||
                      (state_q == WRITE && mem_resp_ready);

  assign mem_req_valid = (state_q != IDLE);
  assign mem_req_we    = (state_q == WRITE);
  assign mem_req_addr  = (state_q == REFILL)
                         ? {req_addr[31:OFFSET_W], fill_q, 2'b00}
                         : req_addr;
  assign mem_req_wdata = req_wdata;
  assign mem_req_size  = (state_q == REFILL) ? 2'b10 : req_size;

  // ---------- State machine ----------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q    <= IDLE;
      fill_q     <= '0;
      refilled_q <= 1'b0;
      hit_count  <= 32'd0;
      miss_count <= 32'd0;
      for (int i = 0; i < NUM_SETS; i++) valid_q[i] <= 1'b0;
    end else begin
      case (state_q)
        IDLE: if (req_valid) begin
          if (req_we) begin
            if (hit) hit_count  <= hit_count + 1;
            else     miss_count <= miss_count + 1;
            state_q <= WRITE;
          end else if (hit) begin
            if (!refilled_q) hit_count <= hit_count + 1;
            refilled_q <= 1'b0;
          end else begin
            miss_count     <= miss_count + 1;
            valid_q[index] <= 1'b0;
            fill_q         <= '0;
            state_q        <= REFILL;
          end
        end

        REFILL: if (mem_resp_ready) begin
          data_q[index][fill_q] <= mem_resp_rdata;
          fill_q <= fill_q + 1'b1;
          if (fill_q == WORD_W'(WORDS - 1)) begin
            tag_q[index]   <= tag;
            valid_q[index] <= 1'b1;
            refilled_q     <= 1'b1;
            state_q        <= IDLE;
          end
        end

        WRITE: if (mem_resp_ready) begin
          if (hit) data_q[index][word_sel] <= merged;
          state_q <= IDLE;
        end

        default: state_q <= IDLE;
      endcase
    end
  end

endmodule : cache

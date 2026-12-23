## 4. Bonus: Assertions & Functional Coverage

### 4.1 Pipeline Invariants & Assertions

All checks are in `tb/pipeline_checker.sv`, attached to `core_top` with `bind`, so no RTL file was modified. The checker keeps a shadow pipeline that gives every fetched instruction an ID and its correct next PC.

| Invariant | Assertions |
|---|---|
| No instruction retires twice, no squashed instruction retires | `a_no_double_retire`, `a_no_squashed_retire`, `a_no_write_when_stale` |
| Retirement follows program order (no wrong-path retirement) | `a_retire_order` |
| Forwarding only from valid, register-writing slots, and never missed | `a_fwd_{a,b}_{exmem,memwb}`, `a_fwd_{a,b}_needed`, `a_no_load_fwd_from_exmem` |
| Load-use stall and bubbles behave correctly | `a_loaduse_bubble`, `a_loaduse_one_cycle`, `a_loaduse_hold`, `a_bubble_ex_inert`, `a_bubble_mem_inert` |
| Memory stall freezes the pipeline and always ends (under 32 cycles) | `a_memstall_freeze`, `a_memstall_bounded` |
| Redirects load the right PC and flush | `a_redirect_pc`, `a_redirect_flush` |
| Bounded exception redirect (same cycle, PC = 0x4 on the next) | `a_exc_redirect`, `a_exc_pc`, `a_exc_flush`, `a_exc_no_mem_access` |
| x0 reads zero, one user of backing memory at a time, no page or permission fault | `a_x0_rs1`, `a_x0_rs2`, `a_mem_port_exclusive`, `a_no_page_fault`, `a_no_perm_fault` |

Example (no double retirement and bounded exception redirect):

```systemverilog
`CHECK(a_no_double_retire, (retire && id_memwb != 0) |-> id_memwb > last_id)
`CHECK(a_exc_redirect, exc_valid |-> redirect_go && redirect_target == TRAP_PC)
`CHECK(a_exc_pc, exc_valid |=> if_pc == TRAP_PC)
```

**Do the assertions catch bugs?** `make mutants` plants one bug at a time in a temporary copy of the design:

| Injected bug | Caught by |
|---|---|
| Held MEM/WB not marked stale | `a_no_double_retire`, `a_memstall_freeze` |
| x0 is forwarded from EX/MEM | `a_fwd_a_exmem` |
| No load-use stall | `a_no_load_fwd_from_exmem` |
| No EX/MEM forwarding on operand A | `a_fwd_a_needed` |
| Faulting instruction still retires | `a_no_squashed_retire` |
| Redirect does not flush IF/ID | `a_redirect_flush` |
| Predicted-taken, not-taken branch not repaired | `a_retire_order` |
| Cache never finishes a store | `a_memstall_bounded` |

### 4.2 Functional Coverage Results

`make coverage` runs every program in `tb/programs` three times (default, `+STATIC_PRED`, `+IDEAL_MEM`), compares each run with the golden model and merges the counts. Verilator 5.020 does not save coverage in `--binary` mode, so `tb/cov_main.cpp` writes it.

The existing programs reached 39 of 49 points. The 10 holes (not-taken side of five branch types, `jalr`, and byte/half loads and stores) were closed with `cov_branches.s` and `cov_subword.s`.

Runs: 78, failed: 0

Functional coverage: 49/49 (100.0%)
Line coverage (RTL + testbench): 159/190 (83.7%)

| Cover point | Hits |
|---|---:|
| `haz_fwd_a_exmem` | 1386 |
| `haz_fwd_b_exmem` | 36 |
| `haz_fwd_a_memwb` | 60 |
| `haz_fwd_b_memwb` | 721 |
| `haz_fwd_priority` | 243 |
| `haz_fwd_from_held_wb` | 48 |
| `haz_x0_no_forward` | 156 |
| `haz_loaduse_rs1` | 9 |
| `haz_loaduse_rs2` | 453 |
| `haz_wb_to_id_bypass` | 838 |
| `haz_loaduse_during_miss` | 226 |
| `br_beq_taken` | 6 |
| `br_beq_ntaken` | 3 |
| `br_bne_taken` | 885 |
| `br_bne_ntaken` | 36 |
| `br_blt_taken` | 3 |
| `br_blt_ntaken` | 3 |
| `br_bge_taken` | 3 |
| `br_bge_ntaken` | 3 |
| `br_bltu_taken` | 3 |
| `br_bltu_ntaken` | 3 |
| `br_bgeu_taken` | 3 |
| `br_bgeu_ntaken` | 3 |
| `br_jal` | 30 |
| `br_jalr` | 6 |
| `bp_correct_taken` | 570 |
| `bp_correct_ntaken` | 29 |
| `bp_miss_was_taken` | 333 |
| `bp_miss_was_ntaken` | 22 |
| `exc_illegal` | 3 |
| `exc_ecall` | 9 |
| `exc_load_misaligned` | 6 |
| `exc_store_misaligned` | 6 |
| `exc_with_older_in_wb` | 22 |
| `exc_over_taken_jump` | 3 |
| `mem_lb` | 6 |
| `mem_lh` | 6 |
| `mem_lw` | 1605 |
| `mem_sb` | 3 |
| `mem_sh` | 3 |
| `mem_sw` | 225 |
| `cache_load_hit` | 912 |
| `cache_load_miss` | 166 |
| `cache_evict_line` | 80 |
| `cache_store_hit` | 6 |
| `cache_store_miss` | 148 |
| `tlb_hit_no_walk` | 876 |
| `tlb_miss_refill` | 356 |
| `tlb_replacement` | 312 |

**Not covered by design:** a predicted-taken branch with a wrong target is not a cover point. The BTB compares the full tag and a conditional branch has a fixed offset, so for fixed code it cannot happen.

**Limitation found:** the page table maps only 64 pages (addresses below `0x4000`) and there is no page-fault trap. A load or store above that would stall forever. `a_no_page_fault` now reports it.

### 4.3 Explicit AI Usage (Bonus)

* **Tool used:** Claude
* **Prompt:** "I want to make the bonus task", with a screenshot of the assignment, the starter repository link and our repository link.
* **AI output:** `tb/pipeline_checker.sv`, `tb/cov_main.cpp`, `sw/coverage.py`, `sw/mutants.py`, `cov_branches.s`, `cov_subword.s`, Makefile targets and a draft of this section.
* **Checks and corrections made by the AI in its own environment (Verilator 5.020):**
  * `--binary` produced no coverage file, so a custom `main` was added.
  * `golden_model.py` crashes when `sb`/`sh` store a register value wider than the access, so the test data was limited to 8 and 16 bits.
  * A squashed-instruction retirement was first reported as a double retirement, so it got its own assertion.
  * The assertions were tested against the 8 injected bugs above.
* **Verification by our team:** `[Fill in: what you ran, which waveforms you inspected, anything you changed or rejected]`

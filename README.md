# RV32I 5-Stage Pipelined Processor

A 5-stage pipelined **RV32I** processor in SystemVerilog, simulated with Verilator and verified against a Python golden model.
Course project for **EECG341 Advanced Processor Architecture**, Cairo University, Faculty of Engineering, EECE Department.

## Project status

| Phase | Scope | Status |
| :--- | :--- | :--- |
| 0 | Baseline datapath check | Passing |
| 1 | Forwarding and load-use stalling | Passing |
| 2 | Branches, precise exceptions, 2-bit BHT + BTB | Passing |
| 3 | Data cache, TLB, page table walker | Passing |
| Bonus | Assertions and coverage | 29 assertions, 49/49 cover points ([details](docs/bonus_report.md)) |

Every test program retires exactly the same instruction trace as `sw/golden_model.py`.

## Architecture

```mermaid
flowchart LR
    IF["<b>IF</b><br/>PC<br/>BHT + BTB"] --> ID["<b>ID</b><br/>Decode<br/>Hazard unit"] --> EX["<b>EX</b><br/>ALU<br/>Forwarding<br/>Branch resolve"] --> MEM["<b>MEM</b><br/>TLB + cache<br/>Exceptions"] --> WB["<b>WB</b><br/>Write back"]
```

| Control path | From | To | Purpose |
| :--- | :--- | :--- | :--- |
| Forwarding | MEM, WB | EX | Avoid stalls on back-to-back dependencies |
| Load-use stall | ID | IF, ID | One bubble when a load feeds the next instruction |
| Branch redirect | EX | IF | Fetch the correct path after a mispredict |
| Exception redirect | MEM | IF | Flush younger instructions, jump to the trap vector |
| Memory stall | MEM | IF to EX | Freeze the pipeline during a cache or TLB miss |

| Phase | What was built | Main files |
| :--- | :--- | :--- |
| 1 | Forwarding from EX/MEM and MEM/WB, one-cycle load-use stall | `hazard_unit.sv`, `ex_stage.sv` |
| 2 | Branches and jumps, 64-entry 2-bit saturating BHT with BTB, precise exceptions with pipeline flush | `branch_predictor.sv`, `core_top.sv` |
| 3 | Data cache, TLB, page table walker, stall logic | `cache.sv`, `tlb.sv`, `ptw.sv`, `slow_mem.sv`, `mem_stage.sv` |

Exceptions jump to the trap vector `0x4`: illegal instruction (cause 2), ECALL (11), misaligned load (4) and misaligned store (6).

### Memory hierarchy

```mermaid
flowchart LR
    CPU[MEM stage] -->|virtual address| TLB[TLB]
    TLB -->|physical address| C[Data cache]
    C <--> M[(Backing memory)]
    TLB -. miss .-> W[Page table walker]
    W <--> M
    W -. refill .-> TLB
```

| Block | Design |
| :--- | :--- |
| Data cache | Direct-mapped, 16 sets, 16-byte lines (256 B), write-through, no-write-allocate |
| TLB | 4 entries, fully associative, FIFO replacement, write-permission bit |
| Page table walker | Single level, table base `0x3F00`, 256-byte pages |
| Backing memory | Fixed 4-cycle latency per access |

## Results

**Phase 2: static (always not-taken) vs dynamic (2-bit BHT + BTB)**

| Program | Static CPI | Dynamic CPI | Static mispredict | Dynamic mispredict |
| :--- | ---: | ---: | ---: | ---: |
| `loc_sequential` | 1.561 | 1.159 | 97.9% | 3.6% |
| `phase2_step2_predictor` | 1.315 | 1.130 | 87.5% | 25.0% |
| `sample_branch` | 1.550 | 1.350 | 80.0% | 40.0% |

**Phase 3: ideal memory vs TLB + cache** (`make measure`)

| Program | Ideal CPI | CPI with TLB + cache | Cache hit | TLB hit |
| :--- | ---: | ---: | ---: | ---: |
| `loc_sequential` | 1.16 | 1.74 | 58.3% | 99.5% |
| `loc_temporal` | 1.03 | 1.31 | 96.0% | 99.0% |
| `loc_stride` | 1.06 | 6.56 | 0.0% | 95.0% |
| `tlb_few_pages` | 1.03 | 1.29 | 96.7% | 96.7% |
| `tlb_many_pages` | 1.12 | 4.59 | 95.0% | 0.0% |

`loc_stride` conflicts on every cache set, and `tlb_many_pages` cycles through 8 pages in a 4-entry TLB, so both thrash on purpose.

## Getting started

Requirements: Verilator 5.0+, `make`, `g++`, Python 3, and GTKWave or WaveTrace (Ubuntu 24.04 or WSL).

```bash
sudo apt install -y verilator build-essential make git python3 gtkwave
git clone https://github.com/youssefmntt-prog/rv32i-project
cd rv32i-project
```

| Command | What it does |
| :--- | :--- |
| `make test` | Runs the default program and compares with the golden model |
| `make test PROGRAM=tb/programs/p1_load_use.s` | Runs any assembly program |
| `make test PROGRAM=tb/programs/p2_exc_ecall.s TRAP_VECTOR=0x4` | Programs that raise exceptions need the trap vector |
| `make test_cache` | Cache unit test |
| `make test_tlb` | TLB and page walker unit test |
| `make measure` | Phase 3 CPI and hit-rate table |
| `make coverage` | Runs all programs, writes `coverage_report.md` |
| `make mutants` | Plants bugs in a copy to show the assertions catch them |
| `make clean` | Removes build output |

Waveforms are written to `dump.vcd`, `cache.vcd` and `tlb.vcd`. Open them with `gtkwave dump.vcd`.

## Repository layout

```text
rtl/    SystemVerilog design
tb/     Testbenches (tb_core, tb_cache, tb_tlb) and test programs (tb/programs)
sw/     Assembler, golden model, test runner, measurement script
docs/   Report template and the original course instructions
```

Test programs are named by phase: `p1_*` hazards, `p2_*` exceptions, `loc_*` and `tlb_*` memory hierarchy, `p3_*` exceptions combined with cache misses.

## Team

| Member | Responsibility |
| :--- | :--- |
| Nooreldin Elhossainy | Phase 0 and Phase 1: baseline test program, pipeline hazards |
| Ahmed Mansour, Mahmoud Hablas | Phase 2: branches, exceptions, branch prediction |
| Youssef Montasser, Youssef Hamed | Phase 3: cache, TLB, page table walker, integration |
| Ahmed Hossam El-Din Hassan Mohamed | Bonus: assertions and functional coverage |

### Workflow

Each phase was developed on its own branch and merged into `main` through a pull request once its tests passed.

```text
main ─┬─ phase1  ──┐
      ├─ phase2  ──┼─► integration ─► final-project ─► main
      └─ phase3  ──┘
```

To contribute: branch from `main`, run `make test` and the relevant unit tests, then open a pull request.

## Credits

The starter skeleton, assembler and golden model were provided by the course staff
([eecg341-rv32i-core](https://github.com/helmenier-cufe-fa26/eecg341-rv32i-core)).

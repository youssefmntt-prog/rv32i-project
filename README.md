# RV32I 5-Stage Pipelined Processor

A 5-stage pipelined **RV32I** processor in SystemVerilog, simulated with Verilator.
Course project for **EECG341 Advanced Processor Architecture**, Cairo University, Faculty of Engineering, EECE Department.

## Project status

| Phase | Scope | Status |
| :--- | :--- | :--- |
| 0 | Baseline hazard-free datapath check | Passing against the golden model |
| 1 | Forwarding and load-use stalling | Pending |
| 2 | Branches, exceptions, 2-bit predictor + BTB | Pending |
| 3 | Data cache, TLB, page table walker | Unit tests passing on branch `phase3`; pipeline integration pending |
| Bonus | Assertions and coverage | Not started |

## Pipeline

```mermaid
flowchart LR
    IF[IF<br/>Fetch] --> ID[ID<br/>Decode] --> EX[EX<br/>Execute] --> MEM[MEM<br/>Memory] --> WB[WB<br/>Write back]
```

## Phase 3: memory hierarchy

The code is on the `phase3` branch. Planned data path after integration:

```mermaid
flowchart LR
    CPU[MEM stage] -->|virtual address| TLB[TLB]
    TLB -->|physical address| C[Data cache]
    C <--> M[(Backing memory)]
    TLB -. miss .-> W[Page table walker]
    W <--> M
    W -. refill .-> TLB
```

| Block | File | Design |
| :--- | :--- | :--- |
| Data cache | `rtl/cache.sv` | Direct-mapped, 16 sets, 16-byte lines, write-through, no-write-allocate |
| TLB | `rtl/tlb.sv` | 4 entries, fully associative, FIFO replacement, write permission bit |
| Page table walker | `rtl/ptw.sv` | Single level, table base `0x3F00`, 256-byte pages |
| Backing memory | `rtl/slow_mem.sv` | Fixed 4-cycle latency per access |

Stall cycles measured in unit simulation:

| Event | Stall cycles |
| :--- | :---: |
| Cache read hit | 0 |
| Cache read miss (4-word refill) | 17 |
| Cache write (write-through) | 4 |
| TLB miss (page walk) | 4 |

## Getting started

Requirements: Verilator 5.0+, `make`, `g++`, Python 3, and GTKWave or WaveTrace (Ubuntu 24.04 / WSL recommended).

```bash
sudo apt install -y verilator build-essential make git python3 gtkwave
git clone https://github.com/youssefmntt-prog/rv32i-project
cd rv32i-project
```

Run the Phase 0 and Phase 3 tests:

```bash
git checkout phase3
make test PROGRAM=tb/programs/phase0_basic.s   # core vs. golden model
make test_cache                                # cache unit test
make test_tlb                                  # TLB + page walker unit test
```

Waveforms are written to `dump.vcd`, `cache.vcd` and `tlb.vcd`.

## Repository layout

```text
rtl/    SystemVerilog design
tb/     Testbenches and assembly test programs
sw/     RV32I assembler, golden model, test runner
docs/   Report template and original course instructions
```

## Team workflow

Each phase has its own branch and is merged into `main` once its tests pass.

```bash
git checkout -b phase1 origin/main    # use phase2 for Phase 2
# edit and test
git add -A
git commit -m "Describe the change"
git push -u origin phase1
```

| Member | Responsibility |
| :--- | :--- |
| Youssef Montasser | Phase 3: memory hierarchy |

## Credits

The starter skeleton, assembler and golden model were provided by the course staff
([eecg341-rv32i-core](https://github.com/helmenier-cufe-fa26/eecg341-rv32i-core)).

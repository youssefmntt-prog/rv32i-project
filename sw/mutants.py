#!/usr/bin/env python3
"""
mutants.py - show that the assertions catch real bugs.

Plants one bug at a time in a TEMPORARY COPY of the project, rebuilds, runs the
test programs and prints which assertions fired. Your RTL is not modified.
Usage: make mutants        (takes a few minutes)
"""
import glob, os, re, shutil, subprocess, sys, tempfile

# (description, file, original text, buggy text)
MUTANTS = [
    ("Held MEM/WB not marked stale", "rtl/core_top.sv",
     "memwb_stale_q       <= 1'b1;", "memwb_stale_q       <= 1'b0;"),
    ("x0 is forwarded from EX/MEM", "rtl/hazard_unit.sv",
     "exmem_reg_write && (exmem_rd_addr != 5'd0) && (exmem_rd_addr == idex_rs1_addr)",
     "exmem_reg_write && (exmem_rd_addr == idex_rs1_addr)"),
    ("No load-use stall", "rtl/hazard_unit.sv",
     "if (idex_mem_read &&", "if (1'b0 && idex_mem_read &&"),
    ("No EX/MEM forwarding on operand A", "rtl/hazard_unit.sv",
     "fwd_a_sel = 2'b01;", "fwd_a_sel = 2'b00;"),
    ("Faulting instruction still retires", "rtl/core_top.sv",
     "memwb_valid_q       <= exmem_valid_q && !exc_valid;",
     "memwb_valid_q       <= exmem_valid_q;"),
    ("Redirect does not flush IF/ID", "rtl/core_top.sv",
     "end else if (redirect_go) begin\n      ifid_valid_q",
     "end else if (1'b0) begin\n      ifid_valid_q"),
    ("Predicted-taken, not-taken not repaired", "rtl/ex_stage.sv",
     "mispredict = pred_taken;", "mispredict = 1'b0;"),
    ("Cache never finishes a store", "rtl/cache.sv",
     "(state_q == WRITE && mem_resp_ready);", "1'b0;"),
]


def run_mutant(path, old, new):
    with tempfile.TemporaryDirectory() as tmp:
        work = os.path.join(tmp, "p")
        shutil.copytree(".", work, ignore=shutil.ignore_patterns("obj_dir", ".git", "*.vcd"))
        target = os.path.join(work, path)
        src = open(target, encoding="utf-8").read().replace("\r\n", "\n")
        if old not in src:
            return None, "pattern not found (RTL changed?)"
        open(target, "w", encoding="utf-8").write(src.replace(old, new, 1))
        build = subprocess.run(["make", "-C", work, "build", "VERILATOR=verilator -Wno-fatal"],
                               capture_output=True, text=True)
        if build.returncode != 0:
            return None, "build failed"
        fired = {}
        for hexf in sorted(glob.glob("tb/programs/*.hex")):
            res = subprocess.run(["obj_dir/Vtb_core", f"+PROGRAM={os.path.abspath(hexf)}",
                                  "+MAX_CYCLES=20000"],
                                 cwd=work, capture_output=True, text=True, timeout=120)
            for name in re.findall(r"ASSERTION FAILED: (\w+)", res.stdout + res.stderr):
                fired[name] = fired.get(name, 0) + 1
        return fired, ""


def main():
    missed = 0
    print("| Injected bug | Caught by (programs) |\n|---|---|")
    for desc, path, old, new in MUTANTS:
        fired, err = run_mutant(path, old, new)
        if not fired:
            missed += 1
            cell = err or "NOT CAUGHT"
        else:
            cell = ", ".join(f"`{n}` ({c})" for n, c in sorted(fired.items(), key=lambda x: -x[1]))
        print(f"| {desc} | {cell} |", flush=True)
    sys.exit(1 if missed else 0)


if __name__ == "__main__":
    main()

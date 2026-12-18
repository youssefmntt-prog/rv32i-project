#!/usr/bin/env python3
"""
measure.py - Phase 3 measurement runner.

For each test program: assemble, run the RTL twice (ideal memory baseline and
cache+TLB), check BOTH retirement traces against the golden model, and print
a markdown results table (CPI, cache hit rate, TLB hit rate).

Usage:  make measure
        python3 sw/measure.py [prog.s ...] [--max-cycles N]
"""
import argparse, re, subprocess, sys

DEFAULT = ["loc_sequential", "loc_temporal", "loc_stride",
           "tlb_few_pages", "tlb_many_pages"]
SIM = "obj_dir/Vtb_core"


def run(hexf, ideal, max_cycles):
    args = [SIM, f"+PROGRAM={hexf}", f"+MAX_CYCLES={max_cycles}"]
    if ideal:
        args.append("+IDEAL_MEM")
    out = subprocess.run(args, capture_output=True, text=True, check=True).stdout
    m = re.search(r"MEMSTATS .*", out)
    if not m:
        sys.exit(f"no MEMSTATS line (did the program reach ebreak within {max_cycles} cycles?)")
    st = dict(re.findall(r"(\w+)=([\w.+%]+)", m.group(0)))
    subprocess.run([sys.executable, "sw/golden_model.py", hexf, "--max-instrs",
                    str(max_cycles), "--out", "golden_log.txt"],
                   capture_output=True, check=True)
    ok = open("golden_log.txt").read() == open("retire_log.txt").read()
    return st, ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("progs", nargs="*")
    ap.add_argument("--max-cycles", type=int, default=20000)
    a = ap.parse_args()
    progs = a.progs or [f"tb/programs/{p}.s" for p in DEFAULT]

    rows, all_ok = [], True
    for p in progs:
        hexf = p[:-2] + ".hex"
        subprocess.run([sys.executable, "sw/asm.py", p, "-o", hexf],
                       capture_output=True, check=True)
        ideal, ok1 = run(hexf, True, a.max_cycles)
        hier, ok2 = run(hexf, False, a.max_cycles)
        ok = ok1 and ok2
        all_ok &= ok
        slow = float(hier["cycles"]) / float(ideal["cycles"])
        rows.append((p.split("/")[-1], ideal["retired"], ideal["cycles"], ideal["CPI"],
                     hier["cycles"], hier["CPI"], slow,
                     hier["cache_hits"], hier["cache_misses"], hier["cache_hit_rate"],
                     hier["tlb_accesses"], hier["tlb_misses"], hier["tlb_hit_rate"],
                     "PASS" if ok else "FAIL"))

    print("| Program | Instr | Ideal cycles | Ideal CPI | Cache+TLB cycles | Cache+TLB CPI | Slowdown "
          "| D$ hits | D$ misses | D$ hit % | TLB acc | TLB miss | TLB hit % | vs golden |")
    print("|" + "---|" * 14)
    for r in rows:
        print("| {} | {} | {} | {} | {} | {} | {:.2f}x | {} | {} | {} | {} | {} | {} | {} |".format(*r))
    sys.exit(0 if all_ok else 1)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""
coverage.py - run every test program on the coverage build, check each one
against the golden model, merge the coverage counts and write a report.

Each program runs three times: default, +STATIC_PRED, +IDEAL_MEM.
Usage: make coverage
"""
import collections, glob, os, re, subprocess, sys

SIM = "obj_dir/cov/Vtb_core"
MODES = {"default": [], "static": ["+STATIC_PRED"], "ideal": ["+IDEAL_MEM"]}
MAX_CYCLES = "20000"


def read_dat(path):
    """Yield (page, name, location, count) for every point in a .dat file."""
    for line in open(path, encoding="latin-1"):
        if not line.startswith("C '"):
            continue
        body, count = line[3:].rsplit("' ", 1)
        f = dict(kv.split("\x02", 1) for kv in body.split("\x01") if "\x02" in kv)
        loc = (f.get("f"), f.get("l"), f.get("n"), f.get("h"))
        yield f.get("page", ""), f.get("o", ""), loc, int(count)


def main():
    user = collections.Counter()
    lines = collections.Counter()
    failures, runs = [], 0

    for src in sorted(glob.glob("tb/programs/*.s")):
        hexf = src[:-2] + ".hex"
        subprocess.run([sys.executable, "sw/asm.py", src, "-o", hexf],
                       capture_output=True, check=True)
        # A trap vector is harmless for programs that never trap
        subprocess.run([sys.executable, "sw/golden_model.py", hexf,
                        "--max-instrs", MAX_CYCLES, "--trap-vector", "0x4",
                        "--out", "golden_log.txt"], capture_output=True, check=True)
        golden = open("golden_log.txt").read()

        for mode, flags in MODES.items():
            dat = f"obj_dir/cov/{os.path.basename(src)[:-2]}_{mode}.dat"
            res = subprocess.run([SIM, f"+PROGRAM={hexf}", f"+MAX_CYCLES={MAX_CYCLES}",
                                  f"+COVFILE={dat}", *flags],
                                 capture_output=True, text=True)
            runs += 1
            if res.returncode != 0 or "EBREAK retired" not in res.stdout:
                why = re.search(r"ASSERTION FAILED: \w+", res.stdout + res.stderr)
                failures.append(f"{src} [{mode}]: {why.group(0) if why else 'no EBREAK'}")
                continue
            if open("retire_log.txt").read() != golden:
                failures.append(f"{src} [{mode}]: differs from golden model")
            for page, name, loc, count in read_dat(dat):
                if page.startswith("v_user"):
                    user[name] += count
                elif page.startswith("v_line"):
                    lines[loc] += count

    # Keep the order in which the points appear in the checker
    order = re.findall(r"`COVER\((\w+),", open("tb/pipeline_checker.sv").read())
    order = [n for n in order if n in user]
    hit = sum(1 for n in order if user[n])
    line_hit = sum(1 for v in lines.values() if v)

    out = [f"Runs: {runs}, failed: {len(failures)}", "",
           f"Functional coverage: {hit}/{len(order)} ({100*hit/max(len(order),1):.1f}%)",
           f"Line coverage (RTL + testbench): {line_hit}/{len(lines)} "
           f"({100*line_hit/max(len(lines),1):.1f}%)", "",
           "| Cover point | Hits |", "|---|---:|"]
    out += [f"| `{n}` | {user[n]} |" for n in order]
    report = "\n".join(out) + "\n"
    open("coverage_report.md", "w").write(report)
    print(report)
    for f in failures:
        print("FAIL:", f)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()

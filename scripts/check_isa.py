#!/usr/bin/env python3
"""Check that a built engine binary only uses the ISA its label promises.

The distribution assets are labelled by what the engine itself requires, not by
what the build machine happened to support:

  * `portable` -- the x86-64 baseline: SSE2 only. `tzcnt` is allowed because its
    encoding is `REP BSF`, which executes as `bsf` on every x86-64 CPU.
  * `bmi2`     -- POPCNT + BMI1 + BMI2 (popcnt, pext, pdep, andn, blsr, shlx,
    shrx, sarx, tzcnt), and nothing beyond.

Any VEX/AVX instruction (`vpxor`, `vpermd`, `vpternlog*`, `vpbroadcast*`, ...)
is a bug in both labels: it turns the binary into a SIGILL on older CPUs.

Only the engine's own code is inspected (`bbchess__*`, `ada__*`, `babachess*`
symbols); a statically linked libc/libgcc carries IFUNC variants for faster
CPUs and dispatches them at run time, so counting the whole binary would
report instructions the CPU never executes.

Usage: scripts/check_isa.py <binary> <portable|bmi2> [--objdump <path>]
Exit status 0 when clean, 1 with the offending functions otherwise.
"""

import argparse
import re
import subprocess
import sys

AVX = re.compile(r'^v[a-z0-9]+$')
BMI1 = {"andn", "bextr", "blsi", "blsmsk", "blsr", "tzcnt"}
BMI2 = {"pext", "pdep", "bzhi", "mulx", "rorx", "sarx", "shlx", "shrx"}
POPCNT = {"popcnt"}

ALLOWED = {
    "portable": {"tzcnt"},          # REP BSF: executes as bsf anywhere
    "bmi2": BMI1 | BMI2 | POPCNT,
}

ENGINE_PREFIXES = ("bbchess", "ada__", "babachess", "tb_", "probe_root",
                   "probe_wdl", "probe_dtz")

FUNCTION = re.compile(r'^[0-9a-f]+ <([^>]+)>:')
MNEMONIC = re.compile(r'^\s+[0-9a-f]+:\s+(?:[0-9a-f]{2} )+\s*([a-z][a-z0-9]*)\b')


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("binary")
    parser.add_argument("label", choices=sorted(ALLOWED))
    parser.add_argument("--objdump", default="objdump")
    args = parser.parse_args()

    dump = subprocess.run([args.objdump, "-d", args.binary],
                          capture_output=True, text=True, check=True).stdout
    allowed = ALLOWED[args.label]
    offenders = {}
    current = ""
    for line in dump.splitlines():
        match = FUNCTION.match(line)
        if match:
            current = match.group(1)
            continue
        if not current.startswith(ENGINE_PREFIXES) or current.endswith(".cold"):
            continue
        match = MNEMONIC.match(line)
        if not match:
            continue
        mnemonic = match.group(1)
        if AVX.match(mnemonic):
            bad = True            # AVX/AVX2/AVX-512 belongs in neither label
        elif mnemonic in (BMI1 | BMI2 | POPCNT):
            bad = mnemonic not in allowed
        else:
            bad = False
        if bad:
            offenders.setdefault(current, {}).setdefault(mnemonic, 0)
            offenders[current][mnemonic] += 1

    if not offenders:
        print(f"ISA check OK: {args.binary} matches label '{args.label}'")
        return 0
    print(f"ISA check FAILED: {args.binary} claims '{args.label}' but the "
          f"engine uses instructions beyond it:")
    totals = {}
    for function, found in offenders.items():
        for mnemonic, count in found.items():
            totals[mnemonic] = totals.get(mnemonic, 0) + count
    print("  " + ", ".join(f"{m}x{n}" for m, n in sorted(totals.items())))
    for function in sorted(offenders)[:10]:
        found = ", ".join(f"{m}" for m in sorted(offenders[function]))
        print(f"  in {function}: {found}")
    if len(offenders) > 10:
        print(f"  ... and {len(offenders) - 10} more function(s)")
    return 1


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Style gate for the Ada sources.

Three mechanical rules keep the tree readable without imposing a formatter:

  * no line longer than MAX_COLUMNS (the widest legitimate line today is a
    100-column FEN literal; the 781-entry Polyglot table is folded three
    values per line so that the rule holds without an exception list),
  * no tab characters (GNAT's own output and every editor here use spaces;
    a tab makes the column count meaningless),
  * no trailing whitespace (invisible in review, noisy in diffs).

Run from the repository root: python3 scripts/check_style.py
Exit status 0 when clean, 1 with a file:line list otherwise.
"""

import glob
import sys

MAX_COLUMNS = 100
PATTERNS = ("src/*.ads", "src/*.adb")


def main() -> int:
    failures = []
    checked = 0
    for pattern in PATTERNS:
        for path in sorted(glob.glob(pattern)):
            checked += 1
            with open(path, encoding="utf-8") as handle:
                for number, line in enumerate(handle, start=1):
                    text = line.rstrip("\n")
                    if len(text) > MAX_COLUMNS:
                        failures.append(
                            f"{path}:{number}: {len(text)} columns (max {MAX_COLUMNS})")
                    if "\t" in text:
                        failures.append(f"{path}:{number}: tab character")
                    if text != text.rstrip():
                        failures.append(f"{path}:{number}: trailing whitespace")

    for failure in failures:
        print(failure)
    print(f"style check: {checked} files, {len(failures)} problem(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

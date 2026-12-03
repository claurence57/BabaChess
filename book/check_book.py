#!/usr/bin/env python3
"""Validate a Polyglot opening book.

Two levels, both cheap:

  1. **Structure** -- size, sort order, move field widths, duplicate or
     contradictory records. Needs only the file.
  2. **Legality** (default, `--structure-only` skips it) -- walk every line
     reachable from the seeds and refuse any entry whose move is not legal in
     the position it is offered for. This is the defect that breaks an engine
     silently: `BBChess.Polyglot` revalidates moves at probe time, but a book
     that needs that safety net is a broken book.

Usage:
    python3 book/check_book.py books/book.bin --seeds book/seeds.epd
Exit status 0 when the book passes, 1 otherwise.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import chess
    import chess.polyglot
except ImportError:                                    # pragma: no cover
    raise SystemExit("python-chess is required for the book tools: use the "
                     "project venv (~/.venvs/chess/bin/python3) or install "
                     "'chess' with pip")


from booklib import (check_structure, load_seeds, read_entries,   # noqa: E402
                     walk)


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate a Polyglot opening book (structure, then legality)")
    parser.add_argument("book", help="the .bin file to validate")
    parser.add_argument("--seeds", default="book/seeds.epd",
                        help="EPD/FEN file of starting positions (default: %(default)s)")
    parser.add_argument("--max-plies", type=int, default=16,
                        help="deepest ply the engine probes (default: %(default)s)")
    parser.add_argument("--limit", type=int, default=None,
                        help="stop the walk after this many positions")
    parser.add_argument("--structure-only", action="store_true",
                        help="skip the legality walk")
    args = parser.parse_args()

    try:
        entries = read_entries(args.book)
    except (OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1

    structure = check_structure(entries)
    size_mb = Path(args.book).stat().st_size / (1 << 20)
    print(f"book    : {args.book} ({size_mb:.1f} MiB)")
    print(f"entries : {structure.entries} ({structure.keys} distinct keys)")
    print(f"weights : {structure.min_weight}..{structure.max_weight}")

    problems: list[str] = []
    if structure.unsorted_at is not None:
        problems.append(f"records are not sorted by key "
                        f"(first break at record {structure.unsorted_at})")
    if structure.bad_fields:
        problems.append(f"{len(structure.bad_fields)} record(s) with "
                        f"impossible move fields")
    if structure.duplicate_moves:
        problems.append(f"{structure.duplicate_moves} duplicate (key, move) "
                        f"record(s), {structure.conflicting_moves} with "
                        f"conflicting weights")

    if not args.structure_only:
        try:
            seeds = load_seeds(args.seeds)
        except (OSError, ValueError) as error:
            print(f"error: {error}", file=sys.stderr)
            return 1
        print(f"seeds   : {len(seeds)} position(s) from {args.seeds}")
        result = walk(entries, seeds, max_plies=args.max_plies, limit=args.limit)
        reachable = sum(result.depth_entries.values())
        ratio = 100.0 * reachable / structure.entries if structure.entries else 0.0
        print(f"walk    : {result.positions} positions, {reachable} entries "
              f"reachable ({ratio:.1f}% of the file), max depth "
              f"{result.max_depth}")
        if result.illegal:
            problems.append(f"{len(result.illegal)} illegal move(s)")
            for line in result.illegal:
                print(f"  illegal: {line}")

    if problems:
        print("FAILED:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print("book check OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Rewrite a Polyglot book keeping only the entries the book can reach.

A generator that requires a (position, move) pair to appear in at least N games
can orphan the rest: a line's first move survives while its second does not, so
the deeper entry exists for a position the book itself never offers. Such
entries cost space and, worse, hide that a threshold cut a prefix.

The walk starts from the seeds (the book's roots) and follows only book moves,
exactly like the engine: what it cannot reach, the engine cannot play.

Usage:
    python3 book/prune_book.py IN.bin [--out OUT.bin] [--seeds FILE]
                                     [--min-gain N] [--dry-run]
"""
import argparse
import shutil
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

from booklib import ENTRY, check_structure, load_seeds, read_entries, walk


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Keep only the book entries reachable from the seeds")
    parser.add_argument("book", metavar="BOOK")
    parser.add_argument("--out", metavar="FILE",
                        help="write here instead of rewriting in place")
    parser.add_argument("--seeds", metavar="FILE",
                        default=str(Path(__file__).resolve().parent / "seeds.epd"),
                        help="book roots (default: book/seeds.epd)")
    parser.add_argument("--dry-run", action="store_true",
                        help="report what would be dropped, change nothing")
    args = parser.parse_args()

    entries = read_entries(args.book)
    structure = check_structure(entries)
    if not structure.ok:
        print(f"{args.book}: invalid book, run check_book.py", file=sys.stderr)
        return 1

    seeds = load_seeds(args.seeds)
    result = walk(entries, seeds)
    if result.illegal:
        print(f"{args.book}: {len(result.illegal)} illegal move(s); "
              f"run check_book.py", file=sys.stderr)
        return 1

    keep = result.distinct
    dropped = len(entries) - len(keep)
    print(f"book      : {args.book} ({structure.entries} entries)")
    print(f"walk      : {result.positions} positions, {len(keep)} reachable "
          f"({100.0 * len(keep) / max(structure.entries, 1):.1f}%)")
    print(f"orphans   : {dropped} entr(y/ies) to drop "
          f"({100.0 * dropped / max(structure.entries, 1):.1f}%)")

    if args.dry_run or dropped == 0:
        return 0

    kept = [e for e in entries if (e.key, e.raw_move) in keep]
    out = Path(args.out or args.book)
    with open(out, "wb") as handle:
        for entry in kept:
            handle.write(ENTRY.pack(entry.key, entry.raw_move,
                                    entry.weight, entry.learn))
    print(f"written   : {out} ({len(kept)} entries, "
          f"{out.stat().st_size} bytes)")

    # The pruned file must still be a valid book, checked again from scratch.
    after = check_structure(read_entries(out))
    if not after.ok:
        print(f"{out}: pruned file fails its own structural check",
              file=sys.stderr)
        return 1
    print("prune OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

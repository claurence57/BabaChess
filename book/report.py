#!/usr/bin/env python3
"""Report on a Polyglot opening book: reach, depth, branching and diversity.

This is the measurement side of the sub-project. It answers the questions that
actually decide whether a book is usable:

  * how much of the file the engine can even reach from the seeds,
  * how deep the lines go (the engine stops probing at Book_Max_Ply = 16),
  * how many distinct games the book can produce (diversity -- an opening book
    whose every line is the same turns a match into one repeated game),
  * which first moves carry the weight.

It never claims Elo: SPRT neutralises the book on both sides, so a book can
only be judged on soundness (check_book.py) and diversity (here).

Usage:
    python3 book/report.py books/book.bin --seeds book/seeds.epd --samples 200
"""

from __future__ import annotations

import argparse
import random
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import chess
    import chess.polyglot
except ImportError:                                    # pragma: no cover
    raise SystemExit("python-chess is required for the book tools: use the "
                     "project venv (~/.venvs/chess/bin/python3) or install "
                     "'chess' with pip")


from booklib import load_seeds, read_entries, walk                  # noqa: E402


def sample_games(entries, seeds, max_plies: int, samples: int,
                 seed: int) -> Counter:
    """Play `samples` weighted-random games through the book and count the move
    sequences. The book is the only player: a position with no entry ends the
    game there, which is exactly what the engine would do."""
    by_key: dict[int, list] = {}
    for entry in entries:
        by_key.setdefault(entry.key, []).append(entry)
    rng = random.Random(seed)
    games: Counter = Counter()
    for _ in range(samples):
        board = rng.choice(seeds).copy()
        line = []
        for _ply in range(max_plies):
            options = by_key.get(chess.polyglot.zobrist_hash(board), [])
            moves = [e for e in options if board.is_legal(e.to_move())]
            if not moves:
                break
            weights = [max(e.weight, 1) for e in moves]
            entry = rng.choices(moves, weights=weights, k=1)[0]
            move = entry.to_move()
            line.append(move.uci())
            board.push(move)
        games[" ".join(line)] += 1
    return games


def main() -> int:
    parser = argparse.ArgumentParser(description="Report on a Polyglot opening book: reach, depth, diversity")
    parser.add_argument("book")
    parser.add_argument("--seeds", default="book/seeds.epd")
    parser.add_argument("--max-plies", type=int, default=16)
    parser.add_argument("--samples", type=int, default=200)
    parser.add_argument("--seed", type=int, default=1, help="sampling RNG seed")
    parser.add_argument("--top", type=int, default=8,
                        help="how many first moves / lines to print")
    args = parser.parse_args()

    try:
        entries = read_entries(args.book)
        seeds = load_seeds(args.seeds)
    except (OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1

    result = walk(entries, seeds, max_plies=args.max_plies)
    if not result.ok:
        print("the book is not valid: run check_book.py first", file=sys.stderr)
        return 1

    print(f"book      : {args.book}")
    print(f"entries   : {len(entries)}")
    print(f"walk      : {result.positions} positions from {len(seeds)} seed(s)")
    print()
    print("depth   positions   book entries")
    for depth in sorted(result.depth_positions):
        print(f"{depth:5d}   {result.depth_positions[depth]:9d}   "
              f"{result.depth_entries.get(depth, 0):12d}")

    print()
    entries_below = sum(n for d, n in result.depth_entries.items()
                        if d < result.max_depth)
    positions_below = sum(n for d, n in result.depth_positions.items()
                          if d < result.max_depth)
    # Two different numbers, and they do not measure the same thing:
    #   * per distinct position -- entries / distinct keys -- is how many
    #     alternatives a position offers, i.e. what the engine's weighted draw
    #     actually chooses between;
    #   * per walk position -- entries seen / positions visited -- is diluted by
    #     transpositions (a position met at several depths counts several times)
    #     and by the deepest level, where the book has almost nothing left.
    # Quoting only the second reads as "the book is narrow" when it is not:
    # the engine book prints 1.19 there while offering 3.6 moves per position.
    if positions_below:
        print(f"branching : {entries_below / positions_below:.2f} book move(s) "
              f"per walk position (depths 0..{result.max_depth - 1}); "
              f"{len(entries) / max(len({e.key for e in entries}), 1):.2f} "
              f"per distinct position")

    games = sample_games(entries, seeds, args.max_plies, args.samples, args.seed)
    print(f"diversity : {len(games)} distinct line(s) in {args.samples} sampled "
          f"games ({100.0 * len(games) / max(args.samples, 1):.0f}%)")
    print("most frequent lines:")
    for line, count in games.most_common(args.top):
        print(f"  {count:4d}x  {line[:60]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

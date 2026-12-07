#!/usr/bin/env python3
"""Generate a Polyglot opening book for BabaChess.

Two sources, one output format. Only the first is implemented; the second is
the engine policy and is deliberately left open until its margin has been
measured (see book/README.md).

  --from-pgn FILE   Games, filtered and weighted by frequency. Keeps every
                    move up to --max-ply (both colours unless
                    --drop-losing-side), drops (position, move) pairs seen in
                    fewer than --min-games games.
  --from-seeds      Seeds + engine evaluation: for every position reachable
                    from the seeds, keep the moves within --margin centipawns
                    of the best and weight them by that margin. NOT IMPLEMENTED.

Entries are written sorted by key, one per (position, move), weight scaled to
the 16-bit field. The result is validated by book/check_book.py before anyone
should ship it.

Usage:
    python3 book/make_book.py --from-pgn games.pgn --out books/book.bin --max-ply 12
    # months in parallel, then merge (SAN parsing is the bottleneck, ~3k moves/s)
    python3 book/make_book.py --from-pgn m1.pgn --counts-out m1.pkl &
    python3 book/make_book.py --from-pgn m2.pgn --counts-out m2.pkl &
    wait; python3 book/make_book.py --counts-in m1.pkl m2.pkl --out books/book.bin
"""

from __future__ import annotations

import argparse
import pickle
import struct
import sys
from collections import Counter
from pathlib import Path

import chess
import chess.polyglot
import chess.pgn

ENTRY = struct.Struct(">QHHI")
MAX_WEIGHT = 65535


def polyglot_move(board: chess.Board, move: chess.Move) -> int:
    """Encode a move the way Polyglot does: 6 bits destination, 6 bits origin,
    3 bits promotion (1=knight .. 4=queen). The format has no piece field."""
    promotion = {None: 0, chess.KNIGHT: 1, chess.BISHOP: 2,
                 chess.ROOK: 3, chess.QUEEN: 4}[move.promotion]
    return (promotion << 12) | (move.from_square << 6) | move.to_square


def game_elo(game) -> int:
    """Lowest Elo of the two players; 0 when a header is missing or not a number.

    A Lichess export always carries WhiteElo/BlackElo; a hand-made PGN may not,
    and an unknown rating is treated as "below any threshold" rather than as
    "grandmaster", so --min-elo never keeps a game it cannot vouch for.
    """
    def one(name: str) -> int:
        value = game.headers.get(name, "")
        return int(value) if value.isdigit() else 0
    return min(one("WhiteElo"), one("BlackElo"))


def from_pgn(path: str, max_ply: int, min_games: int,
             drop_losing_side: bool, min_elo: int) -> Counter:
    """Count (position key, move) occurrences over the games' opening moves.

    By default every move up to max_ply counts, both colours: a game won by
    White is no evidence that Black's moves were bad, and dropping the losing
    side empties the book of half its lines. --drop-losing-side is there for
    the experiment, not as the default.
    """
    counts: Counter = Counter()
    games = skipped = positions = 0
    with open(path, encoding="utf-8", errors="replace") as handle:
        while True:
            game = chess.pgn.read_game(handle)
            if game is None:
                break
            games += 1
            if min_elo > 0 and game_elo(game) < min_elo:
                skipped += 1
                continue
            result = game.headers.get("Result", "*")
            board = game.board()
            for ply, move in enumerate(game.mainline_moves()):
                if ply >= max_ply:
                    break
                positions += 1
                mover = board.turn
                lost = drop_losing_side and (
                    (result == "1-0" and mover == chess.BLACK) or
                    (result == "0-1" and mover == chess.WHITE))
                if not lost and board.is_legal(move):
                    counts[(chess.polyglot.zobrist_hash(board),
                            polyglot_move(board, move))] += 1
                board.push(move)
    print(f"pgn       : {games} game(s) read, {skipped} below --min-elo, "
          f"{positions} position(s)")
    return counts


def from_pgn_stream(handle, max_ply: int, drop_losing_side: bool,
                    min_elo: int) -> Counter:
    """Same policy as from_pgn, reading a stream (stdin, zstd -dc output)."""
    counts: Counter = Counter()
    games = skipped = positions = 0
    while True:
        game = chess.pgn.read_game(handle)
        if game is None:
            break
        games += 1
        if min_elo > 0 and game_elo(game) < min_elo:
            skipped += 1
            continue
        result = game.headers.get("Result", "*")
        board = game.board()
        for ply, move in enumerate(game.mainline_moves()):
            if ply >= max_ply:
                break
            positions += 1
            mover = board.turn
            lost = drop_losing_side and (
                (result == "1-0" and mover == chess.BLACK) or
                (result == "0-1" and mover == chess.WHITE))
            if not lost and board.is_legal(move):
                counts[(chess.polyglot.zobrist_hash(board),
                        polyglot_move(board, move))] += 1
            board.push(move)
    print(f"pgn       : {games} game(s) read, {skipped} below --min-elo, "
          f"{positions} position(s) (stream)")
    return counts


def shape(weights: list[int], mode: str) -> list[int]:
    """Turn raw frequencies into the 16-bit weights the engine draws from.

    freq  -- the frequency itself (the default: the book plays theory as
             often as humans do);
    flat  -- every entry weighs 1, so the draw is uniform and the book is
             maximally varied (a diagnostic setting, not a strength claim);
    sharp -- the square of the frequency, which concentrates the draw on the
             main line and makes the opening more reproducible.
    """
    if mode == "flat":
        return [1] * len(weights)
    if mode == "sharp":
        return [w * w for w in weights]
    return list(weights)


def write_book(counts: Counter, out: str, min_games: int,
               weight_mode: str = "freq") -> int:
    """Write the counts as a sorted .bin; drop entries seen fewer than
    min_games times (a single odd game is not a book line)."""
    kept = [(key, move, weight) for (key, move), weight in counts.items()
            if weight >= min_games]
    kept.sort(key=lambda item: (item[0], item[1]))
    shaped = shape([weight for _, _, weight in kept], weight_mode)
    kept = [(key, move, weight) for (key, move, _), weight
            in zip(kept, shaped)]
    scale = max((weight for _, _, weight in kept), default=1)
    factor = min(1.0, MAX_WEIGHT / scale) if scale > MAX_WEIGHT else 1.0
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    with open(out, "wb") as handle:
        for key, move, weight in kept:
            handle.write(ENTRY.pack(key, move, max(1, int(weight * factor)), 0))
    print(f"book      : {out} ({len(kept)} entries from {len(counts)} candidates)")
    return len(kept)


def merge_counts(paths: list[str]) -> Counter:
    """Add up the counters written by parallel --counts-out runs."""
    total: Counter = Counter()
    for path in paths:
        with open(path, "rb") as handle:
            part = pickle.load(handle)
        total.update(part)
        print(f"counts    : {path} ({len(part)} entries)")
    return total


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate a Polyglot opening book for BabaChess")
    parser.add_argument("--from-pgn", metavar="FILE")
    parser.add_argument("--counts-out", metavar="FILE",
                        help="write the (key, move) counts as a pickle and stop; "
                             "one run per month, then --counts-in to merge them")
    parser.add_argument("--counts-in", nargs="+", metavar="FILE",
                        help="merge these count files instead of reading a PGN")
    parser.add_argument("--from-seeds", action="store_true")
    parser.add_argument("--out", default="books/book.bin")
    parser.add_argument("--max-ply", type=int, default=12)
    parser.add_argument("--min-games", type=int, default=2)
    parser.add_argument("--margin", type=int, default=30,
                        help="centipawns, for the (unimplemented) seeds policy")
    parser.add_argument("--weight-mode", choices=["freq", "flat", "sharp"],
                        default="freq",
                        help="freq: the frequency itself (default); flat: "
                             "uniform draw; sharp: squared frequency, "
                             "concentrated on the main line")
    parser.add_argument("--min-elo", type=int, default=0, metavar="N",
                        help="skip games whose lower-rated player is under N; "
                             "a missing or non-numeric Elo counts as 0")
    parser.add_argument("--drop-losing-side", action="store_true",
                        help="also drop the moves of the side that lost the "
                             "game (experiment; off by default)")
    args = parser.parse_args()

    if args.from_seeds:
        print("error: the seeds+evaluation policy is not implemented yet.\n"
              "  It needs a measured centipawn margin and a fixed depth; see\n"
              "  book/README.md, 'Two sources, one generator interface'.",
              file=sys.stderr)
        return 2
    if args.counts_in:
        counts = merge_counts(args.counts_in)
    elif args.from_pgn:
        if args.from_pgn != "-" and not Path(args.from_pgn).is_file():
            print(f"error: {args.from_pgn} not found", file=sys.stderr)
            return 1
        if args.from_pgn == "-":
            counts = from_pgn_stream(sys.stdin, args.max_ply,
                                     args.drop_losing_side, args.min_elo)
        else:
            counts = from_pgn(args.from_pgn, args.max_ply, args.min_games,
                              args.drop_losing_side, args.min_elo)
    else:
        parser.print_usage()
        print("error: give --from-pgn FILE, - for stdin, or --counts-in FILE...",
              file=sys.stderr)
        return 2

    if args.counts_out:
        with open(args.counts_out, "wb") as handle:
            pickle.dump(counts, handle)
        print(f"counts    : {args.counts_out} ({len(counts)} (key, move) pairs)")
        return 0

    if not counts:
        print("error: no move was kept -- check the PGN and --max-ply",
              file=sys.stderr)
        return 1
    entries = write_book(counts, args.out, args.min_games,
                         args.weight_mode)
    print("next      : python3 book/check_book.py", args.out)
    return 0 if entries else 1


if __name__ == "__main__":
    sys.exit(main())

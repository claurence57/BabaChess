#!/usr/bin/env python3
"""Build a book from the engine's own judgement instead of human frequency.

Policy, breadth-first from the seeds:

  1. for a position, ask the engine for its K best moves at depth D
     (``MultiPV``, so one search gives K exact scores, not K searches);
  2. keep the moves within M centipawns of the best one;
  3. weight each kept move by how close it is (best = M + 1, at the edge = 1),
     so the engine's preference survives in the weighted draw;
  4. recurse on every kept move until ``--until-ply``.

The result is a book that reflects this engine's evaluation, not the popularity
of a move among humans: a line nobody plays but that BabaChess scores as best
still enters, and a popular line it dislikes does not.

Usage:
    python3 book/make_seeds.py --engine bin/babachess --out books/seeds.bin \\
        --seeds book/seeds.epd --depth 12 --margin 30 --multipv 5 --until-ply 8
"""
import argparse
import subprocess
import time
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

from booklib import ENTRY, check_structure, load_seeds, read_entries


class Engine:
    """One UCI process, kept alive for the whole build."""

    def __init__(self, path: str, multipv: int) -> None:
        self.proc = subprocess.Popen(
            [path], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            text=True, bufsize=1)
        self.multipv = multipv
        self._send("uci")
        self._wait_for("uciok")
        self._send("setoption name OwnBook value false")
        self._send(f"setoption name MultiPV value {multipv}")
        self._send("setoption name Hash value 64")
        self._send("isready")
        self._wait_for("readyok")

    def _send(self, line: str) -> None:
        self.proc.stdin.write(line + "\n")
        self.proc.stdin.flush()

    def _wait_for(self, token: str) -> None:
        while True:
            line = self.proc.stdout.readline()
            if not line:
                raise RuntimeError(f"engine died waiting for {token}")
            if line.startswith(token):
                return

    def scores(self, board: chess.Board, depth: int, timeout: float = 60.0):
        """(best score, {uci move: score}) of the DEEPEST completed depth.

        The engine prints a MultiPV block per iteration, and the score of
        multipv 1 at depth 1 is not comparable with depth D: taking the first
        block seen, or mixing blocks across depths, silently scores every move
        against the wrong reference (a depth-1 "best" of +62 rejected every
        depth-8 move). The dictionary is therefore rebuilt whenever the depth
        changes, and what survives is the last complete iteration.
        """
        self._send("position fen " + board.fen())
        self._send(f"go depth {depth}")
        best: dict[str, int] = {}
        current: int | None = None
        deadline = time.monotonic() + timeout
        while True:
            if time.monotonic() > deadline:
                # A search that overruns is reported and skipped rather than
                # stalling the build silently (it did: one position held the
                # engine at 100% for twenty minutes).
                self._send("stop")
                raise TimeoutError(board.fen())
            line = self.proc.stdout.readline()
            if not line:
                raise RuntimeError("engine died during the search")
            if line.startswith("bestmove"):
                return best.get(".best", 0), {
                    k: v for k, v in best.items() if k != ".best"}
            if not line.startswith("info") or "multipv" not in line:
                continue
            fields = line.split()
            try:
                this_depth = int(fields[fields.index("depth") + 1])
                rank = int(fields[fields.index("multipv") + 1])
                move = fields[fields.index("pv") + 1]
            except (ValueError, IndexError):
                continue
            if this_depth != current:
                current = this_depth
                best = {}
            if "mate" in fields:
                value = 30_000 - 100 * int(fields[fields.index("mate") + 1])
            else:
                value = int(fields[fields.index("cp") + 1])
            if rank == 1:
                best[".best"] = value
            if rank <= self.multipv:
                best[move] = value

    def close(self) -> None:
        try:
            self._send("quit")
            self.proc.wait(timeout=5)
        except Exception:
            self.proc.kill()


def polyglot_move(board: chess.Board, move: chess.Move) -> int:
    promotion = {None: 0, chess.KNIGHT: 1, chess.BISHOP: 2,
                 chess.ROOK: 3, chess.QUEEN: 4}[move.promotion]
    return (promotion << 12) | (move.from_square << 6) | move.to_square


def build(engine: Engine, seeds: list[chess.Board], depth: int, margin: int,
          until_ply: int, search_timeout: float = 60.0) -> dict:
    """Entries keyed by (polyglot key, raw move), value = weight."""
    entries: dict[tuple[int, int], int] = {}
    frontier = [(board, 0) for board in seeds]
    seen: set[str] = set()
    visited = 0

    while frontier:
        board, ply = frontier.pop(0)
        if ply >= until_ply:
            continue
        fen = board.fen()
        if fen in seen:
            continue
        seen.add(fen)
        visited += 1
        if visited % 25 == 0:
            print(f"  ... {visited} positions, ply {ply}, "
                  f"frontier {len(frontier)}", file=sys.stderr)

        try:
            ref, scored = engine.scores(board, depth, search_timeout)
        except TimeoutError as exc:
            print(f"  !! search timed out, skipped: {exc}", file=sys.stderr)
            continue
        if not scored:
            continue
        key = chess.polyglot.zobrist_hash(board)

        for uci, value in scored.items():
            if ref - value > margin:
                continue
            try:
                move = chess.Move.from_uci(uci)
            except ValueError:
                continue
            if move not in board.legal_moves:
                continue
            # Closer to the engine's best move = more weight; the edge of the
            # window keeps 1, so a kept move is never crowded out entirely.
            weight = max(1, margin + 1 - (ref - value))
            entries[(key, polyglot_move(board, move))] = weight
            child = board.copy()
            child.push(move)
            frontier.append((child, ply + 1))

    print(f"positions : {visited} searched at depth {depth}", file=sys.stderr)
    return entries


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Build a Polyglot book from the engine's evaluation")
    parser.add_argument("--engine", required=True, metavar="PATH")
    parser.add_argument("--out", required=True, metavar="FILE")
    parser.add_argument("--seeds", metavar="FILE",
                        default=str(Path(__file__).resolve().parent
                                    / "seeds.epd"))
    parser.add_argument("--depth", type=int, default=12)
    parser.add_argument("--margin", type=int, default=30,
                        help="keep moves within this many centipawns of the best")
    parser.add_argument("--multipv", type=int, default=5)
    parser.add_argument("--until-ply", type=int, default=8)
    parser.add_argument("--search-timeout", type=float, default=60.0,
                        metavar="SECONDS",
                        help="skip a position whose search overruns (a quiet "
                             "position can explode at a fixed depth)")
    parser.add_argument("--min-games", type=int, default=0,
                        help="drop entries whose weight is below N")
    args = parser.parse_args()

    seeds = load_seeds(args.seeds)
    engine = Engine(args.engine, args.multipv)
    try:
        entries = build(engine, seeds, args.depth, args.margin,
                        args.until_ply, args.search_timeout)
    finally:
        engine.close()

    kept = {(k, m): w for (k, m), w in entries.items() if w >= args.min_games}
    print(f"entries   : {len(kept)} (from {len(entries)})", file=sys.stderr)

    rows = [(key, move, weight) for (key, move), weight in kept.items()]
    rows.sort(key=lambda item: (item[0], item[1]))
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    with open(args.out, "wb") as handle:
        for key, move, weight in rows:
            handle.write(ENTRY.pack(key, move, weight, 0))

    report = check_structure(read_entries(args.out))
    if not report.ok:
        print(f"{args.out}: generated book is structurally invalid",
              file=sys.stderr)
        return 1
    print(f"written   : {args.out} ({report.entries} entries, "
          f"{Path(args.out).stat().st_size} bytes)", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

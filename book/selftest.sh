#!/usr/bin/env bash
#
# Round-trip test of the opening-book tooling: generate a book from a handful
# of games, validate it, and require that the expected opening move is in it.
#
# It is deliberately tiny and hermetic -- no network, no engine, no book from
# the repository -- so CI can run it on every push.
#
# Usage: book/selftest.sh [python]
set -euo pipefail

PYTHON="${1:-python3}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/games.pgn" <<'PGN'
[Event "book selftest 1"]
[Result "1-0"]

1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 1-0

[Event "book selftest 2"]
[Result "1-0"]

1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 1-0

[Event "book selftest 3"]
[Result "1-0"]

1. e4 c5 2. Nf3 d6 3. d4 cxd4 1-0
PGN

cat > "$TMP/seeds.epd" <<'EPD'
rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1
EPD

echo "== generate =="
"$PYTHON" book/make_book.py --from-pgn "$TMP/games.pgn" --out "$TMP/book.bin" \
  --max-ply 6 --min-games 1

echo "== validate =="
"$PYTHON" book/check_book.py "$TMP/book.bin" --seeds "$TMP/seeds.epd" --max-plies 6

echo "== contents =="
"$PYTHON" - "$TMP/book.bin" <<'PY'
import sys
import chess, chess.polyglot

path = sys.argv[1]
board = chess.Board()
with chess.polyglot.open_reader(path) as reader:
    entries = list(reader.find_all(board))
moves = {entry.move.uci() for entry in entries}
if "e2e4" not in moves:
    sys.exit(f"startpos book moves {sorted(moves)} do not contain e2e4")
print(f"startpos: {len(entries)} book move(s) {sorted(moves)}")

# The e4-e5 branch must be there too, which proves the walk and the writer
# agree on the Polyglot key beyond the first move.
board.push(chess.Move.from_uci("e2e4"))
with chess.polyglot.open_reader(path) as reader:
    replies = {entry.move.uci() for entry in reader.find_all(board)}
if "e7e5" not in replies:
    sys.exit(f"after 1.e4 the book offers {sorted(replies)}, expected e7e5")
print(f"after 1.e4: {sorted(replies)}")
PY

echo "book selftest OK"

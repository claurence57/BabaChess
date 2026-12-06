# `book/` — the opening book sub-project

A Polyglot `.bin` opening book for BabaChess, and the tooling that keeps it
honest. This is a **data and tooling** sub-project: nothing here is part of the
engine build, nothing here is on the search's hot path. The engine reads the
result through `BBChess.Polyglot`, which already revalidates every move it
takes from a book.

## Why a sub-project inside the engine repository

The book is a *derivative of the engine*: its quality depends on BabaChess's
evaluation at the commit that produced it. Keeping it here answers "which engine
made this book?" with a commit hash instead of a free-text field, and it lets
the engine itself be the final judge of what the book contains.

## Layout

| File | Role |
|---|---|
| `seeds.epd` | the book's roots. A book generated from games starts at the initial position; the 65 mid-opening positions in `openings/openings.epd` are *match* starting points, not book roots, and walking them finds almost nothing |
| `booklib.py` | shared: parse the file, walk it, check structure and legality |
| `make_book.py` | generator (PGN source implemented; seeds+eval source pending) |
| `check_book.py` | validator: structure, then legality of every reachable move |
| `report.py` | depth/branching/diversity report — for measurement, not Elo |
| `selftest.sh` | hermetic round-trip (generate → validate → known moves), run by CI |

## The format, in one paragraph

A Polyglot book is a flat file of 16-byte, big-endian records:
`key` (uint64, the Polyglot Zobrist hash of the position), `move` (uint16:
6 bits destination, 6 bits origin, 3 bits promotion, 3 bits moving piece),
`weight` (uint16) and `learn` (uint32, unused by the engine). Entries are sorted
by key; several entries may share a key, one per book move, and `Probe` picks
one with probability proportional to the weight.

## Rules the tooling enforces

1. **Structure**: size a multiple of 16, keys non-decreasing, move fields inside
   their bit widths.
2. **Legality** — the one defect that breaks an engine silently: for every
   position reachable from a seed, each entry's move must be legal there, and
   its encoded piece must be the piece that actually stands on the origin
   square. A book that fails this is refused.
3. **Depth**: the engine stops probing after `Book_Max_Ply` (16) plies; the
   report shows how much of the book is actually reachable and how deep.

## Commands

```bash
make book                             # generate books/book.bin
make book-check                       # validate it (structure + legality)
make book-report                      # depth, branching, diversity

# or directly
python3 book/check_book.py books/book.bin --seeds book/seeds.epd
python3 book/make_book.py --from-pgn games.pgn --out books/book.bin --max-ply 12
python3 book/report.py books/book.bin --seeds book/seeds.epd --samples 200
```

Requires `python-chess` (the project venv: `~/.venvs/chess`).

## Two sources, one generator interface

- **PGN** (`--from-pgn`) — implemented, with `--min-elo N` keeping only games
  whose *lower*-rated player reaches N (a missing or non-numeric header counts
  as 0, so an unknown rating never passes a threshold), and `-` reading a
  stream (`zstd -dc dump.pgn.zst | make_book.py --from-pgn - …`) for a full
  Lichess monthly dump. Keeps every move up to `--max-ply`
  (both colours: a game won by White is no evidence that Black's moves were
  bad, and dropping the losing side empties half the book), weights by
  frequency and drops `(position, move)` pairs seen in fewer than
  `--min-games` games. `--drop-losing-side` is an opt-in experiment, not the
  default. This is the "human openings" policy: sound, but it inherits the
  style of whoever played the games.
- **Seeds + evaluation** (`--from-seeds`) — **not implemented yet**. The
  intended policy: for every position reached from `seeds.epd`, evaluate the
  candidate moves at a fixed depth and keep those within a centipawn margin of
  the best, weighted by that margin. This is the "engine policy": it cannot
  encode a line the engine itself believes is bad, and it is the one to prefer
  once the margin and depth have been measured.

The choice between them is a measurement decision, not a taste decision: the
report gives diversity, and the honest test of a book is a diversity plus
soundness check, never an Elo claim — SPRT neutralises the book on both sides.

## Licensing

A book generated from our own games or from our own analysis is ours (GPL-3.0+,
like the engine). The CC0 Lichess book fetched by `scripts/fetch_book.sh` can
stay as a comparison baseline; if it is ever shipped, `NOTICE.md` keeps its
attribution. Never feed the generator a PGN set whose licence forbids
redistribution.

## Provenance of the current book

Built from the **Lichess Elite Database** (https://database.nikonoel.fr), a
CC0-derived selection of Lichess games (2500+ against 2300+, no bullet):

```bash
# one month at a time; SAN parsing is the bottleneck (~3k moves/s), so the
# months are counted in parallel and then merged
python3 book/make_book.py --from-pgn m-2025-09.pgn --max-ply 12 --counts-out c-09.pkl &
python3 book/make_book.py --from-pgn m-2025-10.pgn --max-ply 12 --counts-out c-10.pkl &
python3 book/make_book.py --from-pgn m-2025-11.pgn --max-ply 12 --counts-out c-11.pkl &
wait
python3 book/make_book.py --counts-in c-*.pkl --min-games 3 --out books/book.bin
make book-check && make book-report
```

Measured on 2025-09/10/11 (733,363 candidate (position, move) pairs):

| | |
|---|---|
| entries | 173,397 (98,030 keys, 2.6 MiB) |
| weights | 1 .. 65535 |
| reachable from the start position | 169,179 distinct entries (**97.6 %**) |
| walk | 486,518 positions, no illegal move, depth 0..16 |
| diversity | 93 % (278 distinct lines over 300 sampled games) |
| top lines | Ruy Lopez, French, Sicilian, Caro-Kann, QGD |

The 2.4 % unreachable entries are positions that only occur past
`Book_Max_Ply = 16`, so the engine never asks for them.

## Status

Scaffolding, generator (PGN + parallel counting), validator and report are in
place; the seeds+evaluation generator is the next step. `books/book.bin` is a
generated artifact: it is **not** committed (see `.gitignore`), and the release
workflow embeds it in the archives.

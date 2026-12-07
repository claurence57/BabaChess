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
| `prune_book.py` | keep only the entries the book itself can reach (see "orphans") |
| `make_seeds.py` | the engine-policy generator: MultiPV at depth D, keep moves within M |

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
- **Seeds + evaluation** (`make_seeds.py`, the book that ships) — implemented.
  For every position reached from `seeds.epd` (the initial position by default)
  it asks the engine for its K best moves at a fixed depth through `MultiPV`,
  keeps those within a centipawn margin of the best and weights them by how
  close they are. This is the "engine policy": it cannot encode a line the
  engine itself believes is bad. Parameters and their calibration below.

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

Built from **twelve months** of the **Lichess Elite Database**
(https://database.nikonoel.fr), a CC0-derived selection of Lichess games
(2500+ against 2300+, no bullet), filtered again at **both players >= 2500**:

```bash
# one month per process: SAN parsing is the bottleneck (~3k moves/s), so the
# months are counted in parallel and merged afterwards
for m in 2024-12 ... 2025-11; do
  python3 book/make_book.py --from-pgn m-$m.pgn --max-ply 12 --min-elo 2500 \
    --counts-out c-$m.pkl &
done; wait
python3 book/make_book.py --counts-in c-*.pkl --min-games 3 --out books/book.bin
make book-check && make book-report
```

Measured on the twelve months (2024-12 .. 2025-11):

| | |
|---|---|
| games read | 3,439,091 |
| dropped below `--min-elo 2500` | 1,623,248 (47 % kept) |
| positions counted | 21,758,780 |
| entries | 282,579 (156,473 keys, 4.3 MiB) |
| weights | 1 .. 65535 |
| reachable from the start position | 276,333 distinct entries (**97.8 %**) |
| walk | 800,389 positions, no illegal move, depth 0..16 |
| branching | 1.63 book moves per position |
| diversity | 96 % (191 distinct lines over 200 sampled games; 94 %/282 over 300) |
| top line | Ruy Lopez, Berlin (…f6e4, f1e1, e4d6, f3e5, f8e7) |
| also frequent | Grünfeld/QGD, Ruy Lopez Closed, Najdorf |

The 2.2 % unreachable entries are orphans (see below), not depth misses: a
walk that records the **first** ply at which each entry becomes reachable puts
every one of the 276,333 reachable entries at ply 11 or earlier (20 at ply 0,
352 at ply 1, … 61,094 at ply 11, and nothing beyond). The book is a tree of
depth 11 by construction (`--max-ply 12`), so the engine's probe horizon of 16
plies costs nothing: it only ever finds transpositions of positions the book
already offers, and generating at `--max-ply 16` would add deeper theory rather
than repair a gap.

The `.bin` is generated, not committed (see `.gitignore`): it is an artifact.
What is committed is the **Ada table** built from it
(`src/bbchess-embedded_book.ads`), because the build must work without any
`.bin`; `scripts/gen_embedded_book.py` regenerates that unit from a `.bin` and
`--verify-unit` checks the committed table against the digest its header
declares. The recipe above is what makes the artifact reproducible: same
months, same filter, same commit of the generator.

## Which book ships

**The engine book.** Release archives carry `books/book.bin` generated by
`make book-engine`, from the tagged binary itself: same engine, same
parameters, same file, with no third-party data. Cost is the trade-off --
about 80 minutes of engine time per release, which is why the workflow gives
that job its own timeout.

The human book stays available (`make book BOOK_ARGS="--from-pgn …"`) for a
user who prefers opening variety, and `scripts/fetch_book.sh` still fetches a
ready-made CC0 one; neither is shipped.

## Two books, two philosophies

The **frequency** book above answers "what do strong humans play". The
**engine-policy** book (``make_seeds.py``) answers "what does BabaChess
consider good": for each position it asks the engine for its K best moves at
depth D (one `MultiPV` search, not K searches), keeps those within M
centipawns of the best, weights them by how close they are, and recurses. A
line nobody plays can enter; a popular line the engine dislikes does not.

Calibration on the initial position (depth 10, MultiPV 6, four plies):

| margin | positions | entries | branching |
|---|---|---|---|
| 15 cp | 11 | 20 | 1.8 |
| 30 cp | 134 | 559 | 3.4 |

Branching is exponential in the window: at 30 cp the tree reaches ~18 000
positions by ply 8 and ~200 000 by ply 10, which is hours of search for a book
the search would leave anyway. At 20 cp and ten plies the build is minutes.

```bash
python3 book/make_seeds.py --engine ./bin/babachess --out books/engine-book.bin \
  --seeds book/seeds.epd --depth 11 --margin 20 --multipv 6 --until-ply 10
```

### The engine book, built and measured

The settings above (margin 20, depth 9, eight plies) against the initial
position produced, in 77 minutes:

| | human book (12 months) | engine book |
|---|---|---|
| entries | 282,579 | 22,688 |
| size | 4.3 MiB | 354 KiB |
| depth covered | plies 0-11 | plies 0-8 |
| moves per distinct position | 1.81 | **3.62** |
| diversity (200 sampled games) | 96 % | 80 % |
| reachable from the start | 97.8 % | **100 %** |
| top line | Ruy Lopez Berlin | 1.e4 d5 2.exd5 e6 3.Bb5+ c6 4.dxc6 bxc6 |

The engine book is thirteen times smaller and yet **wider per position**: a
20 cp window admits several moves at one node (3.62 against 1.81), because the
engine's top choices are close together. What it loses is depth -- eight plies
against eleven -- and that is why its sampled games are less varied.

Note which branching figure is quoted: `report.py` prints two. "Per walk
position" (1.19 here) is diluted by transpositions and by the deepest level,
where the book has almost nothing left; "per distinct position" is what the
weighted draw actually chooses between. Quoting the first alone reads as "the
book is narrow", which is false.

The book is also *complete by construction*: every entry is reachable, because
the generator wrote exactly the tree it walked.

Neither is "the" book. The human one carries the diversity a match needs and
covers twice the plies; the engine one plays only what BabaChess believes and
costs 354 KiB. Which one ships is a decision about what the book is for:
opening variety (human) or a reproducible, engine-consistent opening
(engine).

## Orphans

A book generated with `--min-games` can keep an entry whose position the book
itself cannot reach: the prefix move of that line was pruned, so the deeper
entry is dead weight the engine can never play. `prune_book.py` walks from the
seeds, exactly like the engine, and rewrites the file with only what is
reachable. On the twelve-month book it reports 6 246 orphans (2.2 %), so the
threshold cut a prefix somewhere; the number is a quality signal, not just a
size one.

```bash
python3 book/prune_book.py books/book.bin --dry-run   # report only
python3 book/prune_book.py books/book.bin --out books/book.pruned.bin
```

## Status

Complete: both generators (human games with parallel counting, and the engine
policy that produces the shipped book), the pruner, the validator, the report,
the hermetic round-trip in CI, and the embedding step that compiles the book
into the executable.

`books/book.bin` is a generated artifact and is **not** committed (see
`.gitignore`); `src/bbchess-embedded_book.ads` **is** committed, because the
build must not depend on a `.bin`. The release workflow regenerates the book
from the tagged binary, embeds it, and ships the `.bin` in each archive and as a
separate asset.

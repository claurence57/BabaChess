# Tools and tests: keeping the engine honest

A patch can be fast, elegant and wrong. This document describes the instruments
that decide its fate — `--selftest` (correctness), perft (the rules of the game),
`--bench` (machine cost), SPRT (real strength) — the order in which they run, and
the rules that keep you from telling yourself stories.

Nothing here measures "elegance": each instrument answers one precise question
and says nothing about the others. A perfect perft does not prove the evaluation
is good; an excellent evaluation does not make up for a broken move generator.

## The principle: correctness first, decisions after

The order of evaluation is fixed. A change never skips step 1, and no strength
conclusion is ever drawn from a short match.

1. **Correctness**: `--selftest` must pass and the perft counts must **never**
   change. No exception.
2. **Cost**: `--bench` and the diagnostic bench check that the patch does not
   trade a strength regression for a higher node count.
3. **Strength**: `scripts/sprt.sh` is the only judge of a playing improvement.

```mermaid
flowchart TD
    Change["Change to movegen / search / eval"] --> Build["gprbuild -P babachess.gpr -XMode=release"]
    Build --> Self["./bin/babachess --selftest"]
    Self -->|failure| Revert["Revert the patch"]
    Self -->|"green: perft unchanged, symmetry OK"| Bench["--bench 9 and diag_bench.py score"]
    Bench -->|objective regression in nodes / time| Revert
    Bench -->|"neutral or gain"| SPRT["scripts/sprt.sh 1+0.1 0 5 300 7 OLD NEW"]
    SPRT -->|PASS| Commit["Commit accepted"]
    SPRT -->|FAIL| Revert
    SPRT -->|INCONCLUSIVE| More["More games or wider bounds"] --> SPRT
```

The automatic gate exists too: `.github/workflows/ci.yml` runs, on every push,
`check_docs.py` (FR/EN parity, links), `check_style.py` (100 columns, tabs,
trailing blanks), the `debug` build with `-cargs:ada -gnatwe` (a warning is a
failure), then `release`, `portable` and `checked` with `--selftest`; a second
job cross-builds for `aarch64` and replays `--selftest` under
`qemu-aarch64-static`. `make check` reproduces the local part of those gates in
one command.

## `--selftest`: the internal suite

```bash
./bin/babachess --selftest    # exit 0 if everything passes, non-zero otherwise
```

The mode returns before the automatic loading of services orchestrated by
`babachess.adb`: it opens neither the default book nor tablebases (an explicit
`--book` / `--syzygy` option, read earlier, would however open the requested
file). `BBChess.Self_Tests.Run` (`bbchess-self_tests.adb`) calls the child
packages in a fixed order, and **`BBChess.Test_Harness`** counts every check.

```mermaid
flowchart TD
    Run["Self_Tests.Run"] --> Proto["Protocol.Self_Tests<br/>go / setoption parsers<br/>and captured dispatch"]
    Run --> Board["Self_Tests.Board<br/>board coherence<br/>attacks, Between/Line"]
    Run --> Pos["Self_Tests.Position<br/>make/unmake, perft<br/>Zobrist, FEN, packed moves"]
    Run --> Eval["Self_Tests.Eval<br/>Static = 0, mirror<br/>Breakdown, bounds"]
    Run --> Search["Self_Tests.Search<br/>legal Best_Move, MultiPV<br/>clock, repetition"]
    Run --> Tables["Self_Tests.Tables<br/>SEE, Polyglot, TT, Syzygy"]
    Run --> Smp["Self_Tests.Smp<br/>search after Lazy SMP"]
    Run --> Text["Self_Tests.Text<br/>line buffer, hex<br/>-TN / --threads"]
    Proto --> Harness["Test_Harness<br/>Passed / Failed"]
    Board --> Harness
    Pos --> Harness
    Eval --> Harness
    Search --> Harness
    Tables --> Harness
    Smp --> Harness
    Text --> Harness
    Harness --> Exit["332 checks passed, 0 failed<br/>exit 0, otherwise exit 1"]
```

### What the suite covers

- **Primitives and board**: bit 0 = a1, bit 63 = h8, `Popcount`, leaper tables
  (knight, king, pawns), `Between`/`Line`, attack counts for the sliders;
  coherence of the 18 pieces after `Put_Piece`, `Remove_Piece` and `Move_Piece`,
  and rejection of faulty preconditions (occupied square, wrong piece, identical
  squares, out-of-range en passant square, `Lowest_Bit (0)`).
- **Position and movegen**: 20 legal moves at the start; a 1.e4 round trip with
  restoration of the occupancy, the side to move and the en passant square;
  **perft 1 to 5** from the initial position (20, 400, 8 902, 197 281, 4 865 609)
  and perft 1 to 3 on three reference positions (castling: 48/2 039/97 862;
  en passant: 14/191/2 812; promotion: 44/1 486); event-based castling rights (a
  king that leaves e8 and returns loses both rights, a rook removes only its
  own).
- **Incremental invariants** (property test): a random walk of legal moves
  checks, at every node, that the maintained Zobrist key equals `Hash.Compute`
  and that the incremental material + PST equals `Compute_Material`, then that
  `Unmake_Move` restores the previous state exactly.
- **Packed moves**: `Unpack_Move (Pack_Move (M)) = M` over all moves.
- **Check detection** (property test): over 400 random 60-ply games, the fast
  `Gives_Check` predicate must return the same verdict as the make/unmake +
  `King_In_Check` oracle, on **every** move of every position visited
  (≈ 730 000 moves at the last measurement). A single disagreement fails the test.
- **FEN validation**: a FEN leaving the side not to move in check, or without a
  king per side, is **rejected** (`Constraint_Error`); a valid FEN round-trips
  unchanged, including a promotion and a valid en passant square (a square on the
  wrong rank, with an incoherent piece or without a pawn to capture, is refused).
- **Evaluation**: `Static` at the start is 0, the mirror of a position gives
  `-Static`, `Breakdown` adds back up to `Static`, and out-of-range or unknown
  parameters are handled silently.
- **Search**: `Best_Move` at depth 3 returns a legal move; MultiPV returns a legal
  line; with a clock (soft and hard limits) or a node cap the move stays legal;
  the fifty-move clock (99) survives `Unmake_Move`; a position already seen twice
  yields a legal move, then `Reset_Search` clears the history; a single-threaded
  search after a Lazy SMP episode still returns a legal move.
- **SEE**: seven positions — capture of an undefended rook (+500), equal
  exchange (0), knight for a pawn (−220), pinned defender ignored (+900), en
  passant capture (+100), x-ray defence making `Kxd5` illegal (+100), and the same
  position with `Kxd5` legal (−800).
- **Tables**: Polyglot key compared with five reference FENs (start, castling, en
  passant capturable or not, middlegame); hardened file book (missing, empty,
  truncated, invalid size: rejected with a precise status, no crash, no illegal
  move); compiled book non-empty, sorted by key, twenty legal draws and **more
  than one distinct move** (an unseeded generator would replay the same one);
  `Store`/`Probe` round trip of the transposition table; a failed DTZ probe
  leaves no move behind.
- **Protocol layer** (`BBChess.Protocol.Self_Tests`): pure parsers for `go`,
  `setoption`, `level`, `time`, `-TN`/`--threads` (valid, malformed, absent
  values) and captured dispatch (`uci` and its 15 option lines, `isready`,
  `position startpos|fen|moves`, rejected FEN, `d`, overlong line, empty line,
  bare move, `quit`). None of them starts a search.

### The tally

Every false check is reported (`FAILED: ...`) without interrupting the suite; the
final tally prints `N checks passed, M failed`, and **a single failure sets the
exit code** to non-zero, so CI really fails. Otherwise the output ends with
`all self tests OK`.

| Build | Checks | Why |
|---|---|---|
| `release`, `portable` | 332 | contracts are compiled out of the binary |
| `checked`, `debug` | 345 | assertions and preconditions active: 13 more checks |

The total is a **contract**: adding a check obliges you to update `README`, this
document and `AGENTS.md`. Counting them by hand is pointless — just run
`--selftest` in both modes.

## Perft: the correctness oracle

### What it is

**Perft** (from *performance test*) answers one question, and everything else
depends on it:

> From this position, how many **legal move sequences** exist exactly, over `d`
> plies?

It is a plain tree count: expand every legal position down to depth `d`, with no
pruning, no evaluation, no transposition table, and count the **leaves**. There
is no intelligence in it — which is precisely what makes it an oracle: the right
answer is an integer, independent of hardware, speed and programming style.

`BBChess.Perft.Nodes` is that recursion: `Generate_Legal_Moves`, `Make_Move`, the
recursive call, `Unmake_Move`. Twenty lines, no heuristic.

### An example you can count by hand

A minimal position, two lonely kings, White to move:

```text
8/8/8/8/8/8/8/K6k w - - 0 1
```

The white king on a1 has three squares (a2, b1, b2); the black king on h1 is
never within reach. So `perft(1) = 3`. At every ply, the same arithmetic:

```text
depth 0        a1                          1 node
depth 1        Ka2  Kb1  Kb2               3
depth 2        3 × 3 = 9 positions         9 leaves
depth 3        3 × 9 = 27 positions       54 leaves
depth 4        ...                       324 leaves
```

Verified by the engine: `--perft "8/8/8/8/8/8/8/K6k w - - 0 1" 4` answers `324`.
The recurrence is the one you read in the code:

```text
perft (position, 0) = 1
perft (position, d) = sum over every legal move m of perft (position after m, d−1)
```

On the initial position the same recurrence gives the reference series
20 → 400 → 8 902 → 197 281 → 4 865 609 → 119 060 324. The ratio between two
consecutive depths — the **effective branching factor** — is ≈ 24.6 at depth 5:
that is the number which explains why the search has to prune.

### What a broken perft tells you

A perft that changes after a patch is **never** an improvement: it is a rules
regression. The depth at which the count diverges points at the culprit.

| Symptom | Most likely cause |
|---|---|
| `d1` wrong from the start | move generation, attack tables, bit orientation |
| `d1` right, `d2` wrong | `Make_Move`/`Unmake_Move`: incremental state, side, en passant square |
| mismatch on the castling position | castling rights, king path, rook crossing |
| mismatch on the en passant position | en passant capture, discovered check, pins |
| mismatch on the promotion position | promotions, discovered check after promotion |
| mismatch as soon as a FEN is loaded | board loading (`BBChess.Fen`), not the movegen |

To locate a divergence, the technique is **divide**: compare the per-move
subtotals at the root (the first move whose subtree differs contains the bug),
then descend into that subtree by replaying the move. The engine has no `divide`
output: reconstruct it with `--perft` on the child FEN (or with another engine's
`go perft`), one depth at a time.

### The reference suite

Six positions cover the delicate rules. `scripts/perft_suite.sh` compares the
engine against these exact values, which must **never** change.

| Position | d1 | d2 | d3 | d4 | d5 | d6 |
|---|---|---|---|---|---|---|
| Start | 20 | 400 | 8 902 | 197 281 | 4 865 609 | 119 060 324 |
| Kiwipete (castling) | 48 | 2 039 | 97 862 | 4 085 603 | 193 690 690 | 8 031 647 685 |
| No. 3 (endgame, ep) | 14 | 191 | 2 812 | 43 238 | 674 624 | 11 030 083 |
| No. 4 (black promotions) | 6 | 264 | 9 467 | 422 333 | 15 833 292 | — |
| No. 5 (promotions, discovery) | 44 | 1 486 | 62 379 | 2 103 487 | 89 941 194 | — |
| No. 6 (quiet middlegame) | 46 | 2 079 | 89 890 | 3 894 594 | 164 075 551 | — |

The counts are **64-bit** (`Perft.Count_Type`): Kiwipete at depth 6 (8.03
billion) stays exact, and costs a few minutes. Measured orders of magnitude here,
`release`: Kiwipete `d5` (193.7 M nodes) ≈ 4 s; start `d6` (119 M) ≈ 2.5 s;
Kiwipete `d6` ≈ 3 min.

### Where perft runs

```bash
# a single count, launching nothing else
./bin/babachess --perft "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1" 4

# the full suite against the reference values
scripts/perft_suite.sh                 # up to d5
scripts/perft_suite.sh --deep          # up to d6 (Kiwipete: 8.03 G)

# and, on every --selftest, the short form (start 1-5, three positions 1-3)
./bin/babachess --selftest
```

Three levels, then: the everyday `--selftest` (a few seconds), the reference
suite before any commit that touches the movegen, and `--deep` when you seriously
doubt the generator.

### The historical value of perft

The engine was validated against **two** oracles, not one: the known values from
the Chess Programming Wiki, and AdaChess's **mailbox** engine, removed from the
repository at the fork. Comparing two independently written generators over
thousands of randomly drawn positions catches the errors that frozen constants
let through (a bug symmetric between the two sides, for instance, can keep the
total right while spoiling play).

### What perft does not see

Perft says nothing about evaluation, move ordering, the transposition table, time
management, or the three rules that are not moves: draw by repetition, the
fifty-move rule, insufficient material. Nor does it see a slow engine. A green
perft is a **necessary condition**, never proof of quality — hence the other
instruments.

## `--bench`: reproducible machine cost

```bash
./bin/babachess --bench       # depth 8 by default
./bin/babachess --bench 9     # 8 fixed positions, nodes / time / knps
```

`Run_Bench` (`babachess.adb`) loads eight frozen FENs, searches them at a fixed
depth with a reset TT (`Reset_Search`, `Reset_Nodes`) and reports nodes, time and
knps. At a fixed depth the search is deterministic: two binaries compare exactly,
and an unchanged tree is recognised to the node.

Reference values of the current tree, `release`: **467 051** nodes at
`--bench 9`, **1 809 934** at `--bench 12`, **4 767 382** at `--bench 14`. A
refactor that moves those numbers is not a refactor: it changes play.

The `portable` build produces the **same tree** (same move sequence, same nodes)
about 25% slower. Both modes share `obj/`: after switching mode, `rm -rf obj`
before comparing, or stale objects can skip the checks you changed.

## Evaluation modes: `--eval-fens`, `--params`, `--dump-params`

These three modes are for tuning and do not open a playing engine:

- `--dump-params` prints `Name Value`, one line per scalar parameter (the `P_*`
  of the evaluation and the `S_*` of the search).
- `--eval-fens <file>` reads a FEN per line (or `FEN;result`) and prints the
  static evaluation **white-positive**, one integer per line. An invalid FEN
  prints `0`.
- `--params <file>` loads a parameter set before **every** mode; the file is read
  by both the evaluation and the search.

They are the only way to modify the evaluation without a rebuild, which the
tuning exploits heavily.

## `--threads`: Lazy SMP

```bash
./bin/babachess --threads 4 --bench 9
```

`--threads N` sets the number of search tasks (1 to 16), also adjustable via UCI
(`setoption name Threads value N`). The transposition table is shared, killers,
history and counters are per thread, the stop flag is atomic. To measure, keep
the time budget identical: SMP increases CPU usage, not the move time.
`--selftest` and `--bench` do not depend on it: they search single-threaded.

## SPRT: the decision tool

A fixed-size A/B of 20 to 60 games gives contradictory gaps (±65-80 Elo): it can
settle nothing. The script replaces that with a sequential test (Wald) driven by
`cutechess-cli -sprt`.

```bash
scripts/sprt.sh [tc] [elo0] [elo1] [max_games] [seed] [old] [new]
# defaults:           1+0.1  0     5     2000        7     ~/bin/adachess_bb  bin/babachess
```

Hypotheses: **H0**, NEW does not exceed OLD by `elo0` (→ FAIL); **H1**, NEW
exceeds OLD by at least `elo1` (→ PASS). After each game the LLR is compared to
the bounds `ln((1-β)/α)` and `ln(β/(1-α))`; with α = β = 0.05 they are ±2.944.
Verdicts and exit codes: `PASS` (H1 accepted, code 0), `FAIL` (H0 accepted, code
1), `INCONCLUSIVE` (ceiling reached, code 2).

Each opening from `openings/openings.epd` is played **twice, colours reversed**
(`-games 2 -rounds max_games/2 -repeat`) to remove the colour bias and decorrelate
the games. The script **neutralises `books/book.bin`** for the whole match and
restores it via `trap ... EXIT`, because the default book lookup looks next to
the executable and its parent: a binary in `bin/` would find the book, a binary
in `/tmp` would not. The **fixed-node** mode (`NODES=20000`) replaces the clock
with a node budget: it measures search quality independently of machine speed.

**To validate a patch, pass the previous binary as OLD**:

```bash
scripts/sprt.sh 1+0.1 0 5 300 7 /tmp/opencode/previous_build bin/babachess
```

Comparing directly against the `bb-1.0` reference gives an immediate PASS, since
the gap is about +300 Elo.

```mermaid
sequenceDiagram
    participant S as scripts/sprt.sh
    participant C as cutechess-cli
    participant O as OLD (previous binary)
    participant N as NEW (patched binary)
    S->>S: neutralises books/book.bin
    S->>C: -engine OLD, -engine NEW, -sprt elo0=0 elo1=5
    loop ceiling max_games, -repeat
        C->>O: opening, white to move
        O-->>C: move and result
        C->>N: same opening, black to move
        N-->>C: move and result
        C->>C: updates the LLR
    end
    C-->>S: last SPRT line: llr lbound ubound
    S->>S: verdict LLR plus 2.944 PASS minus 2.944 FAIL otherwise INCONCLUSIVE
    S->>S: restores books/book.bin (trap EXIT)
    S-->>S: exit code 0 / 1 / 2
```

### The ~300-game rule

A **HEAD vs HEAD** check (identical binaries) over 40 games gave 41.2%, an
apparent gap of ±60 Elo: the error bar at 40 games is **±87 Elo**. At **300
games** it drops to **±33-36 Elo**. So **never** decide below ~300 games; only
the objective gaps from `--bench` (nodes/time) can discard a candidate sooner. A
FAIL is useful information: a neutral patch (±2 Elo) is rejected quickly and at
low cost.

## `scripts/ab.sh` and `scripts/vs_gnuchess.sh`: the thermometer, not the judge

```bash
scripts/ab.sh 1+0.1 20 7           # bb-1.0 reference vs HEAD, tc, games, seed
scripts/vs_gnuchess.sh 30+1 12 7   # vs GNU Chess (UCI), tc, games, seed
```

`ab.sh` pits `~/bin/adachess_bb` (frozen reference) against `bin/babachess`, with
the book neutralised as well. `vs_gnuchess.sh` takes on GNU Chess (~2400-2500
Elo) through the wrapper `~/bin/gnuchess_uci.sh` (XBoard-mode GNU Chess is wrapped
into UCI, the only protocol the engine speaks). These two scripts are
**machine-local** and their score over 20 to 60 games is worth ±65-80 Elo of
noise: an intuition, never a decision.

## `scripts/diag_bench.py`: the multi-position bench

Optimising a single position (the `f6g5` blunder of §17-18) led to dead ends. The
diagnostic bench replaces the single position with a **global thermometer** of 40
positions taken from games lost against GNU, each annotated with Stockfish's
expected move.

```bash
python3 scripts/diag_bench.py build   [--pgn F ...] [--depth 12] [--max 40]
python3 scripts/diag_bench.py score --binary bin/babachess [--depth 14]
```

`build` keeps the graduated errors (loss of 1 to 6 pawns, to avoid a bench
saturated with mates) and writes `bench/diag.tsv`. `score` replays each position
with a **fresh BB process** (isolated TT, `OwnBook=false`, hence reproducible)
and reports the rate of correct moves and the average loss vs Stockfish, bounded
at ±10 pawns. The bench depends on `python-chess` and on Stockfish
(`/usr/games/stockfish`). Documented baseline: **11/40 correct moves (28%),
average loss +0.33 pawn**. It is a non-regression check complementing
`--selftest`: you never target an isolated position, you watch the average.

## Tuning: `scripts/texel_extract.py`, `scripts/texel.py`, `scripts/spsa.py`

The evaluation parameters are tuned without a rebuild, through `--params`. Two
families of tools coexist: the **Texel** tuner (static error) and **SPSA** (game
result).

```mermaid
flowchart LR
    SP["engine self-play<br/>PGN"] -->|texel_extract.py| DS["FEN;result dataset<br/>quiet positions"]
    BIN["bin/babachess"] -->|--dump-params| PAR["default parameters"]
    DS -->|texel.py| TP["Texel params"]
    PAR -->|texel.py| TP
    BIN -->|"--eval-fens --params"| TP
    PAR -->|spsa.py| SP2["SPSA params"]
    BIN -->|"--params wrappers"| SP2
    TP --> SPRT2["SPRT ~300 games vs HEAD"]
    SP2 --> SPRT2
    SPRT2 -->|PASS| ACC["Adoption"]
    SPRT2 -->|FAIL| REJ["Rejection, result recorded"]
    BIN -->|diag_bench.py score| DIAG["40 positions diag.tsv"]
```

**`texel_extract.py`** builds the dataset from **self-play** PGNs of the engine:
a few *quiet* positions per game (past the opening, not in check, before the last
adjudication plies), labelled with the game result from White's point of view.
**`texel.py`** performs a coordinate descent over the `P_*`, the piece-square
tables and the passed-pawn tables: it minimises the sigmoid error
`sigmoid(K · Static / 400)` vs result, evaluates every candidate with the engine
itself (`--eval-fens --params`), and keeps a separate validation set (10%) as an
over-fitting guard. It requires `numpy` and accepts `--only` to tune a subset.

```bash
python3 scripts/texel_extract.py /tmp/opencode/selfplay.txt pgn/*.pgn --per-game 20
python3 scripts/texel.py /tmp/opencode/selfplay.txt --rounds 6 \
    --out /tmp/opencode/tuned.txt
```

**`spsa.py`** optimises the **actual game result** instead of the static error:
it compares two parameter sets with the **same binary** via `--params` wrappers,
perturbs 35 evaluation parameters at once (material excluded) and, optionally, the
11 search parameters (`--search-only`), plays an A/B match and updates the SPSA
step (`c_k = c0/(k+1)^0.101`, `a_k = 6/(k+1+10)^0.602`). The book is neutralised
and restored even on a signal, with a snapshot at each iteration:

```bash
python3 scripts/spsa.py --iterations 50 --games 200 --tc 1+0.1 \
    --binary bin/babachess --out /tmp/opencode/spsa
```

Documented result, **negative**, for the Texel route on human games
(`scripts/gen_dataset.py` + `scripts/tune.py`, kept for the record): the MSE
drops (train 0.2173 → 0.2141 over 100 000 positions) but the resulting play loses
≈ 38 Elo in a SPRT. The MSE stays disconnected from strength. The current default
parameters come from the self-play tuner (§72 of `DEVELOPMENT.md`).

A useful run lasts hours. Whatever the tuner, the final play must be
**re-validated by a ~300-game SPRT** at real time control, never adopted on the
MSE alone. The tuner proposes, the SPRT disposes. The SPRT of a `--params` set
goes through a wrapper, as `spsa.py` generates:

```bash
printf '#!/bin/sh\nexec "$PWD/bin/babachess" --params /tmp/opencode/tuned.txt "$@"\n' \
    > /tmp/opencode/tuned_wrap.sh && chmod +x /tmp/opencode/tuned_wrap.sh
scripts/sprt.sh 1+0.1 0 5 300 7 "$PWD/bin/babachess" /tmp/opencode/tuned_wrap.sh
```

## Decision rules, in summary

1. `--selftest` green and perft unchanged: **mandatory** before any match.
2. Any new evaluation stays **symmetric** (`Static` at the start = 0).
3. Decide nothing below ~300 games: at 40, the error bar is ±87 Elo.
4. `scripts/sprt.sh` is **the decision tool**; `ab.sh` and `vs_gnuchess.sh` are
   noisy thermometers.
5. `--bench` and `diag_bench.py` are non-regression controls, not optimisation
   targets. You never target an isolated position.
6. A tuner that lowers the MSE is not enough: the resulting play goes back
   through an SPRT.

## References

- Perft: <https://www.chessprogramming.org/Perft>
- SPSA: <https://www.chessprogramming.org/SPSA>
- Automated tuning (including Texel): <https://www.chessprogramming.org/Automated_Tuning>
- Engine testing: <https://www.chessprogramming.org/Testing>
- TalkChess forum: <https://talkchess.com>
- Engineering log, sections 7sexies, 8, 15, 19, 20, 21 and 72: `DEVELOPMENT.md`
  at the repository root.

# BabaChess

> **Development line 2.x** (branch `babachess-2.x`): this README and the [guide](docs/README-en.md)
> describe 2.x. The frozen 1.x line is on `main`, tagged `v1.x-final`.

[![CI](https://github.com/claurence57/BabaChess/actions/workflows/ci.yml/badge.svg)](https://github.com/claurence57/BabaChess/actions/workflows/ci.yml)

**Français : [README-fr.md](README-fr.md).** General bilingual guide *How to build a chess engine*: [docs/README-en.md](docs/README-en.md).

> **BabaChess is a fork of [AdaChess](https://github.com/adachess/AdaChess).**
> It was born from the fork of the AdaChess project, then from the conversion of
> the board representation from **mailbox** to **bitboard**. After many
> optimizations it became a project in its own right. BabaChess is now the sole
> development target; AdaChess's original **mailbox** engine has been **removed**
> from this repository.
>
> See `NOTICE.md` for the full provenance and licence details.

BabaChess is a chess engine written in **Ada 2022**, using a **bitboard** board
representation. It builds with `gprbuild` and speaks **UCI**.

> **Name disambiguation.** BabaChess is unrelated to the other chess projects
> with a similar name: **BabChess** (a C++ UCI engine) and **BabasChess** (the
> FICS graphical client). This project is a bitboard engine written in Ada,
> forked from AdaChess.

## Features

- Bitboard move generation (PEXT/BMI2 sliding attacks, with a portable
  software-PEXT fallback for CPUs without BMI2).
- Principal-variation search (PVS) with aspiration windows; transposition table;
  move ordering (hash, MVV-LVA, killers, history, counter-move and 1-ply
  continuation history); late-move reductions and pruning (adaptive null-move,
  futility, razoring, LMP), check extensions, mate-distance pruning.
- Bounded quiescence search with static exchange evaluation (SEE) and delta
  pruning.
- Tapered (middlegame/endgame) handcrafted evaluation.
- **Lazy SMP** multi-threading (shared transposition table, per-thread
  heuristics), up to 16 threads.
- **Polyglot** opening book and **Syzygy** endgame tablebases (via a vendored
  Fathom probe).
- Soft/hard time management with `movestogo` support.
- Integral self-test suite (332 checks, 345 in assertion builds), with a non-zero
  exit status on failure: perft 1-5, Zobrist, packed moves, FEN validation, search,
  repetition, SEE, Polyglot keys, book-file hardening and protocol parsing.

## Building

Requires **GNAT 13 or newer** (Ada 2022) and **gprbuild**.

```bash
gprbuild -P babachess.gpr -XMode=release    # -> bin/babachess  (POPCNT/BMI2/PEXT)
gprbuild -P babachess.gpr -XMode=checked    # -> bin/babachess  (release + runtime checks)
gprbuild -P babachess.gpr -XMode=portable   # -> bin/babachess  (any x86-64)
gprbuild -P babachess.gpr -XMode=debug      # -> bin/babachess  (assertions + warnings)
```

- `release` compiles with `-mpopcnt -mbmi -mbmi2` and inlines the PEXT intrinsic
  (`_pext_u64`) for sliding attacks; it **requires** a CPU with BMI2/POPCNT.
- `checked` is `release` speed (`-O3 -gnatN -flto`) but **keeps the run-time
  checks on** (`-gnata`, no `-gnatp`): assertions, range and index checks are
  active. It is ~11% slower, and is the mode to use for **long SPRT
  campaigns** (defined behaviour instead of silent undefined behaviour).
- `portable` drops those switches and uses the software PEXT fallback in
  `bbchess-bits.c`, so it runs on any x86-64 CPU (~25% slower).
- `debug` enables the Ada assertions and all warnings, and is the only mode that
  carries them.

`release` is the mode to distribute; `checked` is the mode to validate with.

**ARM64 (AArch64) is supported natively and by cross-compilation.** On an
aarch64 host, `make` detects the target and passes `-XBABA_TARGET=aarch64`,
which drops the x86 ISA switches; AArch64 has no PEXT, so sliding attacks use
the software fallback (the same path as `portable`, ~25% below the x86-64
release binary). From x86-64, `gprbuild --config=<cross>.cgpr -P babachess.gpr
-XMode=release -XBABA_TARGET=aarch64` builds an aarch64 binary; see
`docs/10-build-arm64-en.md` (French: `10-build-arm64-fr.md`) for the toolchain
packages, the `gprconfig` step and the qemu validation.

**Branches.** `main` is the released line — since 2.0.0 it is the 2.x work
(Ada 2022, embedded book, ARM64 support), and the tag `v2.0.0` sits on it.
`babachess-2.x` stays the development branch, merged into `main` at each
release. The 1.x line is retired; its last tag is `v1.6.1`.

See `src/doc/build-and-cpu-en.md` for the exact compiler switches and the CPU
optimization history.

## Testing

```bash
./bin/babachess --selftest    # 332 checks (345 with assertions): perft, Zobrist,
                              # SEE, Polyglot (+ book hardening, protocol)
./bin/babachess --bench 9     # 8 fixed positions at depth 9 -> nodes/time/knps
```

The **golden rule** for any change: `--selftest` must stay green (perft counts
must not move) and evaluation must stay symmetric.

## Downloads

Release archives are named `babachess-<version>-<os>-x86_64-<build>`, with
`os` = `linux` or `windows` and `build` = `bmi2` (requires BMI2+POPCNT, i.e.
Intel Haswell 2013 / AMD Zen 2017 or newer) or `portable` (any x86-64 CPU,
software PEXT, ~25% slower). Pick **one**:

| Your CPU | Choose |
|---|---|
| Modern Intel/AMD (BMI2 + POPCNT) | `…-bmi2` |
| Older x86-64, or you see an illegal-instruction crash | `…-portable` |
| AMD Zen 1 / Zen 2 (microcoded PEXT) | try both; `portable` is often faster |

Verify integrity against the published `SHA256SUMS`. Each archive contains the
binary, `LICENSE`, `NOTICE.md`, `src/fathom/LICENSE`, `README.md`, `README-fr.md`,
`RELEASE_NOTES_<version>.md` at the root, and a copy of the opening book at
`books/book.bin`. The book is also published on its own as
`babachess-<version>-book.bin`, so the opening can be updated without replacing
the engine — although since 2.0 the book it needs is already compiled into the
binary.

> **Note.** The historical `bb-1.0` / `bb-2.0` tags belong to AdaChess-BB
> **before** the fork and are not part of BabaChess's numbering; BabaChess
> starts at `1.0.0`.

## Quick start with a GUI

BabaChess is a command-line UCI engine; configure it as an external engine in a
UCI-capable GUI.

- **Arena (Windows):** `Engines → Install New Engine…`, pick `babachess.exe`,
  choose **UCI**.
- **Cute Chess / cutechess-cli:** GUI: add an engine (protocol UCI). CLI:
  `cutechess-cli -engine cmd=./babachess -engine cmd=<opponent> -each proto=uci tc=60+0.6 -games 2`
- **Lucas Chess (Windows):** `Competition → Engines… → New engine`, protocol
  **UCI**.
- **WinBoard / XBoard:** XBoard can drive a UCI engine (protocol **UCI**), e.g.
  `xboard -fcp ./babachess -fd . -scp ./babachess -sd . -tc 5 -inc 0.1 -fUCI`
  — but the engine no longer speaks the native XBoard protocol.

The engine **locates `books/book.bin` by itself** (next to the executable, one
directory up, `./books/`, `~/.babachess/book.bin`); override with `--book
<file>` or the UCI option `BookFile`.

Sanity check:

```bash
printf 'uci\nquit\n' | ./babachess    # -> id name BabaChess <version> ... uciok
./bin/babachess --version             # -> BabaChess <version>
./bin/babachess --selftest            # -> 332 checks passed (345 in debug/checked)
```

## Using the engine

Set it up in any GUI that supports the UCI protocol. Command-line
options include `--threads N` (also `-TN` / `--thread=N`), `--book <file>`,
`--syzygy <dir>`, `--params <file>`, `--dump-params`, `--eval-fens <file>`,
`--bench [depth]`, `--perft <FEN> <depth>`, `--selftest` and `--version`.

UCI options: `Hash` (table size in MiB, 1-1024, allocated at run time and
rounded down to a power of two; default 64), `Clear Hash`, `Threads`,
`Move Overhead` (milliseconds reserved per move for GUI/OS latency, default
10), `OwnBook`, `BookFile`, `SyzygyPath`, `Syzygy50MoveRule` (true: the
fifty-move rule is honoured by the probes; false: ignored, a cursed win counts
as a win — analysis/correspondence), `Contempt` (draw value, -100..100,
default 0: 0 = an objective draw), `MultiPV` (1-8: the K best root
moves, each with its exact score and PV), `UCI_LimitStrength` and `UCI_Elo`
(1200-2800: a **node** budget per move, independent of the time control —
monotone but **uncalibrated**, a strength setting rather than a rating
promise). `go ponder` is supported: the engine searches the predicted
position and holds its `bestmove` until `ponderhit` or `stop`.

Beyond the bare protocol, `go` accepts `searchmoves <moves...>` (restricts the
root move list; unknown moves are reported as `info string`), `mate <n>`
(stops once a mate in n moves is proven) and `perft <n>` (per-root-move leaf
counts then the total, no `bestmove`). The non-standard `d` command prints the
current position (board diagram, FEN, castling rights, Zobrist key) and `eval`
breaks the static score down by term (material, mobility, pawn structure, king
safety, phase, ...). The `info` line carries `depth`, `seldepth`, `multipv`,
`score`, `nodes`, `nps`, `hashfull`, `tbhits` and the `pv`;
`currmove`/`currmovenumber` start at depth 8.

## Known limitations

- **DTZ at the root is opt-in.** By default Syzygy probing is WDL-only, so the
  engine knows a position is won but not the distance-to-zero; in the 50-move
  zone it may take a longer route and miss wins a DTZ-aware engine would
  convert. Since 1.2.0 a DTZ root probe exists behind `S_SYZYGY_ROOT 1`
  (`--params`), off by default (see `DEVELOPMENT.md` §78).
- **ARM64 builds use the software PEXT fallback** (~25% slower than the x86-64
  release binary); validation so far ran under `qemu-user` — run `--selftest`
  and an SMP campaign on real ARM64 hardware before distributing ARM64
  binaries. (The lock-free TT is portable: the `Data`/`Key_Xor` pair is
  self-verifying, see `docs/10-build-arm64-en.md` §10.4.)
- **The `release` build requires BMI2/POPCNT**; use `portable` otherwise. PEXT
  is microcoded and slow on **AMD Zen 1/Zen 2**, where `portable` is often
  faster.
- **Lazy SMP scaling flattens around 8 threads**; extra helpers beyond that
  bring little strength.
- **Handcrafted evaluation, no NNUE.** King safety is a **known weak point**
  (improvement attempts measured negative, `DEVELOPMENT.md` §17).
- **The strength limiter is uncalibrated** (`UCI_LimitStrength`/`UCI_Elo`,
  1200-2800). It caps **nodes per move** (independent of the clock, as above),
  so the setting is monotone between its ends but is not a measured Elo: the
  same value plays stronger on a faster machine, and weaker whenever the clock
  cuts the search before the cap is reached. For a rated opponent, add a time
  handicap or fewer `Threads`.

## Licence

**GPL-3.0-or-later** (see `LICENSE`), inherited from AdaChess.

Exception: the **C** components reused from Fathom (`src/fathom/`, the Syzygy
tablebase probe, and its bundled `stdendian.h`) are under the **MIT** licence —
see `src/fathom/LICENSE`. Details in `NOTICE.md`.

The **bundled opening book is the project's own work** — the engine generates it,
so it contains no third-party data — and it is distributed under the same
**GPL-3.0-or-later**: no separate terms, no attribution beyond `NOTICE.md`, and
nothing extra for a redistributor.

## Credits

- BabaChess is a fork of **AdaChess** by the AdaChess project
  (https://github.com/adachess/AdaChess).
- Syzygy tablebase probing uses the vendored **Fathom** library (MIT).
- Development has been AI-assisted; see `DEVELOPMENT.md` and `CHANGELOG.md`.

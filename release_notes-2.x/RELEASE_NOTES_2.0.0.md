# BabaChess 2.0.0

**Ada 2022, and the opening book now travels inside the executable.**

## Highlights

- **The opening book is compiled in.** 22,688 entries, 363,008 bytes, an Ada
  table in `BBChess.Embedded_Book`. Nothing to install next to the binary, no
  third-party data, and the artifact is reproducible from the tagged binary
  alone: `book/make_seeds.py` asks BabaChess for its best moves at depth 9 and
  keeps those within 20 centipawns, for eight plies.
- **The book options keep their meaning.** `OwnBook = false` disables every
  book. Otherwise an explicit `BookFile` (or `--book`) wins when its file loads;
  a file that is missing, unreadable or malformed falls back to the embedded
  book, reported once on an `info string`. The engine is never bookless.
- **Ada 2022.** All four build modes compile with `-gnat2022` (GNAT 13 or
  newer). 179 array aggregates moved to the `[...]` syntax, and the revision's
  features are used where they earn their place: declare expressions, delta and
  iterative aggregates, `'Reduce` in the Lazy SMP node total.

## Strength

No strength change is claimed. `--bench` counts the same nodes as 1.6.1 at every
depth (467 051 / 1 809 934 / 4 767 382 at depths 9, 12 and 14), the evaluation
is byte-identical over `--eval-fens`, and the parameters are unchanged. This is
a portability and packaging release: the engine plays the same chess, with a
book that no longer depends on a file.

## Portability

- Ada 2022 on GNAT 13+; `release`, `checked`, `portable` and `debug` all build
  clean, the debug build with warnings as errors.
- The cross-build for AArch64 and the self-test under qemu are part of CI, book
  included.
- `portable` compiles for the target baseline (`-march=x86-64` / `-march=armv8-a`)
  and contains no instruction outside it, checked instruction by instruction.

## Tests

331 checks in release and portable, 344 with assertions. The five newest cover
the embedded book: the table is sorted (the probe binary-searches it), it becomes
the active book, it answers the initial position with a legal move, twenty draws
stay legal, and closing releases it.

`make check` runs the self-tests, the documentation parity checker and the layout
checker in one command.

## Documentation

The README's "Known limitations" wrongly claimed there was no strength limiter;
`UCI_LimitStrength`/`UCI_Elo` exists, caps nodes per move and is uncalibrated.
Corrected in both languages, along with the release-notes layout
(`release_notes-1.x/`, `release_notes-2.x/`), the CHANGELOG title and the stale
"Ada 2012" mentions in current-state documents.

## Upgrading from 1.6.1

Nothing to do: the binary carries its book. If you kept a `books/book.bin` next
to the executable, it still wins — move it aside if you want the bundled book
used instead.

## Archives

Linux and Windows, x86-64, in `bmi2` (POPCNT/BMI2 required) and `portable`
variants, each with `SHA256SUMS`. The book is also published on its own as
`babachess-2.0.0-book.bin`, so the opening can be updated without replacing the
engine.

## Licence

BabaChess is **GPL-3.0-or-later**, except the vendored Fathom tablebase probe
(`src/fathom/`, MIT).

The **bundled opening book is the project's own work**: the engine generated it,
so it carries no third-party data, and it is distributed under the same
**GPL-3.0-or-later**. It has no separate terms, needs no attribution beyond
`NOTICE.md`, and adds nothing for a redistributor to comply with. The same holds
for the standalone book asset.

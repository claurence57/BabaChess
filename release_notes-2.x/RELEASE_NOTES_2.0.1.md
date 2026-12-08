# BabaChess 2.0.1

**The bundled book picks a different move each game again.**

2.0.0 shipped a compiled book that always answered the same move: on the
starting position, whose five entries weigh 21/14/14/14/12, a hundred fresh
processes played `d2d4` a hundred times. Every game therefore opened identically,
which is exactly what a weighted book exists to avoid.

The cause was one missing line. Opening a book *file* reseeds the move generator
with `Random_Weight.Reset (Gen)`, and in GNAT that call takes its seed from the
clock. Switching to the embedded table never called it, so the generator stayed
at its elaboration state — fixed — and the first draw was the same in every
process. The file copy that ships in `books/` is what hid it: the engine finds it
through `<binary>/../books/book.bin`, and the variety came from that file.

Measured on the binary copied alone into a directory where none of the six
candidate paths exist, a hundred runs: five distinct moves, none outside the
book, chi-square 1.51 on four degrees of freedom (p ≈ 0.83) against the entry
weights, and no `info depth` line — the answer never reaches the search.

## Also fixed

- The `Release` workflow now refuses a tag whose commit is not on `main`, and
  fails when the binary announces a version other than the tag's. 2.0.0 was
  tagged on the development branch while `main` stood nine commits further, so
  the tag and the default branch disagreed about what had shipped.
- `scripts/package_release.sh` and the workflow no longer fall back to a
  hard-coded `1.6.0` when no version is given: a manual run without one fails
  instead of mislabelling the archives.

## Tests

332 checks in release and portable, 345 with assertions. The newest one draws
twenty times from the initial position and requires at least two distinct moves,
which an unseeded generator cannot pass.

`--bench` is unchanged: 467 051 / 1 809 934 / 4 767 382 nodes at depths 9, 12 and
14. No strength change is claimed.

## Upgrading from 2.0.0

Nothing to do — replace the binary. If you set `BookFile` or `--book`, your own
book is still used in preference; this fix only affects the built-in one.

## Archives

Linux and Windows, x86-64, in `bmi2` (POPCNT/BMI2 required) and `portable`
variants, each with `SHA256SUMS`. The book also ships on its own as
`babachess-2.0.1-book.bin`.

## Licence

BabaChess is **GPL-3.0-or-later**, except the vendored Fathom tablebase probe
(`src/fathom/`, MIT).

The **bundled opening book is the project's own work**: the engine generated it,
so it carries no third-party data, and it is distributed under the same
**GPL-3.0-or-later**. It has no separate terms, needs no attribution beyond
`NOTICE.md`, and adds nothing for a redistributor to comply with. The same holds
for the standalone book asset.

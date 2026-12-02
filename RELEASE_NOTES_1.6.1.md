# BabaChess 1.6.1 — Release Notes

**BabaChess** is a chess engine written in **Ada 2012**, using a **bitboard**
board representation. It speaks **UCI** and runs on 64-bit **Windows** and
**Linux**. BMI2/POPCNT and portable x86-64 builds are provided.

BabaChess is a fork of [AdaChess](https://github.com/adachess/AdaChess); see
`NOTICE.md` for provenance and licensing.

---

## Why 1.6.1

The 1.6.0 **and earlier** binaries were built on a machine whose ISA leaked into
the output: the "portable" asset contained POPCNT, BMI1/BMI2 and AVX2/AVX-512
instructions and died with `SIGILL` on any CPU older than AVX-512. The "bmi2"
asset, advertised as needing POPCNT + BMI2, needed AVX-512 as well.

This release fixes the build itself and rebuilds the assets:

- The `portable` mode compiles for the **baseline of the target family**,
  `-march=x86-64` (GCC has no `-march=generic`; "generic" is an `-mtune` CPU,
  already the default), on the Ada and on the C switches, and the Makefile no
  longer hands it the host ISA switch at all.
- `scripts/check_isa.py` inspects the built binary function by function and
  fails the build when the engine uses instructions beyond its label:
  `portable` allows only the x86-64 baseline (`tzcnt` is `REP BSF`, which runs as
  `bsf` everywhere), `bmi2` allows POPCNT + BMI1/BMI2 and nothing vector.
  The release workflow runs it on every asset before packaging, and CI runs it
  on the portable build of every push.

No engine change: the search trees, the evaluation and the perft counts are
those of 1.6.0. `--selftest` reports 322 checks in release/portable and 335 in
debug/checked.

## What you should download

- **`bmi2`** — needs POPCNT and BMI2 (any Intel Haswell / AMD Excavator or
  later). Fastest.
- **`portable`** — runs on **any x86-64**, including pre-2008 CPUs, using the
  software PEXT fallback (~25% slower).

Every archive carries its `SHA256SUMS` entry; the sources of every release stay
available under their tags.

## Note on the earlier releases

The 1.0.0 to 1.6.0 releases were withdrawn: their binaries cannot be repaired
retroactively (they were compiled for the build machine's ISA), and keeping
downloadable assets that crash on older CPUs is worse than withdrawing them.
Their notes are in the repository as `RELEASE_NOTES_<version>.md` and their
sources under the matching tags.

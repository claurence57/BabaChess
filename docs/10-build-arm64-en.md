# 10. ARM64 build and porting

BabaChess is written in Ada 2022 and portable C: bitboards are modular
2⁶⁴ integers, shifts follow the language semantics, tasking goes through
GNARL, and the binary files (Polyglot book, Syzygy tables) are decoded byte
by byte, independently of the machine's endianness. Porting to **AArch64**
(Raspberry Pi OS 64-bit, Ubuntu/Debian arm64, ARM servers) therefore needs
no rewrite: it comes down to three things — the absence of PEXT (a BMI2
instruction only x86-64 has), the x86 options hard-coded in the build
project, and a proof that the transposition-table scheme stays sound on a
weak memory model. This chapter documents all three, then the build
procedures and the validation obtained.

## 10.1 What is portable by construction

- **Bitboards**: `Bitboard` is a 2⁶⁴ modular type; shifts and rotations keep
  the Ada semantics on any platform.
- **Endianness**: the Polyglot book rebuilds its key byte by byte
  (`Key * 256 + byte`) and Fathom goes through `stdendian.h`, `from_le_u32` /
  `from_le_u16` and `memcpy` for unaligned accesses: no raw cast depends on
  the machine's byte order.
- **popcount**: the Ada side uses `__builtin_popcountll`; Fathom does too as
  soon as the compiler provides it. On AArch64 GCC lowers it to the `CNT`
  instruction, which is hardware as well.
- **Tasking**: Lazy SMP relies on GNARL (POSIX threads), identical on both
  architectures.

The only real gap is **PEXT**, BMI2's parallel bit extract, which does not
exist on AArch64. The engine then uses the software fallback in
`bbchess-bits.c` — the same path as the x86-64 `portable` build, about 25 %
slower than an x86-64 release binary, but correct.

## 10.2 Native build on AArch64

On Raspberry Pi OS 64-bit or an arm64 distribution:

```bash
sudo apt install gnat gprbuild gcc
make                 # release, target detected from uname -m
make checked         # release + run-time checks (SPRT campaigns)
make debug           # assertions + all warnings
make test            # release + --selftest
make info            # prints TARGET/aarch64 and the chosen switches
```

The `Makefile` reads `uname -m`: on `aarch64` it passes
`-XBABA_TARGET=aarch64` to gprbuild and defaults to `-march=armv8-a` (the
baseline level, valid from Cortex-A53 to Graviton). `make ARCH=native` or
`make ARCH=cortex-a76` forces another level; `make ARCH=generic` adds
nothing.

In `babachess.gpr`, `BABA_TARGET=aarch64` drops `-mpopcnt -mbmi -mbmi2`,
leaves `REL` undefined (so `bbchess-attacks.adb` imports `baba_pext` instead
of the `__builtin_ia32_pext_di` intrinsic) and compiles `bbchess-bits.c`
without `immintrin.h`. On `aarch64`, `release` and `portable` therefore
produce the same sliding code; the difference stays with `debug`
(assertions) and `checked` (run-time checks).

## 10.3 Cross-compilation from x86-64

Packages needed (Ubuntu 24.04): `gnat-13-aarch64-linux-gnu`,
`gcc-aarch64-linux-gnu`, `libc6-dev-arm64-cross`, `gprbuild`, and
`qemu-user-static` to run the tests.

```bash
gprconfig --target=aarch64-linux -o aarch64.cgpr
gprbuild --config=aarch64.cgpr -P babachess.gpr \
         -XMode=release -XBABA_TARGET=aarch64
qemu-aarch64-static -L /usr/aarch64-linux-gnu ./bin/babachess --selftest
```

`-XBABA_TARGET=aarch64` is **mandatory** when cross-building: a project
file cannot infer the target from the compiler, and without it gprbuild
would hand `-mbmi2` to a compiler that does not know it. `gprconfig` must
have detected the cross GNAT; it probes the target by looking for a line
`^   /usr/lib/gcc(-cross)/<target>/<version>/adalib` in `gnatls -v`, which a
system installation provides but a toolchain merely extracted into a home
directory does not. In that case, the explicit sequence below is the one
exercised end to end (same options as `release` mode):

```bash
mkdir -p obj-aarch64 bin
aarch64-linux-gnu-gcc-13 -O3 -Isrc/fathom -c src/fathom/tbprobe.c        -o obj-aarch64/tbprobe.o
aarch64-linux-gnu-gcc-13 -O3 -Isrc/fathom -c src/fathom/bbchess-tbwrap.c -o obj-aarch64/bbchess-tbwrap.o
aarch64-linux-gnu-gcc-13 -O3 -c src/bbchess-bits.c                       -o obj-aarch64/bits.o
aarch64-linux-gnu-gnatmake --GCC=aarch64-linux-gnu-gcc-13 -c babachess.adb -Isrc \
  -gnat2022 -gnatp -gnatN -O3 -gnatf -gnatep=$PWD/src/prep.data -D obj-aarch64
aarch64-linux-gnu-gnatbind-13 -Iobj-aarch64 -Isrc obj-aarch64/babachess.ali
aarch64-linux-gnu-gnatlink-13 --GCC=aarch64-linux-gnu-gcc-13 -o bin/babachess-aarch64 \
  obj-aarch64/babachess.ali obj-aarch64/tbprobe.o obj-aarch64/bits.o obj-aarch64/bbchess-tbwrap.o
```

The C objects are listed **positionally** for `gnatlink` (`-largs` is a
`gnatmake` switch, not a `gnatlink` one), and a `--sysroot` must be added
when a relocated cross toolchain has to be pointed at its sysroot.

## 10.4 What was adjusted for the port

- `babachess.gpr`: a `BABA_TARGET` variable (default `x86_64`, so a direct
  x86-64 build is unchanged) and conditioned ISA switches; `Makefile`:
  `uname -m` detection, `BABA_TARGET` passed through, `-march=armv8-a` as
  the ARM default.
- `src/bbchess-bits.c`: `immintrin.h` is included only under `__BMI2__`; on
  AArch64 the software fallback is compiled at `-O3` in every mode.
- **Transposition table**: no code change. An entry is still a pair of
  64-bit `Atomic` words (Data, Key_Xor = Key xor Data); `pragma Atomic`
  implies `Volatile` and GNAT lowers it to sequentially consistent accesses
  (`mov`/`xchg` on x86-64, `ldar`/`stlr` on AArch64). The scheme depends on
  no ordering between the two stores: if the two words come from two
  different `Store` calls, the equation `Key_Xor xor Data = Key` forces
  `Data` to be the payload published by the store that wrote `Key_Xor`. A
  torn pair is rejected, and the ABA window of the old "key written last"
  scheme cannot reopen. See `DEVELOPMENT.md` §112.
- **Fathom**: unchanged — `stdendian.h`, unaligned accesses via `memcpy`,
  `__builtin_popcountll` off x86. No edit to the vendored code.
- **Interfaces and representations**: no `at mod`, `Bit_Order` or
  `Default_Bit_Order` clause in `src/`; `Interfaces.C` only serves constants
  in `BBChess.Syzygy`.

## 10.5 Validation

The same sources built for both targets were compared:

| Check | x86-64 | AArch64 (qemu-user) |
|---|---|---|
| `--selftest` | 322/322 | 322/322 |
| perft start 1–5 | 20 / 400 / 8,902 / 197,281 / 4,865,609 | identical |
| castling 1–3 | 48 / 2,039 / 97,862 | identical |
| en passant 1–3 | 14 / 191 / 2,812 | identical |
| `scripts/perft_suite.sh` | 30/30 | 30/30 |
| `--bench` 9 / 12 / 14 (nodes) | 467,051 / 1,809,934 / 4,767,382 | identical |

The `--selftest` counts are the ones measured at the port's commit (322); the
suite has gained two checks since (`DEVELOPMENT.md` §117 and §120) without
changing the search trees or any perft value.

Times differ (qemu-user emulates the instruction), **node counts and scores
must not**: any divergence would be a portability bug, not an acceptable
difference.

Reproducibility: from a plain archive of the commit (`git archive HEAD`),
`make test` passes on x86-64 and the cross sequence of 10.3 produces an
ARM64 binary that passes 322/322 under qemu. No unversioned file is needed;
the binary itself is deliberately not versioned. The `arm64-cross` CI job
(`.github/workflows/ci.yml`) replays that build and self-test under qemu on
every push; it publishes nothing.

## 10.6 Known limits

- **ARM64 validated by emulation**: the tests above run under `qemu-user`,
  which does not model the weak memory ordering. The table's atomic scheme
  is sound by construction (see 10.4), but a `--selftest` pass and an SMP
  campaign on real Raspberry Pi hardware remain the final gate before
  shipping an ARM64 binary.
- **No PEXT**: sliding attacks go through the software fallback, hence a
  throughput about a quarter below the x86-64 release binary, comparable to
  the x86 `portable` build.
- **Syzygy 6–7 pieces**: available on ARM64 (64-bit addressing), as on
  x86-64; the tables remain optional (`--syzygy`, `SyzygyPath`).
- **ARM32**: not supported by this port. If a 32-bit target were ever
  considered, it would be limited to Syzygy tables of ≤ 5 pieces (32-bit
  addressing) and would need `memcpy` for every unaligned access; that is
  not a project goal.

## 10.7 Branches

| Branch | Role |
|---|---|
| `main` | frozen 1.x line: the x86-64 reference, bug fixes only (repository default branch) |
| `babachess-2.x` | active development, includes ARM64 support (this port); released as **2.0.0** (tag `v2.0.0`), which `main` can be fast-forwarded to |

The 1.x line stays the strength reference; any measured behaviour change
(search, evaluation) is developed on `babachess-2.x`, goes through the usual
gates, and only reaches `main` at a release.

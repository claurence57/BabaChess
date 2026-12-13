#
# Makefile to build BabaChess in a standard GNU/Make environment.
#
# BabaChess is Ada 2012 + C, built with gprbuild; this Makefile is a thin
# driver over gprbuild that adds host-CPU detection and ISA selection, in the
# spirit of the RubiChess Makefile. gprbuild stays the source of truth for
# the compile/link flags (see babachess.gpr); the Makefile only supplies the
# CPU-dependent switches through the BABA_ARCH_FLAGS project external.
#
# Targets:
#   make                 release build, ISA detected from the host CPU
#   make release         same as above
#   make checked         release flags with checks ON (SPRT campaigns)
#   make portable        generic build (software PEXT, no BMI2/POPCNT)
#   make debug           assertions + all warnings (the only mode with them)
#   make ARCH=native     force -march=native instead of the detected level
#   make ARCH=v3         force an x86-64 level (v1..v4)
#   make ARCH=skylake    force any GCC -march= name
#   make ARCH=generic    no extra ISA switch (the .gpr default)
#   make test            build release and run --selftest
#   make bench [DEPTH=9] build release and run --bench
#   make info            show the detected CPU and chosen switches
#   make clean           remove obj/ and bin/
#   make help            this help
#
# Hosts: x86-64 and aarch64 (native build; cross builds use gprbuild with
# --target and -XBABA_TARGET, see docs/10-build-arm64-en.md).
#
# Notes:
#   * "release"/"portable" share obj/ through gprbuild: every build starts
#     from a clean obj/ so switching modes never links stale objects.
#   * There is no PGO target: a measured attempt was slower than the plain
#     -O3 build (see src/doc/build-and-cpu-fr.md), so it is not offered.
#

MAKEFLAGS += --no-print-directory

# --- Toolchain ------------------------------------------------------------
GPRBUILD ?= gprbuild
GPR      ?= babachess.gpr
GCC      ?= gcc
OBJ_DIR  ?= obj
BIN_DIR  ?= bin
EXE      ?= $(BIN_DIR)/babachess

# --- CPU detection --------------------------------------------------------
# ARCH controls the extra ISA switches handed to the compiler:
#   auto    (default) x86-64: best x86-64-vN level the CPU supports;
#                     aarch64: the ARMv8-A baseline (-march=armv8-a)
#   native  pass -march=native (measured slower on x86; opt in explicitly)
#   v1..v4  force an x86-64 level
#   generic no extra switch
#   <name>  any GCC -march= argument (skylake, znver3, cortex-a76, ...)
#
# The host CPU family is mapped to the gprbuild external BABA_TARGET
# (x86_64 or aarch64), which is what turns the x86 ISA switches and the
# BMI2 PEXT import on or off in babachess.gpr.
ARCH ?= auto

HOST_ARCH := $(shell uname -m)

ifeq ($(HOST_ARCH),aarch64)
  TARGET := aarch64
  # AArch64 has no PEXT: release and portable take the same software
  # fallback, and the only switch is the architecture level (v8-A runs on
  # every 64-bit ARM core from Cortex-A53 onward).
  ifeq ($(ARCH),auto)
    ARCH_SEL := armv8-a
  else
    ARCH_SEL := $(ARCH)
  endif
  ifeq ($(ARCH_SEL),generic)
    ARCH_FLAGS :=
  else
    ARCH_FLAGS := -march=$(ARCH_SEL)
  endif
else
  TARGET := x86_64
  # Probe the host CPU once. We map it to the portable x86-64-vN levels
  # rather than using -march=native: -march=native also sets
  # -mtune=<this exact CPU>, which measured ~2.5% SLOWER than the level
  # switches (which keep -mtune=generic). See src/doc/build-and-cpu.md.
  HOST_MACROS := $(shell $(GCC) -march=native -dM -E - </dev/null 2>/dev/null)
  ifneq (,$(findstring __AVX512F__,$(HOST_MACROS)))
    DETECTED_LEVEL := v4
  else ifneq (,$(findstring __AVX2__,$(HOST_MACROS)))
    DETECTED_LEVEL := v3
  else ifneq (,$(findstring __SSE4_2__,$(HOST_MACROS)))
    DETECTED_LEVEL := v2
  else
    DETECTED_LEVEL := v1
  endif

  ifeq ($(ARCH),auto)
    ARCH_SEL := x86-64-$(DETECTED_LEVEL)
  else
    ARCH_SEL := $(ARCH)
  endif

  ifeq ($(ARCH_SEL),generic)
    ARCH_FLAGS :=
  else
    ARCH_FLAGS := -march=$(ARCH_SEL)
  endif
endif

# The portable build is generic by definition: it gets the target family and
# nothing else, so `make portable ARCH=v3` cannot smuggle a host ISA switch in.
ARCH_OPT      := $(if $(strip $(ARCH_FLAGS)),-XBABA_ARCH_FLAGS=$(ARCH_FLAGS),) -XBABA_TARGET=$(TARGET)
ARCH_OPT_BASE := -XBABA_TARGET=$(TARGET)

# Build from a clean obj/: gprbuild resolves -gnatep relative to the object
# directory and the mode switches differ, so a shared obj/ would be unsound.
define do_build
	rm -rf $(OBJ_DIR)
	$(GPRBUILD) -P $(GPR) -XMode=$(1) $(2)
endef

.PHONY: all release checked portable debug test bench book book-engine book-embed book-check book-report info clean help

all: release

release:
	@echo "== BabaChess release ($(ARCH_SEL)$(if $(ARCH_FLAGS), : $(ARCH_FLAGS))) =="
	$(call do_build,release,$(ARCH_OPT))
	@echo "   -> $(EXE)"

checked:
	@echo "== BabaChess checked (release + runtime checks; use for SPRT) =="
	$(call do_build,checked,$(ARCH_OPT))
	@echo "   -> $(EXE)"

portable:
ifeq ($(TARGET),aarch64)
	@echo "== BabaChess portable (generic) =="
else
	@echo "== BabaChess portable (generic x86-64) =="
endif
	$(call do_build,portable,$(ARCH_OPT_BASE))
	@echo "   -> $(EXE)"

debug:
	@echo "== BabaChess debug (assertions + warnings) =="
	$(call do_build,debug,$(ARCH_OPT))
	@echo "   -> $(EXE)"

test: release
	$(EXE) --selftest

# --- Opening book (book/ sub-project) ------------------------------------
# The book is a generated artifact: books/book.bin is not committed. These
# targets need python-chess, which the system python3 usually lacks -- pass the
# interpreter explicitly:  make book PYTHON=~/.venvs/chess/bin/python3
PYTHON ?= python3
BOOK   ?= books/book.bin

book:
	$(PYTHON) book/make_book.py $(BOOK_ARGS) --out $(BOOK)

# The book that ships: built by the engine itself, from its own evaluation.
# The parameters are the ones calibrated in book/README.md -- a wider window or
# more plies multiplies the number of positions to search (branching is
# exponential in the window), so this is a deliberate, measured default.
# A release takes ~80 min of engine time; see book/README.md.
ENGINE_BOOK_ARGS ?= --depth 9 --margin 20 --multipv 6 --until-ply 8 \
                    --search-timeout 20

book-engine: release
	$(PYTHON) book/make_seeds.py --engine $(EXE) --out $(BOOK) \
	  --seeds book/seeds.epd $(ENGINE_BOOK_ARGS)

# Replace the book compiled into the executable. Two routes, and this is the
# compiled one: point BOOK at any Polyglot .bin (a human book, a fetched CC0
# book, your own), and the Ada table is regenerated, the release binary rebuilt
# from it, and the self-tests re-run. For a book you only want to *try*, skip
# all of this and pass --book / setoption BookFile: a file always wins over the
# embedded one.
book-embed:
	$(PYTHON) book/check_book.py $(BOOK) --structure-only
	$(PYTHON) scripts/gen_embedded_book.py $(BOOK)
	$(MAKE) --no-print-directory release
	@$(EXE) --selftest
	@ls -l $(EXE) | awk '{printf "binary    : %s (%d bytes)\n", $$9, $$5}'

book-check:
	$(PYTHON) book/check_book.py $(BOOK) --seeds book/seeds.epd $(BOOK_CHECK_ARGS)

book-report:
	$(PYTHON) book/report.py $(BOOK) --seeds book/seeds.epd $(BOOK_REPORT_ARGS)

# Everything a patch has to pass before review: the self-test suite plus the
# two mechanical gates the CI runs first (documentation parity, layout).
check: release
	$(EXE) --selftest
	python3 scripts/check_docs.py
	python3 scripts/check_style.py

bench: release
	$(EXE) --bench $(if $(DEPTH),$(DEPTH),9)

info:
	@echo "GPRBUILD : $(GPRBUILD)"
	@echo "TARGET   : $(TARGET) ($(HOST_ARCH))"
	@echo "ARCH     : $(ARCH_SEL)"
	@echo "ARCHFLAGS: $(if $(ARCH_FLAGS),$(ARCH_FLAGS),<none>)"
ifeq ($(TARGET),x86_64)
	@echo "detected : x86-64-$(DETECTED_LEVEL) (probe: $(GCC) -march=native)"
endif

clean:
	rm -rf $(OBJ_DIR) $(BIN_DIR)

help:
	@echo "BabaChess build targets"
	@echo "  make [ARCH=...]   release build (default: ISA auto-detected)"
	@echo "  make checked      release flags with runtime checks (SPRT campaigns)"
	@echo "  make portable     generic x86-64 (software PEXT)"
	@echo "  make debug        assertions + all warnings"
	@echo "  make test         release + --selftest"
	@echo "  make check        release + --selftest + docs and style gates"
	@echo "  make bench        release + --bench [DEPTH=n]"
	@echo "  make book         generate books/book.bin from human games (BOOK_ARGS=--from-pgn FILE)"
	@echo "  make book-engine  generate books/book.bin from the engine's own evaluation"
	@echo "  make book-embed   compile BOOK=<file.bin> into the executable and rebuild"
	@echo "                    (book targets need python-chess: PYTHON=~/.venvs/chess/bin/python3)"
	@echo "  make book-check   validate the book (structure + legality)"
	@echo "  make book-report  depth, branching and diversity report"
	@echo "  make info         show the detected CPU / chosen switches"
	@echo "  make clean        remove obj/ and bin/"
	@echo ""
	@echo "ARCH picks the ISA switches: auto (default), generic, native,"
	@echo "v2/v3/v4 (x86-64 levels) or any GCC -march= name (skylake, ...)."
	@echo "On aarch64, auto means -march=armv8-a; there is no PEXT, so"
	@echo "release and portable build the same software fallback."
	@echo "See src/doc/build-and-cpu.md for the measured trade-offs."

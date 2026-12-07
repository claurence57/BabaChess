# Bundled opening book

The book **ships inside the executable**. Its 22,688 entries are an Ada table in
`src/bbchess-embedded_book.ads` (`BBChess.Embedded_Book`), compiled statically,
so nothing has to be installed next to the binary and the probe needs no file.

The release archives still carry a copy at `books/book.bin` — the same table,
serialised as a standard Polyglot `.bin` — plus a separate
`babachess-<version>-book.bin` asset. Both are a convenience: hand the file to
`BookFile` to use a different book, or to keep this one as a file. An explicit
file always wins; the embedded book is the fallback when no usable file is
found.

`.gitignore` keeps `books/*` out of git: the `.bin` is an artifact, not a
source. What *is* versioned is the generated Ada unit, because the build must
work without any `.bin`.

## Provenance

| Field | Value |
|---|---|
| Generator | `book/make_seeds.py` — the engine judges its own opening |
| Command | `make book-engine` |
| Parameters | depth 9, margin 20 cp, MultiPV 6, eight plies |
| Size | **22 688** entries, **363 008** bytes (354.5 KiB) |
| SHA256 (`book.bin`) | `8a7a458c82e294d30f580f9ab2b3b45bcb4f7aee35eb045943f45fc3cf7df314` |
| Third-party data | **none** |
| Licence | the project's own work (GPL-3.0-or-later, like the engine) |

Every entry is a move BabaChess chose, for a position it reached, at a fixed
depth and inside a fixed centipawn window. The artifact is reproducible from
the tagged binary alone: same engine, same parameters, same file.

`NOTICE.md` carries the licensing statement; `book/README.md` explains the
generator, the calibration and the alternative human book.

## Checking it

```bash
python3 scripts/gen_embedded_book.py --verify-unit   # table == declared digest
make book-check PYTHON=~/.venvs/chess/bin/python3    # structure + legality walk
```

`--verify-unit` needs no `.bin`: it rebuilds the 16-byte records from the Ada
literals and compares their SHA256 with the digest the unit declares. That is
the check CI runs, and it catches a hand-edited table, a truncated paste or a
stale header.

## Regenerating

```bash
make book-engine PYTHON=~/.venvs/chess/bin/python3   # ~80 min of engine time
python3 scripts/gen_embedded_book.py books/book.bin  # refresh the Ada table
make book-check PYTHON=~/.venvs/chess/bin/python3
```

Then rebuild and run `--selftest`: five checks cover the embedded book (sorted
table, activation, a legal answer in the initial position, legal repeated
draws, release on close).

## Replacing the book

**To try one, no rebuild.** A file always wins over the embedded book:

```bash
./bin/babachess --book /path/to/book.bin        # one run
setoption name BookFile value /path/to/book.bin # in a UCI session
```

**To ship one, one command.** Point `BOOK` at any Polyglot `.bin` — a human
book from `book/`, a fetched CC0 book, your own — and the Ada table is
regenerated from it, the release binary rebuilt and the self-tests re-run:

```bash
make book-embed PYTHON=~/.venvs/chess/bin/python3 BOOK=my-book.bin
```

It checks the file's structure first (a malformed `.bin` is rejected instead of
being compiled into a binary that then has to be discarded), prints the new
entry count and binary size, and ends on `--selftest`, where five checks cover
the embedded table. Commit the regenerated `src/bbchess-embedded_book.ads`:
that file, not the `.bin`, is what the build consumes.

The binary grows by about 16 bytes per entry, so a 280,000-entry human book
adds ~4.5 MiB — which is why the shipped one is the small engine book.

## Prefer a human book?

Two generators build one from games, both CC0-compatible:

```bash
make book PYTHON=~/.venvs/chess/bin/python3 \
  BOOK_ARGS="--from-pgn games.pgn --min-elo 2500"
scripts/fetch_book.sh                     # a ready-made CC0 book from Lichess
```

Neither is shipped. Point `BookFile` at the result; the engine uses it in
preference to the embedded book, and falls back to the embedded one only when
the file cannot be used.

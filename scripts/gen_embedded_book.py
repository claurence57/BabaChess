#!/usr/bin/env python3
"""Generate BBChess.Embedded_Book from a Polyglot .bin book.

The engine ships a book that lives *inside* the executable: this script turns
the 16-byte records of a .bin into an Ada constant, so the build needs neither
the file nor its generator, and a release is reproducible from the sources
alone.

    python3 scripts/gen_embedded_book.py books/book.bin            # writes the unit
    python3 scripts/gen_embedded_book.py books/book.bin --check    # verify it is current

Design: the entries are stored **already parsed** (key, move, weight), not as
raw bytes. Polyglot.Probe then binary-searches an array of records exactly as
it does for a file book -- no run-time parsing, no second code path, and the
compiler checks every literal. The price is a ~1 MiB source file, which GNAT
compiles as one static aggregate.

The generated spec says where the data came from: the source file name, its
size, its sha256 and the generator command. `--check` regenerates into a
temporary file and compares, which is what CI runs to catch a stale unit.
"""
import argparse
import hashlib
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UNIT = ROOT / "src" / "bbchess-embedded_book.ads"
ENTRY = struct.Struct(">QHHI")          # key, move, weight, learn
PER_LINE = 1


def read_entries(path: Path) -> list[tuple[int, int, int]]:
    data = path.read_bytes()
    if len(data) % ENTRY.size:
        sys.exit(f"{path}: {len(data)} bytes is not a multiple of "
                 f"{ENTRY.size}")
    out = []
    previous = -1
    for offset in range(0, len(data), ENTRY.size):
        key, move, weight, _learn = ENTRY.unpack_from(data, offset)
        if key < previous:
            sys.exit(f"{path}: entries are not sorted by key (offset {offset})")
        previous = key
        out.append((key, move, weight))
    return out


def render(entries: list[tuple[int, int, int]], source: Path,
           digest: str) -> str:
    lines = []
    for index in range(0, len(entries), PER_LINE):
        chunk = entries[index:index + PER_LINE]
        cells = ", ".join(
            f"(Key => 16#{key:016X}#, Move => {move}, Weight => {weight})"
            for key, move, weight in chunk)
        lines.append(f"      {cells},")
    body = "\n".join(lines)
    # An aggregate takes no trailing comma before the closing bracket.
    if body.endswith(","):
        body = body[:-1]
    return f'''--
--  BabaChess : the opening book compiled into the executable (GENERATED)
--
--  DO NOT EDIT. Regenerate with:
--
--      python3 scripts/gen_embedded_book.py books/book.bin
--
--  Source book : {source.name}
--  Size        : {source.stat().st_size} bytes, {len(entries)} entries
--  SHA256      : {digest}
--
--  The entries are stored parsed (key, move, weight) rather than as raw
--  bytes: BBChess.Polyglot binary-searches them exactly as it searches a book
--  loaded from a file, so there is one probe implementation and no run-time
--  parsing of data the compiler can check.
--
--  The entry type lives here, with the only compile-time instance of it, and
--  BBChess.Polyglot aliases it -- the dependency runs one way only
--  (Polyglot depends on this unit), which is what keeps the two packages from
--  forming a cycle.
--

with BBChess.Board;

package BBChess.Embedded_Book is

   --  The fields use the project's own types (Bitboard, Natural) rather than
   --  the file's 16-bit widths: the record then has exactly the shape the
   --  file loader already builds, so Polyglot reads both books with the same
   --  code and no conversion. The width on disk is a storage detail, not a
   --  semantic one.
   type Book_Entry is record
      Key    : BBChess.Board.Bitboard;
      Move   : Natural;   -- Polyglot move encoding (no piece field)
      Weight : Natural;   -- draw weight, 0 .. 65535 as in the file
   end record;

   type Book_Entry_Array is array (Natural range <>) of Book_Entry;

   Entries : constant Book_Entry_Array :=
     [
{body}
     ];

   Source_File     : constant String := "{source.name}";
   Source_Size     : constant := {source.stat().st_size};
   Source_Entries  : constant := {len(entries)};
   Source_SHA256 : constant String :=
     "{digest}";
   --  Provenance of the table above, so a binary can be traced back to the
   --  book it was built with (and a stale unit detected).

end BBChess.Embedded_Book;
'''


ENTRY_LINE = __import__("re").compile(
    r"\(Key => 16#([0-9A-Fa-f]+)#, Move => (\d+), Weight => (\d+)\)")


def verify_unit(path: Path) -> int:
    """Check the committed unit against the digest it declares.

    The .bin is not in the repository, so CI cannot regenerate the unit. It can
    still prove that the table and the header agree: parse the Ada entries,
    rebuild the 16-byte records and hash them. A hand-edited table, a truncated
    paste or a stale header then fails the gate instead of shipping.
    """
    text = path.read_text(encoding="utf-8")
    declared = None
    for line in text.splitlines():
        if "Source_SHA256" in line:
            start = line.find('"')
            if start < 0:                       # digest on the following line
                continue
            declared = line[start + 1:line.rfind('"')]
        elif declared is None and '"' in line and len(line.strip()) >= 64:
            declared = line.strip().strip('";')
    if declared is None or len(declared) != 64:
        sys.exit(f"{path}: cannot read the declared SHA256")

    entries = [(int(k, 16), int(m), int(w))
               for k, m, w in ENTRY_LINE.findall(text)]
    if not entries:
        sys.exit(f"{path}: no entries found")

    blob = b"".join(ENTRY.pack(key, move, weight, 0)
                    for key, move, weight in entries)
    digest = hashlib.sha256(blob).hexdigest()
    if digest != declared:
        sys.exit(f"{path}: the table does not match its declared digest\n"
                 f"  declared: {declared}\n  computed: {digest}")
    print(f"{path.name}: {len(entries)} entries, {len(blob)} bytes, "
          f"sha256 {digest[:16]}... -- matches the header")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate BBChess.Embedded_Book from a Polyglot book")
    parser.add_argument("book", metavar="BOOK", nargs="?")
    parser.add_argument("--out", metavar="FILE", default=str(UNIT))
    parser.add_argument("--verify-unit", action="store_true",
                        help="check the committed Ada unit against the "
                             "digest it declares (needs no .bin; this is what "
                             "CI runs)")
    parser.add_argument("--check", action="store_true",
                        help="fail if the committed unit is not current")
    args = parser.parse_args()

    if args.verify_unit and args.book in (None, "-"):
        return verify_unit(UNIT)
    if args.verify_unit:
        return verify_unit(Path(args.out) if args.book == "-" else UNIT)

    source = Path(args.book)
    if not source.is_file():
        sys.exit(f"{source} not found (see book/README.md)")
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    entries = read_entries(source)
    text = render(entries, source, digest)

    out = Path(args.out)
    if args.check:
        if not out.is_file():
            sys.exit(f"{out} does not exist")
        current = out.read_text(encoding="utf-8")
        if current != text:
            sys.exit(f"{out} is stale: regenerate with "
                     f"python3 scripts/gen_embedded_book.py {args.book}")
        print(f"embedded book is current ({len(entries)} entries, "
              f"sha256 {digest[:16]}...)")
        return 0

    out.write_text(text, encoding="utf-8")
    print(f"{out}: {len(entries)} entries, {len(text)} bytes of Ada, "
          f"from {source.name} (sha256 {digest[:16]}...)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Shared logic for the BabaChess opening-book sub-project.

One place for the three things every tool here needs:

  * parse a Polyglot .bin into records and check its structure,
  * walk the book from a set of seed positions, checking that every move it
    offers is legal in the position it is offered for,
  * collect the statistics the report prints.

Nothing here depends on the engine sources: python-chess provides the Polyglot
Zobrist hash, which is the same function `BBChess.Polyglot` implements and that
`--selftest` cross-checks.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterator

import chess
import chess.polyglot

ENTRY = struct.Struct(">QHHI")   # key, move, weight, learn
ENTRY_SIZE = ENTRY.size          # 16


@dataclass(frozen=True)
class Raw_Entry:
    key: int
    raw_move: int
    weight: int
    learn: int

    @property
    def to_square(self) -> int:
        return self.raw_move & 0x3F

    @property
    def from_square(self) -> int:
        return (self.raw_move >> 6) & 0x3F

    @property
    def promotion(self) -> int:
        """0 = none, else 1=knight 2=bishop 3=rook 4=queen.

        The 16-bit field is destination (6), origin (6) and promotion (3);
        bit 15 is unused, and unlike the UCI move encoding there is no piece
        field to check -- a book entry is valid for whatever position carries
        its key."""
        return (self.raw_move >> 12) & 0x7

    def to_move(self) -> chess.Move:
        promo = {1: chess.KNIGHT, 2: chess.BISHOP, 3: chess.ROOK, 4: chess.QUEEN}
        return chess.Move(self.from_square, self.to_square, promo.get(self.promotion))


def read_entries(path: str | Path) -> list[Raw_Entry]:
    """Read every record. Raises ValueError when the size is not a whole
    number of 16-byte entries."""
    data = Path(path).read_bytes()
    if len(data) % ENTRY_SIZE:
        raise ValueError(
            f"{path}: {len(data)} bytes is not a multiple of {ENTRY_SIZE}")
    return [Raw_Entry(*ENTRY.unpack_from(data, offset))
            for offset in range(0, len(data), ENTRY_SIZE)]


@dataclass
class Structure_Report:
    entries: int = 0
    keys: int = 0
    unsorted_at: int | None = None
    bad_fields: list[Raw_Entry] = field(default_factory=list)
    duplicate_moves: int = 0
    conflicting_moves: int = 0
    min_weight: int | None = None
    max_weight: int = 0

    @property
    def ok(self) -> bool:
        return (self.unsorted_at is None and not self.bad_fields
                and not self.duplicate_moves and not self.conflicting_moves)


def check_structure(entries: list[Raw_Entry]) -> Structure_Report:
    """Structural checks that need no position: sort order, field widths,
    duplicate or contradictory entries for one key."""
    report = Structure_Report(entries=len(entries))
    seen: dict[int, dict[int, int]] = {}
    previous_key = -1
    for index, entry in enumerate(entries):
        if entry.key < previous_key and report.unsorted_at is None:
            report.unsorted_at = index
        previous_key = entry.key

        # Bit-width sanity: the fields are extracted from fixed widths, so a
        # bad record shows up as a move whose squares or piece are impossible.
        if entry.from_square > 63 or entry.to_square > 63 \
                or entry.promotion > 4:
            report.bad_fields.append(entry)

        moves = seen.setdefault(entry.key, {})
        if entry.raw_move in moves:
            report.duplicate_moves += 1
            if moves[entry.raw_move] != entry.weight:
                report.conflicting_moves += 1
        else:
            moves[entry.raw_move] = entry.weight

        report.min_weight = entry.weight if report.min_weight is None \
            else min(report.min_weight, entry.weight)
        report.max_weight = max(report.max_weight, entry.weight)
    report.keys = len(seen)
    return report


@dataclass
class Walk_Report:
    positions: int = 0
    entries_seen: int = 0
    #  Distinct (key, move) pairs met: a position can be reached at several
    #  plies through transpositions, and counting occurrences would report
    #  more entries than the file holds.
    distinct: set = field(default_factory=set)
    illegal: list[str] = field(default_factory=list)
    max_depth: int = 0
    depth_entries: dict[int, int] = field(default_factory=dict)
    depth_positions: dict[int, int] = field(default_factory=dict)

    @property
    def ok(self) -> bool:
        return not self.illegal


def load_seeds(path: str | Path) -> list[chess.Board]:
    """Seed positions from an EPD/FEN file, one per line. Four-field EPD lines
    are accepted because python-chess fills in the missing counters."""
    boards = []
    for number, line in enumerate(Path(path).read_text().splitlines(), start=1):
        line = line.split(";")[0].strip()
        if not line or line.startswith("#"):
            continue
        try:
            boards.append(chess.Board(line))
        except ValueError as error:
            raise ValueError(f"{path}:{number}: {error}") from error
    return boards


def walk(entries: list[Raw_Entry], seeds: list[chess.Board],
         max_plies: int = 16, limit: int | None = None) -> Walk_Report:
    """Depth-first walk of every book line reachable from the seeds.

    For each reachable position it checks that every entry's move is legal
    there -- an entry is keyed by the position hash, so a move that does not
    fit means the entry was written for another position and would hand the
    search a wrong move.
    """
    by_key: dict[int, list[Raw_Entry]] = {}
    for entry in entries:
        by_key.setdefault(entry.key, []).append(entry)

    report = Walk_Report()
    seen_boards: set[str] = set()
    stack: list[tuple[chess.Board, int]] = [(board.copy(), 0) for board in seeds]
    while stack:
        if limit is not None and report.positions >= limit:
            break
        board, depth = stack.pop()
        key = chess.polyglot.zobrist_hash(board)
        report.positions += 1
        report.depth_positions[depth] = report.depth_positions.get(depth, 0) + 1
        report.max_depth = max(report.max_depth, depth)
        for entry in by_key.get(key, ()):
            report.entries_seen += 1
            report.distinct.add((entry.key, entry.raw_move))
            report.depth_entries[depth] = report.depth_entries.get(depth, 0) + 1
            move = entry.to_move()
            if not board.is_legal(move):
                if len(report.illegal) < 20:
                    report.illegal.append(f"{board.fen()} -> {move.uci()}")
                continue
            if depth >= max_plies:
                continue
            next_board = board.copy()
            next_board.push(move)
            fingerprint = next_board.fen()
            if fingerprint in seen_boards:
                continue
            seen_boards.add(fingerprint)
            stack.append((next_board, depth + 1))
    return report


def iter_keys(entries: list[Raw_Entry]) -> Iterator[tuple[int, list[Raw_Entry]]]:
    """Group entries by key, in file order (the file is sorted by key)."""
    current_key = None
    group: list[Raw_Entry] = []
    for entry in entries:
        if entry.key != current_key:
            if group:
                yield current_key, group
            current_key, group = entry.key, []
        group.append(entry)
    if group:
        yield current_key, group

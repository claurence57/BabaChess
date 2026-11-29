--
--  AdaChess-BB : legal move generation
--
--  Strategy (correctness first, optimization later):
--    1. generate every pseudo-legal move;
--    2. keep a move only when, after making it, the mover's own king is
--       not in check.
--
--  Castling gets explicit preconditions (path empty, king not in check,
--  king does not cross attacked squares) before it is generated.
--

with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Board;
use BBChess.Board;

with BBChess.Moves;
use BBChess.Moves;

package BBChess.Movegen is

   type Move_List is array (1 .. 256) of Move_Type;
   --  Move_List is only ever a scratch buffer: the generator fills Moves
   --  (1 .. Count) and every caller reads exactly that prefix, so the
   --  per-object default initialization (a 256-record zero fill on each
   --  declaration) is pure overhead on the hot search path. Suppressing it
   --  is safe because no element is read before it is written.
   pragma Suppress_Initialization (Move_List);

   procedure Generate_Legal_Moves
     (Position : in Position_Type;
      Moves    : out Move_List;
      Count    : out Natural)
     with Post => Count <= Moves'Length
                  and then
                    (for all I in 1 .. Count =>
                       Moves (I).From in Square_Type
                       and then Moves (I).To in Square_Type);
   -- Fill Moves (1..Count) with every legal move of the side to move.
   -- The squares of each move are in 0..63 by their own type; stating it
   -- here documents the generator's output domain (the exhaustive "every
   -- generated move is legal" re-check belongs to verification builds, not
   -- to the per-node path).

   procedure Generate_Legal_Moves
     (Position : in Position_Type;
      Moves    : out Move_List;
      Count    : out Natural;
      In_Check : out Boolean)
     with Post => Count <= Moves'Length
                  and then
                    (for all I in 1 .. Count =>
                       Moves (I).From in Square_Type
                       and then Moves (I).To in Square_Type);
   -- Same, also reporting whether the side to move is in check (computed
   -- anyway by the generator, so this avoids a second check test).

   procedure Generate_Legal_Tactical_Moves
     (Position : in Position_Type;
      Moves    : out Move_List;
      Count    : out Natural)
     with Post => Count <= Moves'Length
                  and then
                    (for all I in 1 .. Count =>
                       Moves (I).From in Square_Type
                       and then Moves (I).To in Square_Type);
   -- Fill Moves with the legal tactical moves only (captures, en passant,
   -- promotions). Cheaper than the full generator: used by quiescence.

   procedure Generate_Legal_Tactical_Moves
     (Position : in Position_Type;
      Moves    : out Move_List;
      Count    : out Natural;
      Not_In_Check : in Boolean)
     with Post => Count <= Moves'Length
                  and then
                    (for all I in 1 .. Count =>
                       Moves (I).From in Square_Type
                       and then Moves (I).To in Square_Type);
   -- Same, but the caller asserts the side to move is not in check, so the
   -- generator skips the check-detection lookup. Callers must have actually
   -- established it (an incorrect guess would generate illegal evasions).

   function King_In_Check (Position : in Position_Type; Color : in Color_Type)
     return Boolean;
   -- True when the king of the given color is attacked by the opponent.

   function Gives_Check (Position : in Position_Type;
                         Move     : in Move_Type) return Boolean;
   -- True when applying Move (a pseudo-legal move of the side to move) leaves
   -- the OPPONENT's king in check. Computed without mutating the position
   -- (direct check, discovered check, and the special cases through a
   -- make/unmake round-trip), so it can be called on candidate moves in the
   -- pruning and quiescence paths. The move need not be legal: an illegal
   -- move simply reports whether it would give check, which is what the
   -- callers compare against the make/unmake reference.

   function Is_Attacked (Position : in Position_Type;
                         Square   : in Square_Type;
                         By       : in Color_Type) return Boolean;
   -- True when Square is attacked by any piece of color By.

   function Pin_Mask (Position : in Position_Type; Color : in Color_Type)
     return Bitboard;
   -- Bitboard of the pieces of Color that are absolutely pinned: they stand
   -- between their own king and an enemy slider of matching direction, so
   -- they cannot legally move off the pin line.

   function Is_Legal (Position : in Position_Type; Move : in Move_Type)
     return Boolean;
   --  Validated external API: True exactly when Move belongs to the legal
   --  move list of Position. This generates the whole list, so it is the
   --  entry point for untrusted input (a move built by a test, a book entry,
   --  a GUI), never for the search: the search plays moves straight out of
   --  the generator, whose output is legal by construction. The text-level
   --  counterpart is BBChess.Notation.From_String.

   --  Hot helpers: inline the wrappers into the move generator and search.
   pragma Inline (King_In_Check);
   pragma Inline (Is_Attacked);
   pragma Inline (Pin_Mask);

end BBChess.Movegen;

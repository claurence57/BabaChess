--
--  AdaChess-BB : FEN loading
--
--  Minimal FEN parser used to set a Position from its Forsyth-Edwards
--  notation: the perft suite, the "position fen" command and the tests.
--

with BBChess.Board;
use BBChess.Board;

with BBChess.Hash;

with BBChess.Eval;

package BBChess.Fen is

   procedure Load (Position : out Position_Type; Text : in String)
     with Post =>
       --  The loaded position is structurally coherent (exactly one king
       --  per colour, coherent board state and castling rights) and its
       --  derived state agrees with the placement: the stored key is the
       --  Zobrist hash of the position and the stored material the full
       --  recompute. Make_Move maintains both incrementally; this
       --  postcondition is the load-time anchor of that invariant.
       Position_Coherent (Position)
       and then BBChess.Hash.Compute (Position) = Hash_Key (Position)
       and then BBChess.Eval.Compute_Material (Position)
                  = Material (Position);
   -- Parse a strict six-field FEN into Position. Every malformed field raises
   -- Constraint_Error with the field number and the rejected value: the side
   -- to move is exactly "w" or "b", castling is "-" or a subset of KQkq
   -- without duplicates, and both clocks are decimal numbers in range. Two
   -- documented normalisations remain: a castling right whose king or rook is
   -- not on its home square is dropped, and a syntactically valid but
   -- unusable en-passant target (wrong rank for the side to move, no pawn to
   -- capture) yields no target. Illegal positions are also rejected: exactly
   -- one king per side, plausible material, and the side not to move must not
   -- be in check.

   function To_String (Position : in Position_Type) return String;
   -- Six-field FEN of Position, the inverse of Load: castling rights and the
   -- en-passant square come from the record, the halfmove and fullmove clocks
   -- from their fields. Load (To_String (P)) reproduces P.

end BBChess.Fen;

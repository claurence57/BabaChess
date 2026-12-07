--
--  AdaChess-BB : moves and make/unmake
--
--  A move is stored as a small record. Special moves are encoded through
--  the Flag field plus (for promotions) the Promotion field. Make/Unmake
--  keep the position as a plain snapshot: each Make returns an Undo_Info
--  that fully restores the previous state when passed back to Unmake.
--  This makes the position trivially copyable (useful for perft, search
--  and FEN handling).
--
--  Boundary between the fast path and validated input:
--    * Make_Move / Unmake_Move are the fast internal primitives of the
--      search. They carry the structural and domain contracts below, NOT a
--      legality check: the search plays moves straight from BBChess.Movegen,
--      which guarantees legality, so re-verifying here would cost the hot
--      path one move generation per node.
--    * Callers holding a move from untrusted input (UCI text, a book entry,
--      a test) must validate it first: BBChess.Movegen.Is_Legal checks one
--      move against the full legal list, and BBChess.Notation.From_String is
--      its text-level counterpart -- the path the UCI "position ... moves"
--      handler already takes.
--

with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Board;
use BBChess.Board;

package BBChess.Moves is

   type Move_Flag_Type is
     (Quiet,
      Double_Push,
      En_Passant,
      King_Side_Castle,
      Queen_Side_Castle,
      Promotion);

   type Move_Type is
      record
         From      : Square_Type := 0;
         To        : Square_Type := 0;
         Piece     : Piece_Type := White_Pawn;
         Promotion : Piece_Type := White_Pawn;   -- valid when Flag = Promotion
         Flag      : Move_Flag_Type := Quiet;
      end record;

   Empty_Move : constant Move_Type := (others => <>);

   -- Compact 32-bit encoding of a move (transposition table storage). The
   -- layout is: from 6, to 6, piece 4, promotion 4, flag 3. Empty_Move
   -- packs to 0.
   type Packed_Move is mod 2 ** 32;
   function Pack_Move (Move : in Move_Type) return Packed_Move;
   function Unpack_Move (Value : in Packed_Move) return Move_Type;

   type Undo_Info is
      record
         Captured        : Piece_Type := White_Pawn;
         Has_Captured    : Boolean := False;
         Captured_Square : Square_Type := 0;
         En_Passant      : En_Passant_Type := Ep_None;
         Castle          : Castle_Rights_Type;
         Halfmove        : Natural := 0;
         Fullmove        : Positive := 1;
         Key             : Bitboard := 0;
         Material        : Integer := 0;
      end record;
   --  Make_Move assigns every field of Undo before returning and Unmake_Move
   --  only reads it afterwards, so the per-object default initialization of
   --  this 36-byte record is pure overhead on the hot search path.
   pragma Suppress_Initialization (Undo_Info);

   procedure Make_Move
     (Position : in out Position_Type;
      Move      : in Move_Type;
      Undo      : out Undo_Info)
   with
     Pre =>
       --  The move is applied to a board it actually belongs to: the origin
       --  square holds the piece the move carries, the destination is not
       --  occupied by a friendly piece, and the two squares differ. This is
       --  the structural part of "pseudo-legal"; the geometric part (path
       --  clearance, castling, check evasion) is deliberately not re-checked
       --  here because that would require the move generator, which depends
       --  on this package. It is NOT required that Color (Move.Piece) be
       --  the side to move: the self tests legitimately play an off-turn
       --  move to exercise castling-right updates.
       Move.From /= Move.To
       and then (Piece_Board (Position, Move.Piece) and Bit (Move.From)) /= 0
       and then (Color_Board (Position, Color (Move.Piece))
                 and Bit (Move.To)) = 0
       --  The en-passant flag must match the target the position carries.
       --  This clause reads Position, which the body mutates (it resets
       --  En_Passant), and GNAT evaluates Contract_Cases after the body, so
       --  it belongs here in the precondition, checked on entry.
       and then (if Move.Flag = En_Passant then
                   Kind (Move.Piece) = Pawn
                   and then Position.En_Passant = En_Passant_Type (Move.To)),
     Contract_Cases =>
       --  Domain coherence of the flag, stated per case. Only Move (an in
       --  parameter) is read: GNAT 13 evaluates contract cases after the
       --  body, so the state of Position is not the entry state there.
       (Move.Flag = Promotion =>
           Kind (Move.Piece) = Pawn
           and then Color (Move.Promotion) = Color (Move.Piece)
           and then Kind (Move.Promotion) in Knight | Bishop | Rook | Queen,
        Move.Flag = Double_Push =>
           Kind (Move.Piece) = Pawn,
        (Move.Flag in King_Side_Castle | Queen_Side_Castle) =>
           Kind (Move.Piece) = King,
        others => True),
     Post =>
       --  Cheap O(1) coherence: the mover's side flipped, the (possibly
       --  promoted) piece stands on the destination and the origin was
       --  vacated by the mover's colour. The full Invariant_Holds is far
       --  more expensive and stays in the tests; these checks stay near
       --  free so the checked builds (SPRT) keep them.
       Position.Side = Opposite (Color (Move.Piece))
       and then not Is_Empty (Position, Move.To)
       and then (Piece_Board
                   (Position,
                    (if Move.Flag = Promotion
                     then Move.Promotion else Move.Piece))
                 and Bit (Move.To)) /= 0
       and then (Color_Board (Position, Color (Move.Piece))
                 and Bit (Move.From)) = 0
       --  Clocks follow the fifty-move rule and the full-move counter. Undo
       --  carries the pre-move values, so these cost a load and a compare.
       and then (if Kind (Move.Piece) = Pawn or else Undo.Has_Captured
                 then Halfmove (Position) = 0
                 else Halfmove (Position) = Undo.Halfmove + 1)
       and then (if Color (Move.Piece) = Black
                 then Fullmove (Position) = Undo.Fullmove + 1
                 else Fullmove (Position) = Undo.Fullmove);
   -- Apply Move to Position (moving side = Color (Move.Piece)). Undo holds
   -- enough data for Unmake_Move to restore Position exactly.

   procedure Unmake_Move
     (Position : in out Position_Type;
      Move      : in Move_Type;
      Undo      : in Undo_Info)
   with
     Pre =>
       --  Unmake only ever undoes the immediately preceding Make_Move: the
       --  side to move is therefore the opponent of the mover (it was flipped
       --  by Make_Move) and the destination still holds the piece that was
       --  placed there.
       Move.From /= Move.To
       and then Position.Side = Opposite (Color (Move.Piece))
       and then (Occupancy (Position) and Bit (Move.To)) /= 0,
     Post =>
       --  Cheap O(1) coherence: the mover's side is back, the moving piece
       --  stands on its origin again and a captured piece (if any) is back
       --  on its square. The derived tuple is restored from Undo, so the
       --  incremental update is checked to cancel exactly: the key and the
       --  material total must equal the values recorded at Make_Move time.
       Position.Side = Color (Move.Piece)
       and then not Is_Empty (Position, Move.From)
       and then (Piece_Board (Position, Move.Piece)
                 and Bit (Move.From)) /= 0
       and then (if Undo.Has_Captured
                 then not Is_Empty (Position, Undo.Captured_Square))
       and then Hash_Key (Position) = Undo.Key
       and then Material (Position) = Undo.Material
       and then Halfmove (Position) = Undo.Halfmove
       and then Fullmove (Position) = Undo.Fullmove;
   -- Restore Position to the state it had before Make_Move (Position, Move, Undo).

   function Start_Position return Position_Type;
   -- The standard chess starting position (all castle rights, no en-passant).

private

   -- Rook origin/destination squares used when castling.
   function Rook_From (Side : in Color_Type; Flag : in Move_Flag_Type)
     return Square_Type;
   function Rook_To (Side : in Color_Type; Flag : in Move_Flag_Type)
     return Square_Type;

end BBChess.Moves;

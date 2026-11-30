--
--  BabaChess : self tests (position)
--
--  Zobrist keys, packed moves, FEN parsing and en-passant rules.
--
--  A child of BBChess.Self_Tests: the parent runs the domains in order and
--  reports the shared tally; each check goes through BBChess.Test_Harness.
--

with Ada.Text_IO;



with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Board;
use BBChess.Board;


with BBChess.Moves;
use BBChess.Moves;

with BBChess.Movegen;
use BBChess.Movegen;

with BBChess.Fen;
use BBChess.Fen;


with BBChess.Eval;
use BBChess.Eval;





with BBChess.Hash;
use BBChess.Hash;




with BBChess.Test_Harness;

with BBChess.Switches;
use BBChess.Switches;

package body BBChess.Self_Tests.Position is

   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

   procedure Test_Zobrist is
   begin
      -- Incremental Zobrist: after every real move (with keys enabled), the
      -- incrementally maintained Position.Key must equal the full recompute.
      -- This exercises castling, captures, en passant and promotions.
      declare
         P     : Position_Type;
         U     : Undo_Info;
         Moves : Move_List;
         Count : Natural;
         Bad   : Boolean := False;
      begin
         Load (P, "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1");
         Set_Keys_Enabled (On);
         for Step in 1 .. 40 loop
            if Hash.Compute (P) /= Hash_Key (P) then
               Bad := True;
               exit;
            end if;
            if Compute_Material (P) /= Material (P) then
               Bad := True;
               exit;
            end if;
            Generate_Legal_Moves (P, Moves, Count);
            exit when Count = 0;
            Make_Move (P, Moves (1 + (Step * 7) mod Count), U);
         end loop;
         Set_Keys_Enabled (Off);
         Assert (not Bad, "incremental Zobrist diverged from Compute");
      end;

      Ada.Text_IO.Put_Line ("incremental Zobrist OK");
   end Test_Zobrist;

   procedure Test_Incremental_Walk is
      --  Property test of the incremental state, over several positions.
      --  The walk plays a pseudo-random legal move per step and checks, after
      --  every Make_Move, that the derived state equals a full recompute and
      --  that the position is still structurally coherent; it then unmakes
      --  every move in reverse order and checks that each unmake restores
      --  the tuple its Undo_Info saved. A missed XOR on a rare move (castling,
      --  en passant, a promotion capture) breaks here, in a few hundred moves,
      --  where hand-picked positions would have to guess the exact move order.
      Steps : constant := 120;
      Bad   : Boolean := False;

      procedure Walk (Index : in Positive; Fen : in String) is
         P       : Position_Type;
         U       : Undo_Info;
         Moves   : Move_List;
         Count   : Natural;
         Depth   : Natural := 0;
         Stack_M : array (1 .. Steps) of Move_Type;
         Stack_U : array (1 .. Steps) of Undo_Info;
      begin
         Load (P, Fen);
         for Step in 1 .. Steps loop
            Generate_Legal_Moves (P, Moves, Count);
            exit when Count = 0;
            declare
               Mv : constant Move_Type :=
                 Moves (1 + (Step * 13 + Index * 7) mod Count);
            begin
               Make_Move (P, Mv, U);
               Stack_M (Step) := Mv;
               Stack_U (Step) := U;
               Depth := Step;
               if not Position_Coherent (P)
                 or else Hash.Compute (P) /= Hash_Key (P)
                 or else Compute_Material (P) /= Material (P)
               then
                  Ada.Text_IO.Put_Line
                    ("  incremental state broken after move"
                     & Natural'Image (Step) & " of position"
                     & Positive'Image (Index));
                  Bad := True;
                  exit;
               end if;
            end;
         end loop;

         --  Unwind. Unmake_Move restores the derived tuple from Undo, so the
         --  comparison checks that the incremental update cancels exactly.
         for Step in reverse 1 .. Depth loop
            Unmake_Move (P, Stack_M (Step), Stack_U (Step));
            if Hash_Key (P) /= Stack_U (Step).Key
              or else Material (P) /= Stack_U (Step).Material
              or else Halfmove (P) /= Stack_U (Step).Halfmove
              or else Fullmove (P) /= Stack_U (Step).Fullmove
            then
               Ada.Text_IO.Put_Line
                 ("  unmake restored the wrong tuple at move"
                  & Natural'Image (Step) & " of position"
                  & Positive'Image (Index));
               Bad := True;
               exit;
            end if;
         end loop;

         --  Back at the loaded position: the state must be the one Load built.
         if not Bad then
            if not Position_Coherent (P)
              or else Hash.Compute (P) /= Hash_Key (P)
              or else Compute_Material (P) /= Material (P)
            then
               Ada.Text_IO.Put_Line
                 ("  position" & Positive'Image (Index)
                  & " does not round-trip back to its loaded state");
               Bad := True;
            end if;
         end if;
      end Walk;

   begin
      Set_Keys_Enabled (On);
      Walk (1, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1");
      Walk (2, "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1");
      Walk (3, "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1");
      Walk (4, "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1");
      Walk (5, "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NPPP/RNBQK2R w KQ - 0 1");
      Walk (6, "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1");
      Walk (7, "8/8/8/8/8/8/6k1/4K2R w K - 0 1");
      Walk (8, "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1");
      Set_Keys_Enabled (Off);
      Assert (not Bad,
              "incremental state survives random legal walks (8 positions)");
      Ada.Text_IO.Put_Line ("incremental walk OK");
   end Test_Incremental_Walk;

   procedure Test_Packed_Moves is
   begin
      -- Packed move round-trip (transposition table encoding).
      declare
         P     : Position_Type;
         Moves : Move_List;
         Count : Natural;
         Ok    : Boolean := True;
      begin
         Load (P, "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1");
         Generate_Legal_Moves (P, Moves, Count);
         for I in 1 .. Count loop
            if Unpack_Move (Pack_Move (Moves (I))) /= Moves (I) then
               Ok := False;
               exit;
            end if;
         end loop;
         Assert (Ok, "packed move round-trip failed");
      end;

      Ada.Text_IO.Put_Line ("packed move round-trip OK");
   end Test_Packed_Moves;

   procedure Test_Fen_Validation is
   begin
      -- Illegal FENs must be rejected at load time, in particular a position
      -- that leaves the side not to move in check (a capturable king would
      -- otherwise crash the search when it looks for a missing king).
      declare
         P        : Position_Type;
         Rejected : Boolean := False;
      begin
         begin
            Load (P, "7k/8/8/8/8/8/8/K6R w - - 0 1");   -- Black king in check
         exception
            when Constraint_Error => Rejected := True;
         end;
         Assert (Rejected, "FEN leaving the side not to move in check must be rejected");

         Rejected := False;
         begin
            Load (P, "8/8/8/8/8/8/8/K7 w - - 0 1");    -- missing Black king
         exception
            when Constraint_Error => Rejected := True;
         end;
         Assert (Rejected, "FEN without one king per side must be rejected");
      end;

      -- To_String is the inverse of Load: castling rights, both colours and a
      -- full board survive the round trip, and the reloaded position has the
      -- same Zobrist key.
      declare
         P, Q : Position_Type;
         F    : constant String :=
           "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1";
      begin
         Load (P, F);
         Assert (To_String (P) = F, "FEN round-trip must reproduce the string");
         Load (Q, To_String (P));
         Assert (Hash_Key (Q) = Hash_Key (P) and then Q.Side = P.Side
                 and then Q.Castle = P.Castle,
                 "FEN round-trip must reload the same position");
      end;

      -- The en-passant square is written back (it is a real FEN field here).
      declare
         P : Position_Type;
      begin
         Load (P, "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1");
         Assert (To_String (P) = "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1",
                 "FEN round-trip must keep the en-passant square");
      end;

      Ada.Text_IO.Put_Line ("FEN validation OK");
   end Test_Fen_Validation;

   procedure Test_Fen_Strict is
      P : Position_Type;

      procedure Must_Reject (Bad : in String; Message : in String) is
         Rejected : Boolean := False;
      begin
         begin
            Load (P, Bad);
         exception
            when Constraint_Error => Rejected := True;
         end;
         Assert (Rejected, Message);
      end Must_Reject;
   begin
      --  Field 2: the side to move is exactly "w" or "b".
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 x - - 0 1",
                   "FEN side 'x' must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 W - - 0 1",
                   "FEN side 'W' must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 - - 0 1",
                   "FEN with a missing side field must be rejected");

      --  Field 3: castling is "-" or a subset of KQkq without duplicates.
      Must_Reject ("r3k2r/8/8/8/8/8/8/R3K2R w KQx - 0 1",
                   "FEN castling 'KQx' must be rejected");
      Must_Reject ("r3k2r/8/8/8/8/8/8/R3K2R w KK - 0 1",
                   "FEN castling 'KK' must be rejected");
      Must_Reject ("r3k2r/8/8/8/8/8/8/R3K2R w -K - 0 1",
                   "FEN castling '-K' must be rejected");

      --  Fields 5 and 6: decimal counters, in range, without overflow.
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - -1 1",
                   "FEN halfmove '-1' must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - abc 1",
                   "FEN halfmove 'abc' must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - 1_0 1",
                   "FEN halfmove '1_0' must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - 99999999999999999999 1",
                   "FEN halfmove overflow must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - 0 0",
                   "FEN fullmove 0 must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - 0 -2",
                   "FEN fullmove '-2' must be rejected");
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - 0",
                   "FEN with a missing fullmove field must be rejected");

      --  Exactly six fields: a seventh is malformed.
      Must_Reject ("4k3/8/8/8/8/8/8/4K3 w - - 0 1 extra",
                   "a seventh FEN field must be rejected");

      --  Board controls (already strict, must stay so).
      Must_Reject ("9k/8/8/8/8/8/8/K7 w - - 0 1",
                   "a rank over eight squares must be rejected");
      Must_Reject ("6k/8/8/8/8/8/8/K7 w - - 0 1",
                   "a short rank must be rejected");

      --  Controls: valid FENs still load, including all castling rights, a
      --  real en-passant target and large counters.
      Load (P, "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1");
      Assert (P.Castle (White, King_Side) and P.Castle (White, Queen_Side)
              and P.Castle (Black, King_Side) and P.Castle (Black, Queen_Side),
              "KQkq still sets all four rights");
      Load (P, "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1");
      Assert (P.En_Passant = 43, "a valid ep target still loads");
      Load (P,
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR"
            & " w KQkq - 999999999 2147483647");
      Assert (Halfmove (P) = 999_999_999 and then Fullmove (P) = 2_147_483_647,
              "large counters still load");

      --  Round trips: Load (To_String (P)) reproduces the position and the
      --  string for promotion and large-counter positions.
      declare
         F : constant String :=
           "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8";
      begin
         Load (P, F);
         Assert (To_String (P) = F, "a promotion FEN round-trips");
      end;
      declare
         F : constant String :=
           "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR"
           & " w KQkq - 999999999 2147483647";
         Q : Position_Type;
      begin
         Load (P, F);
         Load (Q, To_String (P));
         Assert (To_String (P) = F and then Hash_Key (Q) = Hash_Key (P)
                 and then Halfmove (Q) = Halfmove (P)
                 and then Fullmove (Q) = Fullmove (P),
                 "large counters round-trip");
      end;

      Ada.Text_IO.Put_Line ("strict FEN OK");
   end Test_Fen_Strict;

   procedure Test_Ep_Fen is
   begin
      -- En-passant FEN field validation: a syntactically malformed field is
      -- rejected like any other (the strict parser names field 4); a
      -- syntactically valid target is only kept when it matches the side to
      -- move and an enemy pawn actually sits behind it, and every merely
      -- unusable target is normalised to "no en-passant" instead of yielding
      -- an inconsistent position.
      declare
         P : Position_Type;
      begin
         -- Valid: White to move, black pawn on d5, ep target d6.
         Load (P, "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1");
         Assert (P.En_Passant = 43, "valid ep d6 must be kept (square 43)");

         -- Wrong rank for the side to move: d3 with White to move.
         Load (P, "4k3/8/8/3pP3/8/8/8/4K3 w - d3 0 1");
         Assert (P.En_Passant = -1, "ep on the wrong rank must be rejected");

         -- Junk file: rejected at load time, like any other malformed field.
         declare
            Rejected : Boolean := False;
         begin
            begin
               Load (P, "4k3/8/8/3pP3/8/8/8/4K3 w - x6 0 1");
            exception
               when Constraint_Error => Rejected := True;
            end;
            Assert (Rejected, "ep with a junk file must be rejected");
         end;

         -- No enemy pawn behind the target (only a White pawn on e5).
         Load (P, "4k3/8/8/4P3/8/8/8/4K3 w - d6 0 1");
         Assert (P.En_Passant = -1, "ep without a pawn to capture must be rejected");

         --  A pawn stands behind the target but no pawn of the side to move can
         --  capture on it: the square is unusable and must be dropped, or it
         --  would split the key from the same position reached by a move.
         Load (P, "4k3/8/8/3p4/8/8/8/4K3 w - d6 0 1");
         Assert (P.En_Passant = -1,
                 "ep no pawn can use must be dropped on load");

         -- Black to move: a valid target is on rank 3, captured pawn on rank 4.
         Load (P, "4k3/8/8/8/3Pp3/8/8/4K3 b - d3 0 1");
         Assert (P.En_Passant = 19, "valid ep d3 (Black) must be kept (square 19)");
      end;

      Ada.Text_IO.Put_Line ("en-passant FEN validation OK");
   end Test_Ep_Fen;

   procedure Test_Ep_Arithmetic is
   begin
      -- En-passant capture arithmetic: the captured pawn is read from the
      -- square directly behind the target. Exercise a legal capture and its
      -- undo (the computed square is a valid index and the board is restored).
      declare
         P          : Position_Type;
         U          : Undo_Info;
         M          : constant Move_Type :=
           (From => 36, To => 43, Piece => White_Pawn,
            Promotion => White_Pawn, Flag => En_Passant);
         Occ_Before : Bitboard;
      begin
         Load (P, "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1");
         Occ_Before := Occupancy (P);
         Make_Move (P, M, U);
         Assert (U.Has_Captured and then Kind (U.Captured) = Pawn,
                 "ep capture must record a captured pawn");
         Assert (U.Captured_Square = 35,
                 "ep capture must take the pawn on d5 (square 35)");
         Assert (Is_Empty (P, 35) and then Is_Empty (P, 36),
                 "ep capture must clear d5 (pawn) and e5 (mover)");
         Assert (not Is_Empty (P, 43), "ep capture must land the pawn on d6");

         Unmake_Move (P, M, U);
         Assert (Occupancy (P) = Occ_Before,
                 "ep unmake must restore the occupancy");
      end;

      Ada.Text_IO.Put_Line ("en-passant arithmetic OK");
   end Test_Ep_Arithmetic;

   procedure Run is
   begin
      Test_Zobrist;
      Test_Incremental_Walk;
      Test_Packed_Moves;
      Test_Fen_Validation;
      Test_Fen_Strict;
      Test_Ep_Fen;
      Test_Ep_Arithmetic;
   end Run;

end BBChess.Self_Tests.Position;

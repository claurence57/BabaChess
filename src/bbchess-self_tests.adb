--
--  BabaChess : self tests (body)
--
--  Split by domain (perft, Zobrist, FEN, SEE, Polyglot, search, ...) so a
--  failure in one area no longer masks every later check. Each check is
--  recorded by BBChess.Test_Harness; Run reports the final tally and sets a
--  non-zero exit status when at least one check failed.
--

with Ada.Text_IO;
with Ada.Assertions;
with Ada.Real_Time;
with Ada.Command_Line;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Directories;
with Ada.Environment_Variables;

use Ada.Real_Time;

with Interfaces;
use Interfaces;

with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Board;
use BBChess.Board;

with BBChess.Attacks;
use BBChess.Attacks;

with BBChess.Moves;
use BBChess.Moves;

with BBChess.Movegen;
use BBChess.Movegen;

with BBChess.Fen;
use BBChess.Fen;

with BBChess.Perft;
use BBChess.Perft;

with BBChess.Eval;
use BBChess.Eval;
with BBChess.Eval.Tables;

with BBChess.See;
use BBChess.See;

with BBChess.Search;
use BBChess.Search;

with BBChess.Syzygy;
use BBChess.Syzygy;

with BBChess.Clocks;
use BBChess.Clocks;

with BBChess.Hash;
use BBChess.Hash;

with BBChess.Polyglot;
use BBChess.Polyglot;

with BBChess.Text;
use BBChess.Text;

with BBChess.Notation;

with BBChess.Test_Harness;

with BBChess.Protocol.Self_Tests;

package body BBChess.Self_Tests is

   --  Every check goes through the shared harness: a failure is recorded and
   --  printed, but the run continues (no more "first failure masks the rest").
   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

   ----------------------------
   --  Board primitives      --
   ----------------------------

   procedure Test_Board_Primitives is
      Position : Position_Type;
   begin
      -- Bitboard / square mapping primitives, exhaustively over 64 squares.
      Assert (Popcount (Bit (3) or Bit (40)) = 2, "popcount of two bits");
      for S in Square_Type loop
         Assert (Bit (S) = Bitboard (2 ** S)
                   and then Popcount (Bit (S)) = 1
                   and then Lowest_Bit (Bit (S)) = S
                   and then File_Of (S) = S mod 8
                   and then Rank_Of (S) = S / 8,
                 "each square must have its exact bit, file and rank");
      end loop;

      -- Valid mutations preserve every piece/occupancy view.
      declare
         P     : Position_Type;
         Piece : Piece_Type;
      begin
         Assert (Invariant_Holds (P), "the default board must be coherent");
         Put_Piece (P, White_Rook, 0);
         Assert (Invariant_Holds (P), "Put_Piece must preserve coherence");
         Assert (Piece_At (P, 0, Piece) and then Piece = White_Rook,
                 "Put_Piece must expose the inserted piece");
         Assert (Popcount (Occupancy (P)) = 1
                   and then Popcount (Color_Board (P, White)) = 1,
                 "Put_Piece must update both occupancies");
         Put_Piece (P, Black_Pawn, 9);
         Assert (Invariant_Holds (P), "a second insertion must preserve coherence");
         Move_Piece (P, White_Rook, 0, 1);
         Assert (Invariant_Holds (P), "Move_Piece must preserve coherence");
         Assert (Is_Empty (P, 0)
                   and then Piece_At (P, 1, Piece) and then Piece = White_Rook,
                 "Move_Piece must move the source piece");
         Assert (Popcount (Occupancy (P)) = 2
                   and then Popcount (Color_Board (P, White)) = 1
                   and then Popcount (Color_Board (P, Black)) = 1,
                 "Move_Piece must preserve occupancy counts");
         Remove_Piece (P, White_Rook, 1);
         Assert (Invariant_Holds (P), "Remove_Piece must preserve coherence");
         Assert (not Piece_At (P, 1, Piece),
                 "an emptied square must not expose its stale square-map entry");
         Remove_Piece (P, Black_Pawn, 9);
         Assert (Invariant_Holds (P), "the emptied board must be coherent");
         Assert (Occupancy (P) = 0
                   and then Color_Board (P, White) = 0
                   and then Color_Board (P, Black) = 0,
                 "Remove_Piece must clear every occupancy");
      end;

#if ASSERTS then
      -- Contract violations are exercised only where -gnata enables the
      -- public preconditions. Calling them with checks suppressed would be
      -- invalid execution, not a meaningful release-mode test.
      declare
         P : Position_Type;
      begin
         Put_Piece (P, White_Rook, 0);
         begin
            Put_Piece (P, Black_Pawn, 0);
            Assert (False, "Put_Piece must reject an occupied square");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Put_Piece occupied-square precondition");
         end;
      end;

      declare
         P : Position_Type;
      begin
         Put_Piece (P, White_Rook, 0);
         begin
            Remove_Piece (P, White_Queen, 0);
            Assert (False, "Remove_Piece must reject the wrong piece");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Remove_Piece wrong-piece precondition");
         end;
      end;

      declare
         P : Position_Type;
      begin
         Put_Piece (P, White_Rook, 0);
         Put_Piece (P, Black_Pawn, 1);
         begin
            Move_Piece (P, White_Rook, 0, 1);
            Assert (False, "Move_Piece must reject an occupied destination");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Move_Piece destination precondition");
         end;
      end;

      declare
         P : Position_Type;
      begin
         Put_Piece (P, White_Rook, 0);
         begin
            Move_Piece (P, White_Knight, 0, 1);
            Assert (False, "Move_Piece must reject the wrong source piece");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Move_Piece source-piece precondition");
         end;
         begin
            Move_Piece (P, White_Rook, 0, 0);
            Assert (False, "Move_Piece must reject identical squares");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Move_Piece distinct-squares precondition");
         end;
      end;

      declare
         P : Position_Type;
      begin
         begin
            P.En_Passant := En_Passant_Type (Integer'Value ("64"));
            Assert (Invariant_Holds (P), "invalid EP assignment must not corrupt the board");
            Assert (False, "En_Passant must reject values outside -1 .. 63");
         exception
            when Constraint_Error =>
               Assert (True, "En_Passant bounded-domain check");
         end;
      end;

      begin
         declare
            Unused : constant Square_Type := Lowest_Bit (0);
         begin
            Assert (False, "Lowest_Bit must reject an empty bitboard");
         end;
      exception
         when Ada.Assertions.Assertion_Error =>
            Assert (True, "Lowest_Bit nonzero precondition");
         when others =>
            Assert (False, "Lowest_Bit(0) must raise Assertion_Error");
      end;

#end if;

      -- Occupancy helpers.
      for S in 8 .. 15 loop
         Put_Piece (Position, White_Pawn, S);
      end loop;
      for S in 48 .. 55 loop
         Put_Piece (Position, Black_Pawn, S);
      end loop;
      Put_Piece (Position, White_Rook, 0);
      Put_Piece (Position, Black_King, 60);
      Assert (Popcount (Color_Board (Position, White)) = 9, "9 white pieces expected");
      Assert (Popcount (Color_Board (Position, Black)) = 9, "9 black pieces expected");
      Assert (Popcount (Occupancy (Position)) = 18, "18 pieces in total");
      Assert (not Is_Empty (Position, 0), "a1 must be occupied");
      Assert (Is_Empty (Position, 1), "b1 must be empty");

      -- Attack tables.
      Assert (Popcount (Knight_Attacks (0)) = 2, "knight on a1 attacks 2 squares");
      Assert (Popcount (Knight_Attacks (1)) = 3, "knight on b1 attacks 3 squares");
      Assert (Popcount (Knight_Attacks (27)) = 8, "knight on d4 attacks 8 squares");
      Assert (Popcount (King_Attacks (0)) = 3, "king on a1 attacks 3 squares");

      -- Between / Line tables (a1 = 0, b2 = 9, a2 = 8, a4 = 24, h8 = 63).
      Assert (Between (0, 24) = (Bit (8) or Bit (16)),
              "between a1 and a4");
      Assert (Between (0, 63) = (Bit (9) or Bit (18) or Bit (27)
                                 or Bit (36) or Bit (45) or Bit (54)),
              "between a1 and h8");
      Assert (Between (0, 10) = 0, "non-aligned squares have no between");
      Assert (Line (0, 56) = (Bit (0) or Bit (8) or Bit (16) or Bit (24)
                              or Bit (32) or Bit (40) or Bit (48) or Bit (56)),
              "line a1-a8 is the a-file");
      Assert ((Line (0, 63) and Bit (9)) /= 0, "line a1-h8 contains b2");
      Assert (Line (0, 10) = 0, "non-aligned squares have no line");
      Assert (File_A_BB = (Bit (0) or Bit (8) or Bit (16) or Bit (24)
                           or Bit (32) or Bit (40) or Bit (48) or Bit (56)),
              "file A mask");
      Assert ((File_A_BB and File_H_BB) = 0, "file A and H are disjoint");
      Assert (Popcount (King_Attacks (27)) = 8, "king on d4 attacks 8 squares");
      Assert (Popcount (Pawn_Attacks (White, 8)) = 1, "white pawn on a2 attacks 1");
      Assert (Pawn_Attacks (White, 8) = Bit (17), "white pawn on a2 attacks b3");
      Assert (Pawn_Attacks (Black, 48) = Bit (41), "black pawn on a7 attacks b6");

      Assert (Popcount (Rook_Attacks (0, 0)) = 14, "rook on a1 attacks 14 squares");
      Assert (Popcount (Rook_Attacks (27, 0)) = 14, "rook on d4 attacks 14 squares");
      Assert (Popcount (Bishop_Attacks (0, 0)) = 7, "bishop on a1 attacks 7 squares");
      Assert (Popcount (Bishop_Attacks (27, 0)) = 13, "bishop on d4 attacks 13 squares");
      Assert (Popcount (Queen_Attacks (27, 0)) = 27, "queen on d4 attacks 27 squares");

      Assert (Popcount (Rook_Attacks (0, Bit (16))) = 9,
              "rook a1 blocked on a3 attacks 9 squares");
      Assert ((Rook_Attacks (0, Bit (16)) and Bit (24)) = 0,
              "rook a1 cannot attack beyond a4");

      -- Legal move count and full board invariant at the start position.
      Assert (Invariant_Holds (Start_Position), "start position must be coherent");
      declare
         List  : Move_List;
         Count : Natural;
      begin
         Generate_Legal_Moves (Start_Position, List, Count);
         Assert (Count = 20, "start position has 20 legal moves");
      end;

      Ada.Text_IO.Put_Line ("board primitives OK");
   end Test_Board_Primitives;

   -----------------------
   --  Make / unmake     --
   -----------------------

   procedure Test_Make_Unmake is
   begin
      -- Make/unmake round trip: 1. e4 then undo.
      declare
         P         : Position_Type := Start_Position;
         M         : Move_Type;
         U         : Undo_Info;
         Occ_Before : constant Bitboard := Occupancy (P);
      begin
         M := (From => 12, To => 28, Piece => White_Pawn,
               Promotion => White_Pawn, Flag => Double_Push);
         Make_Move (P, M, U);
         Assert (Invariant_Holds (P), "Make_Move must preserve board coherence");
         Assert (P.Side = Black, "after 1.e4 side is black");
         --  No black pawn can capture on e3, so the square is not part of the
         --  position (an unusable ep square must not reach the Zobrist key).
         Assert (P.En_Passant = Ep_None,
                 "after 1.e4 there is no usable ep square");

         declare
            Black_Moves : Move_List;
            B_Count     : Natural;
         begin
            Generate_Legal_Moves (P, Black_Moves, B_Count);
            Assert (B_Count = 20, "black has 20 legal moves after 1.e4");
         end;

         Unmake_Move (P, M, U);
         Assert (Invariant_Holds (P), "Unmake_Move must restore board coherence");
         Assert (P.Side = White, "side restored after unmake");
         Assert (Occupancy (P) = Occ_Before, "occupancy restored after unmake");
         Assert (P.En_Passant = -1, "ep square restored after unmake");
      end;

      Ada.Text_IO.Put_Line ("make/unmake OK");
   end Test_Make_Unmake;

   --------------------------------
   --  Move contracts (fast path) --
   --------------------------------

   --  Make_Move is the fast internal primitive of the search: it carries
   --  structural contracts, not a legality check. In an assertion build a
   --  domain-inconsistent move must trip the precondition; under -gnatp such
   --  a call would be undefined execution, not a release-mode test, so the
   --  deliberate violations are compiled only when assertions are on.
   procedure Test_Moves_Contracts is
   begin
      --  The validated external API: a generated move is accepted, a
      --  structurally plausible but geometrically illegal one is rejected.
      declare
         P : Position_Type;
      begin
         Load (P, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1");
         declare
            Knight_Jump : constant Move_Type :=
              (From => 1, To => 16, Piece => White_Knight,
               Promotion => White_Pawn, Flag => Quiet);   --  b1-a3
            King_Teleport : constant Move_Type :=
              (From => 4, To => 20, Piece => White_King,
               Promotion => White_Pawn, Flag => Quiet);   --  e1-e3
         begin
            Assert (BBChess.Movegen.Is_Legal (P, Knight_Jump),
                    "Is_Legal accepts a generated move");
            Assert (not BBChess.Movegen.Is_Legal (P, King_Teleport),
                    "Is_Legal rejects a geometrically illegal move");
         end;
      end;

#if ASSERTS then
      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         --  Promotion flag with a pawn-kind promotion: structurally
         --  plausible (a white pawn stands on e2, e4 is empty) but
         --  domain-invalid.
         Load (P, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1");
         declare
            Bad    : constant Move_Type :=
              (From => 12, To => 28, Piece => White_Pawn,
               Promotion => White_Pawn, Flag => Promotion);
            Raised : Boolean := False;
         begin
            begin
               Make_Move (P, Bad, U);
            exception
               when others => Raised := True;
            end;
            Assert (Raised,
                    "a promotion to a pawn kind must fail the Pre");
         end;
      end;

      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         --  En-passant flag while the position has no en-passant target.
         Load (P, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1");
         declare
            Bad    : constant Move_Type :=
              (From => 12, To => 28, Piece => White_Pawn,
               Promotion => White_Pawn, Flag => En_Passant);
            Raised : Boolean := False;
         begin
            begin
               Make_Move (P, Bad, U);
            exception
               when others => Raised := True;
            end;
            Assert (Raised,
                    "an ep move without an ep target must fail the Pre");
         end;
      end;

      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         --  A castle flag carried by a non-king move.
         Load (P, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1");
         declare
            Bad    : constant Move_Type :=
              (From => 12, To => 28, Piece => White_Pawn,
               Promotion => White_Pawn, Flag => King_Side_Castle);
            Raised : Boolean := False;
         begin
            begin
               Make_Move (P, Bad, U);
            exception
               when others => Raised := True;
            end;
            Assert (Raised,
                    "a castle flag on a non-king move must fail the Pre");
         end;
      end;
#end if;
      Ada.Text_IO.Put_Line ("moves contracts OK");
   end Test_Moves_Contracts;

   -------------
   --  Perft  --
   -------------

   procedure Test_Perft is
   begin
      -- Perft validation (known CPW values).
      declare
         P        : Position_Type;
         Expected : constant array (1 .. 5) of Count_Type :=
           (20, 400, 8_902, 197_281, 4_865_609);
      begin
         for D in 1 .. 5 loop
            P := Start_Position;
            Ada.Text_IO.Put_Line
              ("perft startpos depth" & Natural'Image (D)
               & " = " & Count_Type'Image (Nodes (P, D)));
            Assert (Nodes (P, D) = Expected (D), "startpos perft mismatch");
         end loop;
      end;

      declare
         P : Position_Type;
      begin
         Load (P, "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1");
         Assert (Nodes (P, 1) = 48, "castling perft d1 must be 48");
         Assert (Nodes (P, 2) = 2039, "castling perft d2 must be 2039");
         Assert (Nodes (P, 3) = 97_862, "castling perft d3 must be 97862");
      end;

      declare
         P : Position_Type;
      begin
         Load (P, "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1");
         Assert (Nodes (P, 1) = 14, "ep perft d1 must be 14");
         Assert (Nodes (P, 2) = 191, "ep perft d2 must be 191");
         Assert (Nodes (P, 3) = 2812, "ep perft d3 must be 2812");
      end;

      declare
         P : Position_Type;
      begin
         Load (P, "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8");
         Assert (Nodes (P, 1) = 44, "promo perft d1 must be 44");
         Assert (Nodes (P, 2) = 1486, "promo perft d2 must be 1486");
      end;

      -- Castling rights are event-driven: a king that leaves e8 (and later
      -- returns) must lose both castling rights.
      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         Load (P, "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1");
         Assert (P.Castle (Black, King_Side) and P.Castle (Black, Queen_Side)
                   and P.Castle (White, King_Side) and P.Castle (White, Queen_Side),
                 "FEN KQkq must set all four castling rights");

         Make_Move (P, (From => 60, To => 61, Piece => Black_King, Promotion => White_Pawn, Flag => Quiet), U);  -- Ke8-f8
         Assert (not P.Castle (Black, King_Side)
                   and not P.Castle (Black, Queen_Side),
                 "black king move must clear both black rights");
         Assert (P.Castle (White, King_Side) and P.Castle (White, Queen_Side),
                 "white rights must be untouched");

         Make_Move (P, (From => 4, To => 5, Piece => White_King, Promotion => White_Pawn, Flag => Quiet), U);    -- Ke1-f1
         Make_Move (P, (From => 61, To => 60, Piece => Black_King, Promotion => White_Pawn, Flag => Quiet), U);  -- Kf8-e8
         Assert (not P.Castle (Black, Queen_Side),
                 "black must NOT castle after returning to e8");
      end;

      -- A rook leaving its home square clears only that side.
      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         Load (P, "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1");
         Make_Move (P, (From => 0, To => 1, Piece => White_Rook, Promotion => White_Pawn, Flag => Quiet), U);    -- Ra1-b1
         Assert (not P.Castle (White, Queen_Side),
                 "white a1 rook move must clear queenside");
         Assert (P.Castle (White, King_Side),
                 "white h1 rook move must not clear kingside");
      end;

      Ada.Text_IO.Put_Line ("perft tests OK");
   end Test_Perft;

   ---------------
   --  Zobrist  --
   ---------------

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
         Set_Keys_Enabled (True);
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
         Set_Keys_Enabled (False);
         Assert (not Bad, "incremental Zobrist diverged from Compute");
      end;

      Ada.Text_IO.Put_Line ("incremental Zobrist OK");
   end Test_Zobrist;

   ---------------------
   --  Packed moves   --
   ---------------------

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

   ---------------------
   --  FEN validation --
   ---------------------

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

   -------------------------------
   --  Strict six-field parsing --
   -------------------------------

   --  The board field was already strict; the other fields used to be best
   --  effort: any side token meant White, unknown castling characters and
   --  malformed counters were silently dropped or reset to the defaults.
   --  Every malformed field must now be rejected with a message naming it,
   --  and a valid six-field FEN must survive the round trip.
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

   ------------------------------
   --  En-passant FEN field    --
   ------------------------------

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

   ------------------------------
   --  En-passant arithmetic   --
   ------------------------------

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

   --------------------
   --  Evaluation    --
   --------------------

   procedure Test_Eval is
   begin
      -- Evaluation + search sanity. Static is the tempo-free, fully
      -- symmetric core (0 on the initial position); Evaluate adds Tempo for
      -- the side to move (White on the initial position).
      Assert (Static (Start_Position) = 0, "start static eval must be 0");
      Assert (Evaluate (Start_Position) = Tempo,
              "start eval must equal Tempo (White to move)");

      -- The tempo-free evaluation must be symmetric: mirroring the board
      -- (rank flip + color swap) must negate the static score. Exercise the
      -- positional terms (mobility, bishop pair, rooks on the 7th, passed
      -- pawns, open files).
      declare
         function Flip_Rank (S : in Square_Type) return Square_Type is
           (Square_Type ((7 - Rank_Of (S)) * 8 + File_Of (S)));

         procedure Check_Symmetry (Fen : in String) is
            P : Position_Type;
            M : Position_Type;
         begin
            Load (P, Fen);
            M.Side := P.Side;
            for Color in Color_Type loop
               for Kind in Kind_Type loop
                  declare
                     Piece : constant Piece_Type := Make (Color, Kind);
                     B     : Bitboard := Piece_Board (P, Piece);
                  begin
                     while B /= 0 loop
                        declare
                           S : constant Square_Type := Lowest_Bit (B);
                        begin
                           Put_Piece (M, Make (Opposite (Color), Kind),
                                      Flip_Rank (S));
                        end;
                        B := B and (B - 1);
                     end loop;
                  end;
               end loop;
            end loop;
            Set_Derived_State (M,
                               Hash_Key (M),
                               Compute_Material (M),
                               Halfmove (M),
                               Fullmove (M));
            Assert (Static (M) = -Static (P),
                    "eval not symmetric for FEN " & Fen);
         end Check_Symmetry;
      begin
         Check_Symmetry ("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1");
         Check_Symmetry ("r1bq1rk1/pp3ppp/2n1pn2/2pp4/3P1B2/2NBPN2/PPPQ1PPP/2KR3R w - - 0 1");
         Check_Symmetry ("4k3/6R1/8/8/8/8/6r1/4K3 w - - 0 1");
         -- Doubled / blocked passers and king proximity, connected and
         -- backward pawns, hanging pieces, rook on queen, scaled endgames
         -- (opposite bishops, pawnless), and the king-safety phase ramp.
         Check_Symmetry ("8/2k5/2P5/2P3p1/3n4/1p6/5PPP/6K1 w - - 0 1");
         Check_Symmetry ("r3k2r/1p3ppp/p1n1b3/2pPp3/2P1P1n1/2N5/PP2BPPP/R3K2R w - - 0 1");
         Check_Symmetry ("3q2k1/5ppp/8/3R4/2b5/5N2/5PPP/6K1 w - - 0 1");
         Check_Symmetry ("8/5k2/2b5/5p2/3B1P2/6K1/8/8 w - - 0 1");
         Check_Symmetry ("8/8/3k4/8/2R5/8/3KB3/5r2 w - - 0 1");
         Check_Symmetry ("2r3k1/1q3pp1/p3p2p/1p6/3Q4/P4N2/1P3PPP/2R3K1 w - - 0 1");
         Check_Symmetry ("6k1/5ppp/8/8/3q4/8/5PPP/3R2K1 w - - 0 1");
      end;

      Ada.Text_IO.Put_Line ("evaluation OK");
   end Test_Eval;

   ------------------------------
   --  Evaluation breakdown    --
   ------------------------------

   procedure Test_Eval_Breakdown is
      use BBChess.Eval.Tables;
      Saved  : constant Param_Array := Params;
      P      : Position_Type;
      Terms  : Eval_Breakdown;
      Total  : Score_Type;
   begin
      Load (P, "4k3/rR6/8/8/3B4/8/8/4K3 w - - 0 1");
      for Id in P_Mobility_N .. P_Mobility_Q_Eg loop
         Params (Id) := 0;
      end loop;
      for Id in P_Rook7_Op .. P_RookSemi_Eg loop
         Params (Id) := 0;
      end loop;
      Params (P_Threat_Minor) := 0;

      for Id in P_Mobility_N .. P_Mobility_Q_Eg loop
         Params (Id) := Saved (Id);
      end loop;
      Total := Breakdown (P, Terms);
      Assert (Total = Static (P), "Breakdown must return Static");
      Assert (Terms (Mobility) /= 0
                and then Terms (Rook_Activity) = 0
                and then Terms (Minor_Threats) = 0,
              "Breakdown: mobility must not absorb rook/minor terms");

      for Id in P_Mobility_N .. P_Mobility_Q_Eg loop
         Params (Id) := 0;
      end loop;
      for Id in P_Rook7_Op .. P_RookSemi_Eg loop
         Params (Id) := Saved (Id);
      end loop;
      Total := Breakdown (P, Terms);
      Assert (Total = Static (P), "Breakdown rook activity must preserve Static");
      Assert (Terms (Rook_Activity) = 57
                and then Terms (Mobility) = 0
                and then Terms (Minor_Threats) = 0,
              "Breakdown: rook files/7th belong to rook activity");

      for Id in P_Rook7_Op .. P_RookSemi_Eg loop
         Params (Id) := 0;
      end loop;
      Params (P_Threat_Minor) := 100;
      Total := Breakdown (P, Terms);
      Assert (Total = Static (P), "Breakdown minor threats must preserve Static");
      Assert (Terms (Minor_Threats) = 484
                and then Terms (Mobility) = 0
                and then Terms (Rook_Activity) = 0,
              "Breakdown: minor-on-major attacks belong to minor threats");

      Load (P, "4k3/8/8/3b4/8/8/Rr6/4K3 b - - 0 1");
      Total := Breakdown (P, Terms);
      Assert (Total = Static (P), "Breakdown mirror must preserve Static");
      Assert (Terms (Minor_Threats) = -484,
              "Breakdown: minor threats must negate after mirroring");

      Params := Saved;
      Rebuild_Material_PST;
      Ada.Text_IO.Put_Line ("evaluation breakdown OK");
   end Test_Eval_Breakdown;

   ------------------------------
   --  Scale factor boundaries --
   ------------------------------

   procedure Test_Eval_Scale is
      use BBChess.Eval.Tables;
      Saved_Params : constant Param_Array := Params;
      Saved_Pawn   : constant PST_Table := Pawn_PST;
      Saved_Knight : constant PST_Table := Knight_PST;
      Saved_Bishop : constant PST_Table := Bishop_PST;
      Saved_Rook   : constant PST_Table := Rook_PST;
      Saved_Queen  : constant PST_Table := Queen_PST;
      Saved_King   : constant PST_Table := King_PST;
      Saved_King_E : constant PST_Table := King_End_PST;
      Saved_Pass_O : constant Row_Table := Passed_Pawn_Opening;
      Saved_Pass_E : constant Row_Table := Passed_Pawn_Endgame;
      P : Position_Type;
      Terms : Eval_Breakdown;

      procedure Check (Fen : in String; Expected : in Score_Type;
                       Label : in String) is
         Actual : Score_Type;
      begin
         Load (P, Fen);
         Actual := Static (P);
         Assert (Actual = Expected, Label);
         Assert (Evaluate (P) =
                   (if P.Side = White then Actual + Tempo else -Actual + Tempo),
                 Label & ": Evaluate sign/tempo");
      end Check;
   begin
      -- Isolate material and the selected threat from every other eval term.
      for Id in Param_Id loop
         if Id not in P_Pawn | P_Knight | P_Bishop | P_Rook | P_Queen then
            Params (Id) := 0;
         end if;
      end loop;
      Params (P_KS_Lo) := 100;
      Params (P_KS_Hi) := 100;
      Params (P_Scale_NoPawn) := 1;
      Pawn_PST := (others => (others => 0));
      Knight_PST := (others => (others => 0));
      Bishop_PST := (others => (others => 0));
      Rook_PST := (others => (others => 0));
      Queen_PST := (others => (others => 0));
      King_PST := (others => (others => 0));
      King_End_PST := (others => (others => 0));
      Passed_Pawn_Opening := (others => 0);
      Passed_Pawn_Endgame := (others => 0);
      Rebuild_Material_PST;

      -- Equal NPM: the historical dead-draw scaling is retained.
      Check ("4k3/4n3/8/8/3B4/8/8/4K3 w - - 0 1", 0,
             "scale: equal non-pawn material");
      Check ("4k3/8/8/3b4/8/8/4N3/4K3 b - - 0 1", 0,
             "scale: equal non-pawn material, mirrored");
      -- Greater NPM, but only one bishop of difference: 154 * 4 / 64 = 9.
      Check ("b3k3/8/8/8/8/8/8/R3K3 w - - 0 1", 9,
             "scale: greater non-pawn material");
      Check ("r3k3/8/8/8/8/8/8/B3K3 b - - 0 1", -9,
             "scale: greater non-pawn material, mirrored");

      -- Lower NPM: the bishop attacks a7 and earns 484, hence +330 before
      -- scaling. A materially weaker side must not be treated as the strong
      -- side merely because its positional score is positive.
      Params (P_Threat_Minor) := 100;
      Check ("4k3/r7/8/8/3B4/8/8/4K3 w - - 0 1", 330,
             "scale: lower non-pawn material must not be scaled");
      Check ("4k3/8/8/3b4/8/8/R7/4K3 b - - 0 1", -330,
             "scale: lower non-pawn material, mirrored");

#if ASSERTS then
      -- Public evaluators require exactly one king per colour. FEN and legal
      -- moves guarantee it, but a default Position_Type does not.
      declare
         Empty : Position_Type;
         Unused : Score_Type;
      begin
         begin
            Unused := Static (Empty);
            Assert (False, "Static must reject missing kings");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Static king precondition");
         end;
         begin
            Unused := Evaluate (Empty);
            Assert (False, "Evaluate must reject missing kings");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Evaluate king precondition");
         end;
         begin
            Unused := Breakdown (Empty, Terms);
            Assert (False, "Breakdown must reject missing kings");
         exception
            when Ada.Assertions.Assertion_Error =>
               Assert (True, "Breakdown king precondition");
         end;
      end;
#end if;

      Params := Saved_Params;
      Pawn_PST := Saved_Pawn;
      Knight_PST := Saved_Knight;
      Bishop_PST := Saved_Bishop;
      Rook_PST := Saved_Rook;
      Queen_PST := Saved_Queen;
      King_PST := Saved_King;
      King_End_PST := Saved_King_E;
      Passed_Pawn_Opening := Saved_Pass_O;
      Passed_Pawn_Endgame := Saved_Pass_E;
      Rebuild_Material_PST;
      Ada.Text_IO.Put_Line ("evaluation scale boundaries OK");
   end Test_Eval_Scale;

   ------------------------------
   --  Parameter validation    --
   ------------------------------

   procedure Test_Parameter_Validation is
      use BBChess.Eval.Tables;
      Saved : constant Param_Array := Params;

      --  Scratch file for Load_Params: "$TMPDIR" when it is set, otherwise
      --  the current directory. The path used to be
      --  "obj/eval-invalid.params", which tied the test to the gprbuild
      --  object directory, so --selftest failed from any other working
      --  directory (a cross build, the CI job, a shell opened in /tmp).
      function Scratch_File return String is
         use Ada.Environment_Variables;
         Name : constant String := "babachess-eval-invalid.params";
      begin
         if Exists ("TMPDIR") and then Value ("TMPDIR") /= "" then
            return Ada.Directories.Compose (Value ("TMPDIR"), Name);
         end if;
         return Name;
      end Scratch_File;

      Path  : constant String := Scratch_File;

      procedure Rejected (Name : in String; Value : in Integer;
                          Label : in String) is
      begin
         begin
            BBChess.Eval.Set_Param (Name, Value);
            Assert (False, Label);
         exception
            when Constraint_Error => Assert (True, Label);
         end;
      end Rejected;

      procedure Write_And_Load (Text : in String; Expect_Error : in Boolean) is
         F : Ada.Text_IO.File_Type;
         Raised : Boolean := False;
      begin
         Ada.Text_IO.Create (F, Ada.Text_IO.Out_File, Path);
         Ada.Text_IO.Put_Line (F, Text);
         Ada.Text_IO.Close (F);
         begin
            BBChess.Eval.Load_Params (Path);
         exception
            when Constraint_Error => Raised := True;
         end;
         Assert (Raised = Expect_Error,
                 "Load_Params validation: " & Text);
         Ada.Directories.Delete_File (Path);
      end Write_And_Load;
   begin
      BBChess.Eval.Set_Param ("P_PAWN", 10_000);
      Assert (Piece_Value (Pawn) = 10_000, "parameter upper bound: piece value");
      BBChess.Eval.Set_Param ("P_MOBILITY_N", -10_000);
      Assert (Params (P_Mobility_N) = -10_000,
              "parameter lower bound: signed weight");
      BBChess.Eval.Set_Param ("P_MOB_AREA", 1);
      BBChess.Eval.Set_Param ("P_PASSED_BLOCKED", 100);
      BBChess.Eval.Set_Param ("P_KS_LO", 100);
      Assert (Params (P_KS_LO) = 100, "parameter upper bound: phase");

      Rejected ("P_PAWN", 10_001, "parameter above safe bound");
      Rejected ("P_MOBILITY_N", Integer'Last, "parameter Integer'Last rejected");
      Rejected ("P_MOBILITY_N", -10_001, "parameter below safe bound");
      Rejected ("P_MOB_AREA", 2, "boolean parameter outside 0 .. 1");
      Rejected ("P_PASSED_BLOCKED", 101, "percentage outside 0 .. 100");
      Rejected ("P_KS_LO", 101, "phase outside 0 .. 100");

      BBChess.Eval.Set_Param ("P_PST_N_0_0", 10_000);
      Assert (Material_PST_Value (White_Knight, 0) =
                Piece_Value (Knight) + 10_000,
              "PST bound must rebuild incremental material table");
      Rejected ("P_PST_N_0_0", 10_001, "PST above safe bound");

      Write_And_Load ("P_MOB_AREA 2", True);
      Write_And_Load ("P_MOB_AREA nonsense", False);
      Write_And_Load ("P_MOB_AREA 1.0", False);
      BBChess.Eval.Set_Param ("P_DOES_NOT_EXIST", 123);
      Assert (True, "unknown parameter names remain harmless");

      Params := Saved;
      Rebuild_Material_PST;
      Ada.Text_IO.Put_Line ("parameter validation OK");
   end Test_Parameter_Validation;

   ------------------------------
   --  Incremental material    --
   ------------------------------

   procedure Test_Material_Moves is
      P      : Position_Type;
      Moves  : Move_List;
      Count  : Natural;
      Undo   : Undo_Info;
      Bad_Make, Bad_Unmake : Natural := 0;
      Saw_Capture, Saw_Promotion, Saw_Quiet : Boolean := False;
   begin
      Load (P, "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8");
      Generate_Legal_Moves (P, Moves, Count);
      for I in 1 .. Count loop
         declare
            Before : constant Position_Type := P;
            Before_Fen : constant String := To_String (P);
            Victim : Piece_Type;
         begin
            if Piece_At (P, Moves (I).To, Victim) then
               Saw_Capture := True;
            elsif Moves (I).Flag = Quiet then
               Saw_Quiet := True;
            end if;
            if Moves (I).Flag = Promotion then
               Saw_Promotion := True;
            end if;
            Make_Move (P, Moves (I), Undo);
            if Material (P) /= Compute_Material (P) then
               Bad_Make := Bad_Make + 1;
            end if;
            Unmake_Move (P, Moves (I), Undo);
            if To_String (P) /= Before_Fen
              or else Hash_Key (P) /= Hash_Key (Before)
              or else Material (P) /= Compute_Material (P) then
               Bad_Unmake := Bad_Unmake + 1;
            end if;
         end;
      end loop;
      Assert (Saw_Capture and then Saw_Promotion and then Saw_Quiet,
              "material test must cover capture, promotion and quiet moves");
      Assert (Bad_Make = 0, "material/PST must match Compute_Material after moves");
      Assert (Bad_Unmake = 0, "material/PST and position must be restored by unmake");
      Ada.Text_IO.Put_Line ("incremental material after moves OK");
   end Test_Material_Moves;

   ------------------
   --  Search      --
   ------------------

   procedure Test_Search is
   begin
      declare
         Pos   : constant Position_Type := Start_Position;
         Best  : Move_Type;
         List  : Move_List;
         Count : Natural;
         Found : Boolean := False;
      begin
         Ada.Text_IO.Put_Line ("searching best move at depth 3...");
         Best := Best_Move (Pos, 3);
         Generate_Legal_Moves (Pos, List, Count);
         for I in 1 .. Count loop
            if List (I) = Best then
               Found := True;
               exit;
            end if;
         end loop;
         Ada.Text_IO.Put_Line ("best move found, legal=" & Boolean'Image (Found));
         Assert (Found, "Best_Move returned an illegal move");
      end;

      Ada.Text_IO.Put_Line ("search OK");
   end Test_Search;

   ------------------
   --  MultiPV     --
   ------------------

   procedure Test_MultiPV is
   begin
      -- MultiPV 3 at a fixed depth: three root lines, best first, each a
      -- legal move, and the reported best move is the first line. The lines
      -- are collected by the fixed-depth entry point exactly as the UCI
      -- reporting thread collects them.
      declare
         Pos        : constant Position_Type := Start_Position;
         Best       : Move_Type;
         List       : Move_List;
         Count      : Natural;
         Found      : Boolean;
         Prev_Score : Integer := Integer'Last;
      begin
         Reset_Search;
         Set_MultiPV (3);
         Best := Best_Move (Pos, 4);

         Assert (MultiPV_Line_Count = 3,
                 "MultiPV 3 must report three root lines");
         Assert (Best = MultiPV_Line_Move (1),
                 "the best move must be the first MultiPV line");

         Generate_Legal_Moves (Pos, List, Count);
         for I in 1 .. 3 loop
            Found := False;
            for J in 1 .. Count loop
               if List (J) = MultiPV_Line_Move (I) then
                  Found := True;
                  exit;
               end if;
            end loop;
            Assert (Found, "a MultiPV line must be a legal root move");
            Assert (MultiPV_Line_Score (I) <= Prev_Score,
                    "MultiPV lines must be ordered best first");
            Prev_Score := MultiPV_Line_Score (I);
         end loop;

         Ada.Text_IO.Put_Line
           ("MultiPV: " & Natural'Image (MultiPV_Line_Count) & " lines, best "
            & BBChess.Notation.To_String (MultiPV_Line_Move (1))
            & " / " & Integer'Image (MultiPV_Line_Score (1)));

         -- Restore the default before the later search tests run.
         Set_MultiPV (1);
         Reset_Search;
      end;

      -- Contempt: a dead position (king vs king) is a draw, and the root line
      -- must score -Contempt once the option is on (the engine dislikes the
      -- draw by its own contempt), whatever the depth. The MultiPV scores are
      -- the only exposed per-line root scores, so the check rides on them.
      declare
         Dead  : Position_Type := Start_Position;
         Dummy : Move_Type;
      begin
         --  A K vs K position, loaded by FEN.
         Load (Dead, "8/8/4k3/8/8/4K3/8/8 w - - 0 1");
         Reset_Search;
         Set_Search_Param ("S_CONTEMPT", 50);
         Set_MultiPV (2);
         Dummy := Best_Move (Dead, 3);
         Assert (MultiPV_Line_Count = 1,
                 "contempt: a drawn root has one reported line");
         Assert (MultiPV_Line_Score (1) = -50,
                 "contempt 50 must score a drawn root line at -50");
         Assert (Dummy /= Empty_Move, "contempt: a move is still returned");
         Set_Search_Param ("S_CONTEMPT", 0);
         Set_MultiPV (1);
         Reset_Search;
      end;
      Ada.Text_IO.Put_Line ("MultiPV OK");
   end Test_MultiPV;

   ----------------------
   --  Drawn root      --
   ----------------------

   procedure Test_Root_Draw is
   begin
      --  Threefold: the start position occurs at plies 0, 4 and 8 of the
      --  knight dance. The protocol records every position of the game, so
      --  the root is already a draw and must score 0, not the usual tempo.
      declare
         P    : Position_Type := Start_Position;
         U    : Undo_Info;
         Keys : Game_Key_Array := (others => 0);
         N    : Natural := 0;
         Mv   : Move_Type;
         Seq  : constant array (1 .. 8) of String (1 .. 4) :=
           ("g1f3", "g8f6", "f3g1", "f6g8",
            "g1f3", "g8f6", "f3g1", "f6g8");
      begin
         Keys (0) := BBChess.Hash.Compute (P);
         N := 1;
         for I in Seq'Range loop
            Mv := BBChess.Notation.From_String (P, Seq (I));
            Assert (Mv /= Empty_Move, "root draw: the knight sequence is legal");
            Make_Move (P, Mv, U);
            Keys (N) := BBChess.Hash.Compute (P);
            N := N + 1;
         end loop;

         Reset_Search;
         Set_Game_History (Keys, N);
         Set_MultiPV (2);
         declare
            Ignored : constant Move_Type := Best_Move (P, 5);
         begin
            Assert (MultiPV_Line_Score (1) = 0,
                    "a threefold root must score 0");
            Assert (MultiPV_Line_Move (1) /= Empty_Move,
                    "a threefold root still returns a move");
            pragma Unreferenced (Ignored);
         end;
         Set_MultiPV (1);
         Set_Game_History (Keys, 0);
      end;

      --  Fifty-move rule at the root: same treatment.
      declare
         P : Position_Type;
      begin
         Load (P, "7k/8/6K1/8/8/8/8/1Q6 w - - 100 120");
         Reset_Search;
         Set_MultiPV (2);
         declare
            Ignored : constant Move_Type := Best_Move (P, 5);
         begin
            Assert (MultiPV_Line_Score (1) = 0,
                    "a fifty-move root must score 0");
            pragma Unreferenced (Ignored);
         end;
         Set_MultiPV (1);
      end;

      Reset_Search;
      Ada.Text_IO.Put_Line ("root draw OK");
   end Test_Root_Draw;

   ----------------------------
   --  Fifty-move threshold  --
   ----------------------------

   --  The halfmove clock through play: a quiet move from 99 reaches the
   --  claimable 100, a pawn move resets it, and checkmate outranks the
   --  claim -- a root mated at exactly 100 halfmoves is a mate, not a draw
   --  (the interior nodes already rule this way; the root must match).
   procedure Test_Fifty_Move_Threshold is
   begin
      --  Clock arithmetic through make/unmake.
      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         Load (P, "4k3/8/8/8/8/8/8/R3K3 w - - 99 60");
         Assert (Halfmove (P) = 99, "fifty-move: the clock loads as 99");
         declare
            Rook_Quiet : constant Move_Type :=
              (From => 0, To => 1, Piece => White_Rook,
               Promotion => White_Pawn, Flag => Quiet);
         begin
            Assert (BBChess.Movegen.Is_Legal (P, Rook_Quiet),
                    "fifty-move: the rook move is legal");
            Make_Move (P, Rook_Quiet, U);
            Assert (Halfmove (P) = 100,
                    "a quiet move from 99 reaches 100 halfmoves");
            Unmake_Move (P, Rook_Quiet, U);
            Assert (Halfmove (P) = 99, "unmake restores the 99 clock");
         end;
      end;

      --  A pawn move resets the clock.
      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         Load (P, "4k3/8/8/8/8/8/4P3/R3K3 w - - 99 60");
         declare
            Pawn_Push : constant Move_Type :=
              (From => 12, To => 20, Piece => White_Pawn,
               Promotion => White_Pawn, Flag => Quiet);
         begin
            Make_Move (P, Pawn_Push, U);
            Assert (Halfmove (P) = 0,
                    "a pawn move resets the halfmove clock");
         end;
      end;

      --  Checkmate outranks the claim: a mated root at 100 halfmoves is a
      --  mate, so no draw line may be published for it.
      declare
         P : Position_Type := Start_Position;
      begin
         Load (P,
               "rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR"
               & " w KQkq - 100 3");
         Reset_Search;
         Set_MultiPV (2);
         declare
            Ignored : constant Move_Type := Best_Move (P, 4);
         begin
            Assert (MultiPV_Line_Count = 0,
                    "a mated root at 100 halfmoves is not a draw");
            pragma Unreferenced (Ignored);
         end;
         Set_MultiPV (1);
      end;

      Reset_Search;
      Ada.Text_IO.Put_Line ("fifty-move threshold OK");
   end Test_Fifty_Move_Threshold;

   -------------------------
   --  Time management    --
   -------------------------

   procedure Test_Time_Management is
   begin
      -- Time management regression test: the timed Best_Move must return a
      -- legal move promptly, whatever the budget (the interruptible search
      -- is what keeps the engine from losing on time under a GUI).
      declare
         Start_T : constant Time := Clock;
         Pos     : constant Position_Type := Start_Position;
         Best    : Move_Type;
         List    : Move_List;
         Count   : Natural;
         Found   : Boolean := False;
      begin
         Ada.Text_IO.Put_Line ("searching with a 0.1s time budget...");
         Best := Best_Move (Pos, 64, 0.1);
         Generate_Legal_Moves (Pos, List, Count);
         for I in 1 .. Count loop
            if List (I) = Best then
               Found := True;
               exit;
            end if;
         end loop;
         Ada.Text_IO.Put_Line
           ("budgeted move legal=" & Boolean'Image (Found)
            & ", elapsed=" & Duration'Image (To_Duration (Clock - Start_T)));
         Assert (Found, "timed Best_Move returned an illegal move");
         Assert (To_Duration (Clock - Start_T) < 2.0,
                 "timed Best_Move overran its budget");
      end;

      -- Soft/hard time allocation (BBChess.Clocks): the arithmetic must
      -- reserve a safety margin, keep hard = 2 x soft, honour movestogo and
      -- never return more than the remaining clock.
      declare
         A : Allocation;
      begin
         A := Exact (0.1);
         Assert (A.Soft = 0.1 and then A.Hard = 0.1,
                 "exact budget must set soft = hard = movetime");

         -- 1 s + 0.1 s, no move count: old fraction (1/30) + 0.75*inc.
         A := Clock_Based (1.0, 0.1, 0);
         Assert (A.Soft > 0.10 and then A.Soft < 0.12,
                 "1s+0.1s allocation must stay near 0.11s");
         Assert (A.Hard <= 1.0 - Safety_Margin,
                 "hard limit must stay under the clock minus the margin");
         Assert (A.Hard >= A.Soft, "hard limit must not be below soft");

         -- Same clock, 10 moves to go: the per-move fraction must grow.
         declare
            B : constant Allocation := Clock_Based (1.0, 0.1, 10);
         begin
            Assert (B.Soft > A.Soft,
                    "movestogo must increase the per-move allocation");
            Assert (B.Soft <= 1.0 - Safety_Margin,
                    "movestogo allocation must still reserve the margin");
         end;

         -- Small clock (0.3 s, no increment): soft = 1/30, well under the
         -- 0.2 s reserve, hard = 2 x soft.
         A := Clock_Based (0.3, 0.0, 0);
         Assert (A.Soft < 0.3 - Safety_Margin,
                 "small-clock allocation must stay under clock minus margin");
         Assert (A.Hard <= 0.3 - Safety_Margin,
                 "small-clock hard limit must stay under clock minus margin");

         -- The allocation can never exceed the clock itself, whatever the
         -- (even absurd) clock: at worst a 1 ms fallback.
         A := Clock_Based (0.02, 0.0, 0);
         Assert (A.Soft <= 0.02 and then A.Hard <= 0.02,
                 "allocation must never exceed the remaining clock");
      end;
      Ada.Text_IO.Put_Line ("time allocation OK");
   end Test_Time_Management;

   ---------------------------
   --  Soft/hard search     --
   ---------------------------

   procedure Test_Soft_Hard_Search is
   begin
      -- Soft/hard search: the hard limit is the interruptible deadline, the
      -- soft one only stops the launching of a new iteration. A wide
      -- soft/hard pair must still return a legal move within the hard bound.
      declare
         Start_T : constant Time := Clock;
         Pos     : constant Position_Type := Start_Position;
         Best    : Move_Type;
         List    : Move_List;
         Count   : Natural;
         Found   : Boolean := False;
      begin
         Best := Best_Move (Pos, 64, Soft_Alloc => 0.02, Hard_Alloc => 0.30);
         Generate_Legal_Moves (Pos, List, Count);
         for I in 1 .. Count loop
            if List (I) = Best then
               Found := True;
               exit;
            end if;
         end loop;
         Ada.Text_IO.Put_Line
           ("soft/hard search: legal=" & Boolean'Image (Found)
            & ", elapsed=" & Duration'Image (To_Duration (Clock - Start_T)));
         Assert (Found, "soft/hard Best_Move returned an illegal move");
         Assert (To_Duration (Clock - Start_T) < 0.6,
                 "soft/hard Best_Move overran its hard limit");
      end;

      -- A soft/hard search with both limits zero must be exactly a
      -- fixed-depth search (same node count), so the new entry point does
      -- not perturb untimed play.
      declare
         Pos          : constant Position_Type := Start_Position;
         Ref_Move     : Move_Type;
         Got_Move     : Move_Type;
         Ref_Nodes    : Node_Count_Type;
         Got_Nodes    : Node_Count_Type;
      begin
         Reset_Search;
         Reset_Nodes;
         Ref_Move := Best_Move (Pos, 5, 0.0, 0);
         Ref_Nodes := Nodes_Searched;

         Reset_Search;
         Reset_Nodes;
         Got_Move := Best_Move (Pos, 5, Soft_Alloc => 0.0, Hard_Alloc => 0.0);
         Got_Nodes := Nodes_Searched;

         Assert (Got_Nodes = Ref_Nodes,
                 "zero soft/hard search must match the fixed-depth node count");
         Assert (Got_Move = Ref_Move,
                 "zero soft/hard search must match the fixed-depth move");
         Reset_Search;
      end;
      -- A full Search_Request honours the soft clock even with a node cap.
      -- With the former overload split, Cap > 0 silently replaced Soft by Hard.
      declare
         Start_T : constant Time := Clock;
         Pos     : constant Position_Type := Start_Position;
         Best    : Move_Type;
         List    : Move_List;
         Count   : Natural;
         Found   : Boolean := False;
      begin
         Best := Best_Move
           (Pos,
            (Max_Depth  => 64,
             Soft_Alloc => 0.02,
             Hard_Alloc => 1.0,
             Node_Cap   => 50_000_000));
         Generate_Legal_Moves (Pos, List, Count);
         for I in 1 .. Count loop
            if List (I) = Best then
               Found := True;
               exit;
            end if;
         end loop;
         Assert (Found, "request with clock and node cap returned an illegal move");
         Assert (To_Duration (Clock - Start_T) < 0.5,
                 "a node cap must not discard the soft time limit");
         Reset_Search;
      end;
      Ada.Text_IO.Put_Line ("soft/hard search OK");
   end Test_Soft_Hard_Search;

   -----------------
   --  Repetition --
   -----------------

   procedure Test_Repetition is
   begin
      -- Repetition handling: with a game history where the current position
      -- already occurred twice, the search must still return a legal move
      -- (draws are detected inside the tree, not at the root) and Reset_Search
      -- must clear the history for the next game.
      declare
         Pos  : Position_Type;
         Best : Move_Type;
         Keys : Game_Key_Array := (others => 0);
         List : Move_List;
         Count : Natural;
         Found : Boolean := False;
      begin
         Load (Pos, "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1");
         Keys (0) := Hash_Key (Pos);
         Keys (1) := Hash_Key (Pos);   -- the current position "already seen twice"
         Set_Game_History (Keys, 2);
         Best := Best_Move (Pos, 4);
         Generate_Legal_Moves (Pos, List, Count);
         for I in 1 .. Count loop
            if List (I) = Best then
               Found := True;
               exit;
            end if;
         end loop;
         Assert (Found, "search with a repeated history returned an illegal move");
         Reset_Search;
         Ada.Text_IO.Put_Line ("repetition handling OK");
      end;
   end Test_Repetition;

   -----------
   --  SEE  --
   -----------

   procedure Test_See is
   begin
      -- Static exchange evaluation: undefended pieces, recaptures, losing
      -- lines and pinned defenders must be scored consistently.
      declare
         function See (Fen : in String; Move : in Move_Type) return Score_Type is
            P : Position_Type;
         begin
            Load (P, Fen);
            return Static_Exchange_Value (P, Move);
         end See;
      begin
         -- b4xa5 : pawn wins an undefended rook.
         Assert (See ("7k/8/8/r7/1P6/8/8/7K w - - 0 1",
                      (From => 25, To => 32, Piece => White_Pawn,
                       Promotion => White_Pawn, Flag => Quiet)) = 500,
                 "SEE b4xa5 must be +500 (undefended rook)");

         -- g5xf6 : pawn takes a defended pawn, the recapture leads to an
         -- even trade (0).
         Assert (See ("7k/4p3/5p2/6P1/8/8/8/7K w - - 0 1",
                      (From => 38, To => 45, Piece => White_Pawn,
                       Promotion => White_Pawn, Flag => Quiet)) = 0,
                 "SEE g5xf6 must be 0 (equal trade)");

         -- Nxe4 : a knight capturing a pawn defended by a pawn loses the
         -- exchange (-220).
         Assert (See ("7k/8/8/3p4/4p3/2N5/8/7K w - - 0 1",
                      (From => 18, To => 28, Piece => White_Knight,
                       Promotion => White_Pawn, Flag => Quiet)) = -220,
                 "SEE Nxe4 must be -220 (knight for pawn)");

         -- c5xb6 : the only defender of the queen is a pinned pawn, so the
         -- queen falls for free (+900).
         Assert (See ("k7/p7/1q6/2P5/8/R7/8/7K w - - 0 1",
                      (From => 34, To => 41, Piece => White_Pawn,
                       Promotion => White_Pawn, Flag => Quiet)) = 900,
                 "SEE c5xb6 must be +900 (pinned defender ignored)");

         -- e5xd6 en passant : pawn for pawn with nothing left to recapture.
         Assert (See ("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1",
                      (From => 36, To => 43, Piece => White_Pawn,
                       Promotion => White_Pawn, Flag => En_Passant)) = 100,
                 "SEE ep capture must be +100");

         -- Qd4xd5 with a rook on d1 behind it: Kxd5 is illegal (the rook
         -- defends d5 through x-ray once the queen has left), so the capture
         -- must be scored +100, not -800.
         Assert (See ("8/8/4k3/3p4/3Q4/8/8/3R2K1 w - - 0 1",
                      (From => 27, To => 35, Piece => White_Queen,
                       Promotion => White_Pawn, Flag => Quiet)) = 100,
                 "SEE Qxd5 (Kxd5 illegal, x-ray defence) must be +100");

         -- Same capture without the rook: Kxd5 is legal, so the queen is lost
         -- (-800).
         Assert (See ("8/8/4k3/3p4/3Q4/8/8/6K1 w - - 0 1",
                      (From => 27, To => 35, Piece => White_Queen,
                       Promotion => White_Pawn, Flag => Quiet)) = -800,
                 "SEE Qxd5 (Kxd5 legal) must be -800");

         Ada.Text_IO.Put_Line ("SEE tests OK");
      end;
   end Test_See;

   ---------------
   --  Polyglot --
   ---------------

   procedure Test_Polyglot is
   begin
      -- Polyglot key: must match the reference implementation exactly
      -- (piece placement, castling, conditional en passant, side to move).
      declare
         function Key_Of (Fen : in String) return Bitboard is
            P : Position_Type;
         begin
            Load (P, Fen);
            return Polyglot_Key (P);
         end Key_Of;
      begin
         Assert
           (Key_Of ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
            = 16#463B96181691FC9C#,
            "polyglot key startpos");
         Assert
           (Key_Of ("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
            = 16#FDA239CC692A6053#,
            "polyglot key castling");
         Assert
           (Key_Of ("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
            = 16#5F442AAD040588EC#,
            "polyglot key en passant (capturable)");
         Assert
           (Key_Of ("4k3/8/8/3p4/8/8/8/4K3 w - d6 0 1")
            = 16#5DCDC6EF271A91C9#,
            "polyglot key en passant (not capturable)");
         Assert
           (Key_Of ("r1bq1rk1/pp3ppp/2n1pn2/2pp4/3P1B2/2NBPN2/PPPQ1PPP/2KR3R w - - 0 1")
            = 16#FA541663E45EC608#,
            "polyglot key middlegame");
         Ada.Text_IO.Put_Line ("polyglot key OK");
      end;

      -- Book-file hardening: a malformed book must be rejected with a precise
      -- status and never leave a usable book behind. Files are written to a
      -- scratch directory under /tmp (the repo carries no .bin book).
      declare
         use Ada.Streams;
         use Ada.Streams.Stream_IO;
         Dir  : constant String := "/tmp/babachess_book_test";
         Path : constant String := Dir & "/t.bin";

         procedure Write_Bytes (N : in Natural; Fill : in Stream_Element) is
            F : File_Type;
         begin
            Create (F, Out_File, Path);
            for I in 1 .. N loop
               Write (F, (1 => Fill));
            end loop;
            Close (F);
         end Write_Bytes;
      begin
         -- Best-effort scratch directory.
         begin
            Ada.Directories.Create_Path (Dir);
         exception
            when others => null;
         end;

         -- Nonexistent file.
         Assert (BBChess.Polyglot.Open_Book (Dir & "/absent.bin")
                 = BBChess.Polyglot.File_Not_Found,
                 "book: missing file -> File_Not_Found");
         Assert (not BBChess.Polyglot.Book_Loaded,
                 "book: missing file leaves no book");

         -- Empty file.
         Write_Bytes (0, 0);
         Assert (BBChess.Polyglot.Open_Book (Path)
                 = BBChess.Polyglot.Empty_File,
                 "book: empty file -> Empty_File");

         -- Shorter than one 16-byte entry.
         Write_Bytes (10, 16#AA#);
         Assert (BBChess.Polyglot.Open_Book (Path)
                 = BBChess.Polyglot.Truncated,
                 "book: 10 bytes -> Truncated");

         -- Size not a multiple of 16.
         Write_Bytes (40, 16#AA#);
         Assert (BBChess.Polyglot.Open_Book (Path)
                 = BBChess.Polyglot.Bad_Size,
                 "book: 40 bytes -> Bad_Size");
         Assert (not BBChess.Polyglot.Book_Loaded,
                 "book: rejected file leaves no book");

         -- A failed reload must release the previously loaded book: load a
         -- valid single-entry book, then re-open the bad file and check that
         -- nothing is left (the previous book is dropped first, and the
         -- rejected one is never installed).
         declare
            F : File_Type;
         begin
            Create (F, Out_File, Path);
            for I in 1 .. 16 loop
               Write (F, (1 => 0));
            end loop;
            Close (F);
         end;
         Assert (BBChess.Polyglot.Open_Book (Path) = BBChess.Polyglot.Loaded,
                 "book: a valid 16-byte entry loads for the reload case");
         Assert (BBChess.Polyglot.Book_Loaded,
                 "book: loaded flag set before the failed reload");
         Write_Bytes (40, 16#AA#);
         Assert (BBChess.Polyglot.Open_Book (Path)
                 = BBChess.Polyglot.Bad_Size,
                 "book: the failed reload is reported");
         Assert (not BBChess.Polyglot.Book_Loaded,
                 "book: a failed reload releases the previous book");

         -- A well-formed single-entry book is accepted, and a probe of an
         -- unrelated position finds nothing (no crash, no illegal move).
         declare
            F : File_Type;
         begin
            Create (F, Out_File, Path);
            for I in 1 .. 16 loop
               Write (F, (1 => 0));
            end loop;
            Close (F);
         end;
         Assert (BBChess.Polyglot.Open_Book (Path) = BBChess.Polyglot.Loaded,
                 "book: a valid 16-byte entry loads");
         Assert (BBChess.Polyglot.Book_Loaded, "book: loaded flag set");
         declare
            P : Position_Type;
            M : Move_Type;
            Found : Boolean;
         begin
            Load (P, "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1");
            Found := BBChess.Polyglot.Probe (P, M);
            Assert (not Found and then M = Empty_Move,
                    "book: probe of an absent key returns no move");
         end;
         BBChess.Polyglot.Close_Book;
         Assert (not BBChess.Polyglot.Book_Loaded, "book: close releases it");

         -- Best-effort scratch cleanup.
         begin
            Ada.Directories.Delete_File (Path);
            Ada.Directories.Delete_Directory (Dir);
         exception
            when others => null;
         end;
         Ada.Text_IO.Put_Line ("polyglot book hardening OK");
      end;
   end Test_Polyglot;

   --------------------------
   --  Transposition table  --
   --------------------------

   procedure Test_TT_Data is
      Ok : constant Boolean := TT_Data_Self_Test;
   begin
      -- Transposition-table packed payload: score / depth / bound / age /
      -- move round-trip and the self-verifying key.
      Assert (Ok, "TT data self-test failed");
      Ada.Text_IO.Put_Line ("TT data round-trip OK");
   end Test_TT_Data;

   -----------------------
   --  Syzygy DTZ root  --
   -----------------------

   procedure Test_Syzygy_Root is
      P : Position_Type;
      M : Move_Type;
      W : Integer;
   begin
      -- Without tablebases loaded (the selftest never opens one), the DTZ root
      -- probe must decline cleanly: no crash, no move, and the caller falls
      -- back to the search. This pins the "no degraded behaviour" contract
      -- independent of the machine's tablebases.
      Load (P, "8/8/8/3k4/8/8/8/KQ6 w - - 95 1");
      Assert (not Probe_Root_Move (P, M, W),
              "DTZ root probe must fail without tablebases");
      Assert (M = Empty_Move, "a failed DTZ probe must not set a move");
      Ada.Text_IO.Put_Line ("syzygy DTZ root OK");
   end Test_Syzygy_Root;

   -------------
   --  SMP     --
   -------------

   procedure Test_Smp is
   begin
      -- B2 regression: after a multi-threaded search, Stop_Search stays set
      -- (the Lazy SMP primary thread raises it to stop the helpers). A later
      -- single-threaded search must clear it, otherwise it aborts at the
      -- first Poll_Time checkpoint and falls back to Quick_Move. Compare the
      -- move and the node count against a clean reference run on the same,
      -- freshly reset position: they must be identical.
      declare
         Pos       : Position_Type;
         Ref_Move  : Move_Type;
         Got_Move  : Move_Type;
         Ref_Nodes : Node_Count_Type;
         Got_Nodes : Node_Count_Type;
         List      : Move_List;
         Count     : Natural;
         Found     : Boolean := False;
      begin
         Pos := Start_Position;

         -- Reference: a plain single-threaded search from a reset state.
         Set_Threads (1);
         Reset_Search;
         Reset_Nodes;
         Ref_Move := Best_Move (Pos, 5, 0.0, 0);
         Ref_Nodes := Nodes_Searched;

         -- Leave Stop_Search set by running a multi-threaded search.
         Set_Threads (4);
         Reset_Search;
         declare
            Ignored : Move_Type;
         begin
            Ignored := Best_Move (Pos, 5, 0.0, 0);
            pragma Unreferenced (Ignored);
         end;

         -- Single-threaded again: must reproduce the reference exactly.
         Set_Threads (1);
         Reset_Search;
         Reset_Nodes;
         Got_Move := Best_Move (Pos, 5, 0.0, 0);
         Got_Nodes := Nodes_Searched;

         Generate_Legal_Moves (Pos, List, Count);
         for I in 1 .. Count loop
            if List (I) = Got_Move then
               Found := True;
               exit;
            end if;
         end loop;

         Ada.Text_IO.Put_Line
           ("MT-then-ST search: ref nodes=" & Node_Count_Type'Image (Ref_Nodes)
            & ", got nodes=" & Node_Count_Type'Image (Got_Nodes));
         Assert (Found, "single-threaded search after SMP returned an illegal move");
         Assert (Got_Nodes = Ref_Nodes,
                 "single-threaded search after SMP did not reach full depth");
         Assert (Got_Move = Ref_Move,
                 "single-threaded search after SMP differs from the reference");
         Reset_Search;
      end;

      Ada.Text_IO.Put_Line ("MT-then-ST search OK");
   end Test_Smp;

   --------------------------
   --  Text handling        --
   --------------------------

   procedure Test_Text_Handling is
   begin
      -- B4 regression: a very long protocol token must be truncated safely
      -- instead of overwriting adjacent state. Split_Command is the exact
      -- helper the command loop uses; it must bound the copy to the buffer.
      declare
         Long   : constant String (1 .. 200) := (others => 'x');
         Cmd    : String (1 .. 64);
         Par    : String (1 .. 128);
         Cmd_L  : Natural;
         Par_L  : Natural;
      begin
         Split_Command (Long & " stop", Cmd, Cmd_L, Par, Par_L);
         Assert (Cmd_L = Cmd'Length,
                 "over-long command word must be truncated to the buffer");
         Assert (Cmd (1) = 'x' and then Cmd (Cmd_L) = 'x',
                 "truncated command must keep the leading characters");

         -- A normal line right after must parse correctly: no state was
         -- corrupted next to the command buffer.
         Split_Command ("setboard 8/8/8/8/8/8/8/K6k w - - 0 1",
                        Cmd, Cmd_L, Par, Par_L);
         Assert (Cmd (1 .. Cmd_L) = "setboard", "normal command after long line");
         Assert (Par (1 .. Par_L) = "8/8/8/8/8/8/8/K6k w - - 0 1",
                 "normal parameter after long line");
      end;

      -- B4 regression: appending an over-long token to the FEN buffer must
      -- drop the extra characters and never write past the end.
      declare
         Buf  : String (1 .. 16);
         Last : Natural := 0;
         Over : Boolean := False;
      begin
         Append_Bounded (Buf, Last, "12345678901234567890", Over);
         Assert (Last = Buf'Length, "append must stop at the buffer length");
         Assert (Over, "append must report the truncation");
         Append_Bounded (Buf, Last, "abc", Over);
         Assert (Last = Buf'Length and then Over,
                 "append on a full buffer must stay bounded");
      end;

      -- The Zobrist key printer: 16 lower-case hex digits, zero padded.
      Assert (Hex_Image (16#0123_4567_89AB_CDEF#) = "0123456789abcdef",
              "hex: 64-bit key image");
      Assert (Hex_Image (0) = "0000000000000000", "hex: zero padding");

      Ada.Text_IO.Put_Line ("long-token handling OK");
   end Test_Text_Handling;

    --------------------------
    --  Thread arguments     --
    --------------------------

    procedure Test_Thread_Arguments is
    begin
       -- Thread arguments: -T#, --thread=#, and the malformed fallbacks.
       Assert (Thread_Count ("-T4", 0) = 4, "-T4");
       Assert (Thread_Count ("-T1", 0) = 1, "-T1");
       Assert (Thread_Count ("--thread=8", 0) = 8, "--thread=8");
       Assert (Thread_Count ("-T", 0) = 0, "-T without digits");
       Assert (Thread_Count ("-Tx", 0) = 0, "-Tx is not a count");
       Assert (Thread_Count ("--thread=", 0) = 0, "--thread= without digits");
       Assert (Thread_Count ("--threads", 0) = 0, "--threads needs a value");
       Assert (Thread_Count ("-T12", 0) = 12, "two-digit -T12");
       Ada.Text_IO.Put_Line ("thread argument parsing OK");
    end Test_Thread_Arguments;

    -------------------
    --  Gives_Check  --
    -------------------

    --  Gives_Check must equal the make/unmake reference on every legal move:
    --  play it, ask King_In_Check about the opponent, unmake. A deterministic
    --  PRNG walks random legal games so quiet, tactical, castling, en-passant
    --  and promotion moves are all exercised, then every legal move of the
    --  last position of each walk is checked against the oracle.
   procedure Test_Gives_Check is
      State : Unsigned_32 := 2463534242;
      function Rand (N : in Natural) return Natural is
      begin
         -- xorshift32: a bounded, deterministic PRNG. State is a modular
         -- type so the shifts/xor wrap without tripping an overflow check.
         State := State xor Shift_Right (State, 13);
         State := State xor (State * 1_000_000_007);
         State := State xor Shift_Right (State, 17);
         return Natural (State mod Unsigned_32 (N));
      end Rand;

      procedure Check_Position (P : in Position_Type; Moves_Checked : in out Natural;
                                Mismatches : in out Natural) is
         Moves : Move_List;
         Count : Natural;
         Undo  : Undo_Info;
         Ref   : Boolean;
      begin
         Generate_Legal_Moves (P, Moves, Count);
         for I in 1 .. Count loop
            declare
               P2 : Position_Type := P;
            begin
               Make_Move (P2, Moves (I), Undo);
               Ref := King_In_Check (P2, Opposite (P.Side));
            end;
            if Gives_Check (P, Moves (I)) /= Ref then
               Mismatches := Mismatches + 1;
            end if;
            Moves_Checked := Moves_Checked + 1;
         end loop;
      end Check_Position;

      Walk : Position_Type;
      Moves : Move_List;
      Count : Natural;
      Undo  : Undo_Info;
      Total : Natural := 0;
      Bad   : Natural := 0;
   begin
      for Game in 1 .. 400 loop
         Walk := Start_Position;
         for Ply in 1 .. 60 loop
            Check_Position (Walk, Total, Bad);
            Generate_Legal_Moves (Walk, Moves, Count);
            exit when Count = 0;
            Make_Move (Walk, Moves (1 + Rand (Count)), Undo);
         end loop;
      end loop;
      --  A single aggregated check keeps the harness tally stable (one entry
      --  per property, not per move) while still covering every move.
      Assert (Total > 10_000 and then Bad = 0,
              "Gives_Check must match the make/unmake oracle on all moves");
      Ada.Text_IO.Put_Line ("Gives_Check OK (" & Natural'Image (Total)
                            & " moves checked)");
   end Test_Gives_Check;

   ---------
   -- Run --
   ---------

   procedure Run is
   begin
      BBChess.Test_Harness.Reset;
      Ada.Text_IO.Put_Line ("AdaChess-BB self tests");
      Ada.Text_IO.New_Line;

      -- Protocol layer: pure parsers and captured dispatch.
      BBChess.Protocol.Self_Tests.Run;

      Test_Board_Primitives;
      Test_Make_Unmake;
      Test_Moves_Contracts;
      Test_Perft;
      Test_Zobrist;
      Test_Packed_Moves;
      Test_Fen_Validation;
      Test_Fen_Strict;
      Test_Ep_Fen;
      Test_Ep_Arithmetic;
      Test_Eval;
      Test_Eval_Breakdown;
      Test_Eval_Scale;
      Test_Parameter_Validation;
      Test_Material_Moves;
      Test_Search;
      Test_MultiPV;
      Test_Root_Draw;
      Test_Fifty_Move_Threshold;
      Test_Time_Management;
      Test_Soft_Hard_Search;
      Test_Repetition;
      Test_See;
      Test_Polyglot;
      Test_TT_Data;
      Test_Syzygy_Root;
      Test_Smp;
      Test_Text_Handling;
      Test_Thread_Arguments;
      Test_Gives_Check;
      -- Final tally. A non-zero failure count turns into a non-zero exit
      -- status so the CI job fails instead of silently passing.
      Ada.Text_IO.New_Line;
      Ada.Text_IO.Put_Line
        (Natural'Image (BBChess.Test_Harness.Passed) & " checks passed, "
         & Natural'Image (BBChess.Test_Harness.Failed) & " failed");
      if BBChess.Test_Harness.Failed > 0 then
         Ada.Text_IO.Put_Line ("SELF TESTS FAILED");
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      else
         Ada.Text_IO.Put_Line ("all self tests OK");
      end if;
   end Run;

end BBChess.Self_Tests;

--
--  BabaChess : self tests (board)
--
--  Board primitives, make/unmake, move contracts and perft.
--
--  A child of BBChess.Self_Tests: the parent runs the domains in order and
--  reports the shared tally; each check goes through BBChess.Test_Harness.
--

with Ada.Assertions;
with Ada.Text_IO;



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










with BBChess.Test_Harness;

package body BBChess.Self_Tests.Board is

   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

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

      -- Default_Initial_Condition: a fresh position is the empty one. GNAT
      -- 13.3 accepts the aspect but does not check it, so the predicate is
      -- asserted here -- and asserted to be false after a real load, so a
      -- predicate that always returned True would fail too.
      declare
         Empty_Pos : Position_Type;
      begin
         Assert (Is_Empty_State (Empty_Pos.Derived),
                 "a default position must carry the empty derived state");
         Assert (not Is_Empty_State (Start_Position.Derived),
                 "the start position is not the empty derived state");
      end;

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

   procedure Test_Perft is
   begin
      -- Perft validation (known CPW values).
      declare
         P        : Position_Type;
         Expected : constant array (1 .. 5) of Count_Type :=
           [20, 400, 8_902, 197_281, 4_865_609];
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

         Make_Move (P, (From => 60, To => 61, Piece => Black_King,
                        Promotion => White_Pawn, Flag => Quiet), U);  -- Ke8-f8
         Assert (not P.Castle (Black, King_Side)
                   and not P.Castle (Black, Queen_Side),
                 "black king move must clear both black rights");
         Assert (P.Castle (White, King_Side) and P.Castle (White, Queen_Side),
                 "white rights must be untouched");

         Make_Move (P, (From => 4, To => 5, Piece => White_King,
                        Promotion => White_Pawn, Flag => Quiet), U);    -- Ke1-f1
         Make_Move (P, (From => 61, To => 60, Piece => Black_King,
                        Promotion => White_Pawn, Flag => Quiet), U);  -- Kf8-e8
         Assert (not P.Castle (Black, Queen_Side),
                 "black must NOT castle after returning to e8");
      end;

      -- A rook leaving its home square clears only that side.
      declare
         P : Position_Type;
         U : Undo_Info;
      begin
         Load (P, "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1");
         Make_Move (P, (From => 0, To => 1, Piece => White_Rook,
                        Promotion => White_Pawn, Flag => Quiet), U);    -- Ra1-b1
         Assert (not P.Castle (White, Queen_Side),
                 "white a1 rook move must clear queenside");
         Assert (P.Castle (White, King_Side),
                 "white h1 rook move must not clear kingside");
      end;

      Ada.Text_IO.Put_Line ("perft tests OK");
   end Test_Perft;

   procedure Run is
   begin
      Test_Board_Primitives;
      Test_Make_Unmake;
      Test_Moves_Contracts;
      Test_Perft;
   end Run;

end BBChess.Self_Tests.Board;

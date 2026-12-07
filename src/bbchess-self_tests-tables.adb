--
--  BabaChess : self tests (tables)
--
--  SEE, the Polyglot book, the transposition-table encoding and Syzygy.
--
--  A child of BBChess.Self_Tests: the parent runs the domains in order and
--  reports the shared tally; each check goes through BBChess.Test_Harness.
--

with Ada.Directories;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;



with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Board;
use BBChess.Board;


with BBChess.Moves;
use BBChess.Moves;


with BBChess.Fen;
use BBChess.Fen;


with BBChess.Eval;
use BBChess.Eval;

with BBChess.See;
use BBChess.See;

with BBChess.Search;
use BBChess.Search;

with BBChess.Embedded_Book;

with BBChess.Syzygy;
use BBChess.Syzygy;



with BBChess.Polyglot;
use BBChess.Polyglot;

with BBChess.Movegen;
use BBChess.Movegen;

--  Qualified only: Store/Probe/Set_Size are unambiguous with a TT. prefix,
--  and the search package already re-exports enough unqualified names here.
with BBChess.Search.TT;

with BBChess.Test_Harness;

package body BBChess.Self_Tests.Tables is

   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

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

   procedure Test_Embedded_Book is
      --  The book compiled into the executable is the one the engine uses when
      --  no file is found, so it is checked like a shipped asset. Four counted
      --  checks, each folding a whole property: twenty-two thousand entries
      --  are walked, but the tally stays a number a human can read.
      use BBChess.Embedded_Book;
      Pos        : Position_Type;
      Move       : Move_Type;
      Prev       : Bitboard := 0;
      Sorted     : Boolean := Entries'Length > 0;
      Draws_Legal : Boolean := True;
   begin
      for I in Entries'Range loop
         Sorted := Sorted and then Entries (I).Key >= Prev;
         Prev := Entries (I).Key;
      end loop;
      Assert (Sorted, "the embedded book is non-empty and sorted by key");
      --  Sorted matters: Probe binary-searches it.

      Use_Embedded_Book;
      Assert (Book_Loaded and then Using_Embedded_Book,
              "the embedded book becomes the active one");

      Pos := Start_Position;
      Assert (Probe (Pos, Move) and then Move /= Empty_Move
              and then Is_Legal (Pos, Move),
              "the embedded book answers the initial position with a legal move");

      --  The draw is weighted-random, so repeat it: every answer must stay a
      --  legal move of the position (a corrupted table would eventually
      --  return one that is not). The same repeat catches a generator left at
      --  its elaboration state: the draw would then be the same every time and
      --  the engine would play one fixed opening move in every game.
      declare
         First_Move : Move_Type := Empty_Move;
         Varied     : Boolean := False;
      begin
         for Try in 1 .. 20 loop
            Draws_Legal := Draws_Legal
              and then Probe (Pos, Move) and then Is_Legal (Pos, Move);
            if First_Move = Empty_Move then
               First_Move := Move;
            elsif Move /= First_Move then
               Varied := True;
            end if;
         end loop;
         Assert (Draws_Legal, "twenty draws from the embedded book are legal");
         Assert (Varied, "the embedded book draws more than one move");
      end;

      Close_Book;
      Assert (not Book_Loaded, "closing releases the embedded book too");
   end Test_Embedded_Book;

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
               Write (F, [1 => Fill]);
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
               Write (F, [1 => 0]);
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
               Write (F, [1 => 0]);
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

   procedure Test_TT_Data is
      Ok : constant Boolean := TT_Data_Self_Test;
   begin
      -- Transposition-table packed payload: score / depth / bound / age /
      -- move round-trip and the self-verifying key.
      Assert (Ok, "TT data self-test failed");
      Ada.Text_IO.Put_Line ("TT data round-trip OK");
   end Test_TT_Data;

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

   procedure Test_TT_Round_Trip is
      --  Property test of the transposition table against real positions.
      --  For each one: an Exact entry must come back with the same depth,
      --  score and move and must cut even in a window that does not contain
      --  it; the depth gate must stop the cut one ply deeper; a Lower_Bound
      --  entry must cut exactly when Beta <= Score and an Upper_Bound entry
      --  exactly when Alpha >= Score. Then the safety property: whatever a
      --  probe hands back must be a move that is legal in the probed
      --  position -- a stale hash move is the one corruption that silently
      --  changes the search tree instead of failing.
      Steps : constant := 40;
      Bad   : Boolean := False;
      P     : Position_Type;
      U     : Undo_Info;
      Moves : Move_List;
      Count : Natural;
      R     : TT.Probe_Result;

      procedure Fail (What : in String) is
      begin
         Ada.Text_IO.Put_Line ("  TT property failed: " & What);
         Bad := True;
      end Fail;
   begin
      TT.Set_Size (1);
      TT.Clear;
      TT.New_Search;
      Load (P, "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1");
      for Step in 1 .. Steps loop
         Generate_Legal_Moves (P, Moves, Count);
         exit when Count = 0;
         declare
            Mv    : constant Move_Type := Moves (1 + (Step * 11) mod Count);
            Depth : constant Natural := Step mod 9;
            Score : constant Score_Type := (Step * 37) mod 401 - 200;
         begin
            TT.Clear;

            --  Exact: the tuple must round-trip and must always cut.
            TT.Store (P, Depth, TT.Exact, Score, Mv, 0);
            R := TT.Probe (P, 0, Score - 50, Score + 50, Depth);
            if not R.Hit then
               Fail ("Exact entry not found");
            elsif not R.Cut then
               Fail ("Exact entry did not cut");
            elsif R.Score /= Score or else R.Stored_Depth /= Depth
              or else R.Move /= Mv
            then
               Fail ("Exact entry came back changed");
            end if;

            --  Depth gate: the same entry is usable one ply shallower, not
            --  one ply deeper.
            R := TT.Probe (P, 0, Score - 50, Score + 50, Depth + 1);
            if not R.Hit or else R.Cut then
               Fail ("depth gate ignored");
            end if;

            --  Lower bound: a cut exactly when Beta <= Score.
            TT.Store (P, Depth, TT.Lower_Bound, Score, Mv, 0);
            R := TT.Probe (P, 0, Score - 100, Score, 0);
            if not (R.Hit and then R.Cut) then
               Fail ("Lower_Bound did not cut at Beta = Score");
            end if;
            R := TT.Probe (P, 0, Score - 100, Score + 1, 0);
            if not R.Hit or else R.Cut then
               Fail ("Lower_Bound cut above Beta");
            end if;

            --  Upper bound: a cut exactly when Alpha >= Score.
            TT.Store (P, Depth, TT.Upper_Bound, Score, Mv, 0);
            R := TT.Probe (P, 0, Score, Score + 100, 0);
            if not (R.Hit and then R.Cut) then
               Fail ("Upper_Bound did not cut at Alpha = Score");
            end if;
            R := TT.Probe (P, 0, Score - 1, Score + 100, 0);
            if not R.Hit or else R.Cut then
               Fail ("Upper_Bound cut below Alpha");
            end if;

            --  Safety: what came back must be playable in this position.
            if R.Move /= Empty_Move and then not Is_Legal (P, R.Move) then
               Fail ("probe returned an illegal move");
            end if;

            Make_Move (P, Mv, U);
         end;
      end loop;

      --  Leave the table the way the rest of the suite expects to find it.
      TT.Set_Size (TT.Default_MB);
      TT.Clear;
      Assert (not Bad, "transposition table round-trip and legality");
      Ada.Text_IO.Put_Line ("TT store/probe property OK");
   end Test_TT_Round_Trip;

   procedure Run is
   begin
      Test_See;
      Test_Polyglot;
      Test_Embedded_Book;
      Test_TT_Data;
      Test_TT_Round_Trip;
      Test_Syzygy_Root;
   end Run;

end BBChess.Self_Tests.Tables;

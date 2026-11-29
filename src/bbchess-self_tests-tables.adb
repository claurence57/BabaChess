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

with BBChess.Syzygy;
use BBChess.Syzygy;



with BBChess.Polyglot;
use BBChess.Polyglot;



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

   procedure Run is
   begin
      Test_See;
      Test_Polyglot;
      Test_TT_Data;
      Test_Syzygy_Root;
   end Run;

end BBChess.Self_Tests.Tables;

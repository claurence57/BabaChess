--
--  BabaChess : self tests (search)
--
--  Search, MultiPV, drawn roots, the fifty-move threshold, clocks and repetition.
--
--  A child of BBChess.Self_Tests: the parent runs the domains in order and
--  reports the shared tally; each check goes through BBChess.Test_Harness.
--

with Ada.Real_Time;
with Ada.Text_IO;

use Ada.Real_Time;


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




with BBChess.Search;
use BBChess.Search;


with BBChess.Clocks;
use BBChess.Clocks;

with BBChess.Hash;
use BBChess.Hash;



with BBChess.Notation;

with BBChess.Test_Harness;

package body BBChess.Self_Tests.Search is

   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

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
      -- Regression: a Cap > 0 must not silently replace Soft by Hard.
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

   procedure Run is
   begin
      Test_Search;
      Test_MultiPV;
      Test_Root_Draw;
      Test_Fifty_Move_Threshold;
      Test_Time_Management;
      Test_Soft_Hard_Search;
      Test_Repetition;
   end Run;

end BBChess.Self_Tests.Search;

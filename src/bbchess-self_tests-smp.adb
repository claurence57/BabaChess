--
--  BabaChess : self tests (smp)
--
--  Lazy SMP: helper threads produce the same best move as a single thread.
--
--  A child of BBChess.Self_Tests: the parent runs the domains in order and
--  reports the shared tally; each check goes through BBChess.Test_Harness.
--

with Ada.Text_IO;




with BBChess.Board;
use BBChess.Board;


with BBChess.Moves;
use BBChess.Moves;

with BBChess.Movegen;
use BBChess.Movegen;





with BBChess.Search;
use BBChess.Search;







with BBChess.Test_Harness;

package body BBChess.Self_Tests.Smp is

   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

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

   procedure Run is
   begin
      Test_Smp;
   end Run;

end BBChess.Self_Tests.Smp;

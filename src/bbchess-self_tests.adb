--
--  BabaChess : self tests (body)
--
--  The checks themselves live in child packages, one per domain (board,
--  position, eval, search, tables, SMP, text), so a failure in one area does
--  not mask every later check and no single file has to carry two thousand
--  lines. Each check is recorded by BBChess.Test_Harness; Run reports the
--  final tally and sets a non-zero exit status when at least one check failed.
--

with Ada.Text_IO;
with Ada.Command_Line;

with BBChess.Test_Harness;

with BBChess.Protocol.Self_Tests;
with BBChess.Self_Tests.Board;
with BBChess.Self_Tests.Position;
with BBChess.Self_Tests.Eval;
with BBChess.Self_Tests.Search;
with BBChess.Self_Tests.Tables;
with BBChess.Self_Tests.Smp;
with BBChess.Self_Tests.Text;

package body BBChess.Self_Tests is

   procedure Run is
   begin
      BBChess.Test_Harness.Reset;
      Ada.Text_IO.Put_Line ("AdaChess-BB self tests");
      Ada.Text_IO.New_Line;

      -- Protocol layer: pure parsers and captured dispatch.
      BBChess.Protocol.Self_Tests.Run;

      BBChess.Self_Tests.Board.Run;
      BBChess.Self_Tests.Position.Run;
      BBChess.Self_Tests.Eval.Run;
      BBChess.Self_Tests.Search.Run;
      BBChess.Self_Tests.Tables.Run;
      BBChess.Self_Tests.Smp.Run;
      BBChess.Self_Tests.Text.Run;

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

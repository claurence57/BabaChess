--
--  BabaChess : self tests (text)
--
--  Text handling, thread arguments and the Gives_Check predicate.
--
--  A child of BBChess.Self_Tests: the parent runs the domains in order and
--  reports the shared tally; each check goes through BBChess.Test_Harness.
--

with Ada.Text_IO;


with Interfaces;
use Interfaces;

with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Board;
use BBChess.Board;


with BBChess.Moves;
use BBChess.Moves;

with BBChess.Movegen;
use BBChess.Movegen;










with BBChess.Text;
use BBChess.Text;


with BBChess.Test_Harness;

package body BBChess.Self_Tests.Text is

   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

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

   procedure Run is
   begin
      Test_Text_Handling;
      Test_Thread_Arguments;
      Test_Gives_Check;
   end Run;

end BBChess.Self_Tests.Text;

--
--  BabaChess : self tests (eval)
--
--  Evaluation, its breakdown, scale boundaries and parameter validation.
--
--  A child of BBChess.Self_Tests: the parent runs the domains in order and
--  reports the shared tally; each check goes through BBChess.Test_Harness.
--

with Ada.Assertions;
with Ada.Environment_Variables;
with Ada.Directories;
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
with BBChess.Eval.Tables;









with BBChess.Test_Harness;

with BBChess.Tuning;
use BBChess.Tuning;

package body BBChess.Self_Tests.Eval is

   procedure Assert (Condition : in Boolean; Message : in String)
     renames BBChess.Test_Harness.Check;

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
      Pawn_PST := [others => [others => 0]];
      Knight_PST := [others => [others => 0]];
      Bishop_PST := [others => [others => 0]];
      Rook_PST := [others => [others => 0]];
      Queen_PST := [others => [others => 0]];
      King_PST := [others => [others => 0]];
      King_End_PST := [others => [others => 0]];
      Passed_Pawn_Opening := [others => 0];
      Passed_Pawn_Endgame := [others => 0];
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

   procedure Test_Parameter_Validation is
      use BBChess.Eval.Tables;
      Saved : constant Param_Array := Params;

      --  Scratch file for Load_Params: "$TMPDIR" when it is set, otherwise
      --  the current directory. The test must not depend on a build
      --  directory: it runs from the CI, from a cross build and from any
      --  shell, so no "obj/" path.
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

   procedure Run is
   begin
      Test_Eval;
      Test_Eval_Breakdown;
      Test_Eval_Scale;
      Test_Parameter_Validation;
      Test_Material_Moves;
   end Run;

end BBChess.Self_Tests.Eval;

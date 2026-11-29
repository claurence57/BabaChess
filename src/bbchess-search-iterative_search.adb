--
--  BabaChess : search (iterative deepening)
--
--  The depth loop: one aspiration-window search per iteration, the time
--  check between iterations, MultiPV line bookkeeping and the final best
--  move. It reads and writes the search context, so it is a subunit of
--  BBChess.Search rather than a child package.
--

separate (BBChess.Search)

function Iterative_Search (Ctx        : in Context_Access;
                           Position   : in Position_Type;
                           Max_Depth  : in Natural;
                           Time_Alloc : in Duration;
                           Soft_Alloc : in Duration;
                           Report     : in Boolean;
                           Collect    : in Boolean := False) return Thread_Result
is
   Result      : Thread_Result;
   Work        : Position_Type := Position;
   Best        : Move_Type := Empty_Move;
   Best_Score  : Score_Type := 0;
   --  Last *fully completed* iteration's move and score. Best/Best_Score
   --  are updated by Root_Search as the running ordering hint, but an
   --  aspiration re-search that is interrupted after its narrow pass has
   --  already overwritten Best with a move scored under an unverified
   --  bound. Only a completed iteration is allowed to be reported, so the
   --  result is snapshotted here at completion time.
   Done_Best   : Move_Type := Empty_Move;
   Done_Score  : Score_Type := 0;
   Alpha       : Score_Type := -Infinity;
   Beta        : Score_Type := Infinity;
   Score       : Score_Type;
   T0          : constant Time := Clock;
   Completed   : Boolean := False;
   Last_Depth  : Natural := 0;
   Elapsed     : Duration;
   Prev_Iter   : Duration := 0.0;
   begin
   Set_Derived_State (Work,
                      Hash.Compute (Work),
                      Material (Work),
                      Halfmove (Work),
                      Fullmove (Work));

   --  Record the root position at ply 0 of the search path so that a line
   --  returning to it is detected as a repetition (the game-history scan
   --  alone counts the root's single occurrence as G = 1, never >= 2).
   Ctx.Search_Path (0) := Hash_Key (Work);

   --  A root that is already a draw (fifty-move rule, dead position, or a
   --  threefold recorded in the game history) is not searched: the draw
   --  value is the score and any legal move will do.
   if Root_Is_Draw (Ctx, Work) then
      Result.Best  := Quick_Move (Work);
      Result.Score := Draw_Value (0);
      Result.Depth := 0;
      Result.Nodes := 0;
      if Collect then
         Root_Line_N := 1;
         Root_Lines (1).Move  := Result.Best;
         Root_Lines (1).Score := Result.Score;
      end if;
      if Report then
         --  One "depth 0" line so a GUI sees the score instead of a bare
         --  bestmove (the usual way engines report an immediate draw).
         Report_Iteration (Work, 0, 0, Result.Score, 0.0, 0, Result.Best);
      end if;
      return Result;
   end if;

   --  Syzygy DTZ root (S_Syzygy_Root, default off): in the 50-move zone,
   --  with few enough men and a DTZ win, play the move that minimises the
   --  distance to zero instead of searching. Restricted to a WDL win (a
   --  DTZ-optimal move in a draw/loss is documented as unnatural) and to
   --  the primary reporting thread (the probe is not thread-safe, and all
   --  workers search the same root). Falls through to the normal search on
   --  any failure, so the behaviour is never degraded.
   if Report
     and then Search_Params (S_Syzygy_Root) /= 0
     and then BBChess.Syzygy.Has_DTZ
     and then Popcount (Occupancy (Work))
       <= Search_Params (S_Syzygy_Root_Max_Pieces)
     and then Halfmove (Work) >= Search_Params (S_Syzygy_Root_Min_Hm)
   then
      declare
         Root_Move : Move_Type;
         Root_Wdl  : Integer;
         --  Fathom TB_WIN (see tbprobe.h); Probe_Root_Move returns the WDL
         --  as a plain Integer, so compare against the literal.
         Tb_Win    : constant Integer := 4;
      begin
         if BBChess.Syzygy.Probe_Root_Move (Work, Root_Move, Root_Wdl)
           and then Root_Wdl = Tb_Win
         then
            Result.Best := Root_Move;
            Result.Score := BBChess.Syzygy.TB_Win;
            Result.Depth := 0;
            Result.Nodes := 0;
            return Result;
         end if;
      end;
   end if;

   begin
      for D in 1 .. Max_Depth loop
         Elapsed := To_Duration (Clock - Ctx.Start_Time);
         --  Iteration-level (soft) stop: never start a new iteration
         --  once the soft target is reached, nor when the previous
         --  iteration would be repeated past it. The very first
         --  iteration is always attempted: it is the only one that can
         --  produce a move, and Hard_Alloc still cuts it short.
         if Time_Alloc > 0.0
           and then Elapsed >= Time_Alloc
         then
            exit;
         end if;
         if Soft_Alloc > 0.0
           and then D > 1
           and then (Elapsed >= Soft_Alloc
                     or else Elapsed + Prev_Iter > Soft_Alloc)
         then
            exit;
         end if;

         --  Age the history heuristics between iterations: halve every
         --  entry so the previous iteration's cutoffs keep a decreasing
         --  influence and the ordering tracks the current tree instead of
         --  saturating. Init_Context zeroes both tables at the start of
         --  every search, so the first iteration would halve ~598k zeros:
         --  skip it (0 / 2 = 0, so the result is identical).
         if D > 1 then
            for S in Color_Type loop
               for F in Square_Type loop
                  for T in Square_Type loop
                     Ctx.History (S, F, T) := Ctx.History (S, F, T) / 2;
                  end loop;
               end loop;
            end loop;
            for K in 0 .. 767 loop
               for J in 0 .. 767 loop
                  Ctx.Cont_History (K, J) := Ctx.Cont_History (K, J) / 2;
               end loop;
            end loop;
         end if;

         if D = 1 then
            Alpha := -Infinity;
            Beta  := Infinity;
            Best := Root_Search (Ctx, Work, D, Best, Alpha, Beta, Score,
                                 Collect);
         else
            Alpha := Best_Score - Aspiration_Window;
            Beta  := Best_Score + Aspiration_Window;
            Best := Root_Search (Ctx, Work, D, Best, Alpha, Beta, Score,
                                 Collect);
            if Search_Params (S_Asp_Grow) /= 0 then
               --  Widen only the failing side, doubling the margin, and
               --  fall back to the full window once it gets large.
               declare
                  Delta_W : Score_Type := Aspiration_Window;
               begin
                  while Score <= Alpha or else Score >= Beta loop
                     Delta_W := 2 * Delta_W;
                     if Delta_W > 1_000 then
                        Alpha := -Infinity;
                        Beta  := Infinity;
                     elsif Score <= Alpha then
                        Alpha := Score_Type'Max (-Infinity, Score - Delta_W);
                     else
                        Beta := Score_Type'Min (Infinity, Score + Delta_W);
                     end if;
                     Best := Root_Search (Ctx, Work, D, Best,
                                          Alpha, Beta, Score, Collect);
                     exit when Alpha = -Infinity and then Beta = Infinity;
                  end loop;
               end;
            elsif Score <= Alpha or else Score >= Beta then
               Alpha := -Infinity;
               Beta  := Infinity;
               Best := Root_Search (Ctx, Work, D, Best, Alpha, Beta, Score,
                                    Collect);
            end if;
         end if;
         Best_Score := Score;
         Completed := True;
         Last_Depth := D;
         --  Snapshot the completed iteration: a later (aspiration) iteration
         --  that is interrupted must not leak its partial move/score into
         --  the reported result.
         Done_Best  := Best;
         Done_Score := Best_Score;
         --  Duration of the iteration just completed (used to estimate
         --  whether the next one can still fit under the soft target).
         Prev_Iter := To_Duration (Clock - Ctx.Start_Time) - Elapsed;

         if Report then
            --  Single-thread: report the exact counter. Lazy SMP: report
            --  the shared total, never below this worker's own count (it
            --  may already be ahead of the last poll flush).
            Report_Iteration (Work, D, Ctx.Sel_Depth, Best_Score,
                              To_Duration (Clock - T0),
                              (if Ctx.Shared_Report
                               then Node_Count_Type'Max (SMP_Counter.Value,
                                                         Ctx.Nodes_Count)
                               else Ctx.Nodes_Count),
                              Best);
         end if;

         exit when Abs (Best_Score) >= Mate_Score - 200
           or else Abs (Best_Score) >= BBChess.Syzygy.TB_Win - 100
           --  "go mate N": a mate within N moves is proven, stop here.
           or else (Mate_Limit > 0
                    and then Abs (Best_Score)
                      >= Mate_Score - Score_Type (2 * Mate_Limit));
      end loop;
   exception
      when Search_Interrupted =>
         -- Current iteration cut short by the deadline: keep the move of
         -- the last fully completed iteration (if any).
         null;
   end;

   if Completed then
      Result.Best := Done_Best;
      Result.Score := Done_Score;
      Result.Depth := Last_Depth;
   end if;
   Result.Nodes := Ctx.Nodes_Count;
   return Result;
end Iterative_Search;

--
--  AdaChess-BB : move-time allocation (soft/hard split)
--
--  Pure arithmetic, kept out of the protocol driver so that the self-test can
--  exercise it directly. BBChess.Search then uses the two limits as follows:
--  the hard limit is the deadline polled every 1024 nodes (a started iteration
--  may not run past it), while the soft limit is only checked between
--  iterations -- the search starts no new iteration once the soft limit is
--  reached or when the elapsed time plus a conservative estimate of the next
--  iteration clearly overshoots it.
--

package BBChess.Clocks is
   pragma Pure;

   --  A move budget has two limits: the iterative deepening aims to stay
   --  under Soft across iterations, while an iteration already started is
   --  allowed to run up to Hard -- never more.
   type Allocation is record
      Soft : Duration := 0.0;
      Hard : Duration := 0.0;
   end record;

   --  The allocation returned when the remaining clock is exhausted (no time
   --  left, or the move overhead already covers all of it). It is NOT a
   --  budget: the caller must answer at once instead of searching -- a
   --  bounded search must never run on a dead clock. The zeros are therefore
   --  built directly here and never through Exact, whose contract floors any
   --  budget below 1 ms up to 1 ms (so that "go movetime 0" still
   --  interrupts): passing Exact (0.0) would turn the exhaustion back into a
   --  1 ms search.
   --
   --  Do not confuse these zeros with Search_Request's Soft/Hard = 0.0, the
   --  "no deadline" convention of open-ended searches ("go infinite", an
   --  explicit depth): Clocks.Immediate is read by the UCI handler, which
   --  answers immediately instead of launching a search.
   Immediate : constant Allocation := (Soft => 0.0, Hard => 0.0);

   --  Fraction of the remaining clock reserved at all times, so the engine
   --  never plays a move with an empty clock (GUI latency, final I/O).
   Safety_Margin : constant Duration := 0.1;

   --  No allocation may exceed this many seconds when the number of moves to
   --  go is unknown (anti-spike guard); an explicit "movestogo" / "level"
   --  count lifts the ceiling.
   Max_Soft : constant Duration := 2.0;

   --  Estimated moves to go when the GUI does not provide one (the default of
   --  Time_Policy.Moves_Default).
   Moves_To_Go_Default : constant := 30;

   --  Time_Policy gathers the three knobs of the allocation: the moves-to-go
   --  estimate used when the GUI announces none, and the two fractions of the
   --  historical policy (hard = 2 x soft, increment used at 0.75). Default_Policy
   --  reproduces the historical allocation exactly.
   type Time_Policy is record
      Moves_Default : Natural := Moves_To_Go_Default;
      Hard_Mult     : Duration := 2.0;
      Inc_Frac      : Duration := 0.75;
   end record;

   Default_Policy : constant Time_Policy :=
     (Moves_Default => Moves_To_Go_Default,
      Hard_Mult     => 2.0,
      Inc_Frac      => 0.75);

   --  Exact budget ("st" / UCI movetime): soft = hard = the requested time.
   --  The caller asked for exactly this, so no clock reserve is applied.
   function Exact (Move_Time : Duration) return Allocation;

   --  Clock-based budget.
   --    Clock_Left  remaining time of the engine (seconds, > 0)
   --    Increment   per-move increment (seconds, >= 0; the UCI parser clamps
   --                a nonsensical negative value at the boundary)
   --    Moves_To_Go 0 = unknown (use Policy.Moves_Default), else the value
   --                announced by the GUI ("movestogo" / "level" moves).
   --    Policy      moves-to-go estimate and the hard / increment fractions.
   --
   --  An exhausted clock is NOT a clock-based budget: Clock_Left <= 0, or a
   --  move overhead that already covers the whole clock, is answered with
   --  Immediate instead (see Time_For_Next_Move) -- a bounded search must
   --  never run on a dead clock. The precondition states that contract.
   function Clock_Based (Clock_Left    : Duration;
                         Increment     : Duration;
                         Moves_To_Go   : Natural;
                         Policy        : Time_Policy := Default_Policy)
     return Allocation
     with Pre  => Clock_Left > 0.0 and then Increment >= 0.0,
          Post => Clock_Based'Result.Soft <= Clock_Based'Result.Hard;

end BBChess.Clocks;

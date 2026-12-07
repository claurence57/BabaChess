--
--  BabaChess : the engine's tunable parameters, in one place
--
--  One package owns the tuning surface: the enumeration of every parameter,
--  its default (the value the reference build ships), its allowed range, and
--  the current value the search reads.
--
--  The values live here rather than in BBChess.Search or BBChess.Eval.Tables
--  so that one table answers "what can be tuned, what is the default, what is
--  allowed". The owners keep a rename of the arrays (Search_Params, Params),
--  which compiles to the same indexed load: the hot path does not change
--  shape and the readers do not change text.
--
--  Overrides arrive at start-up through the "--params FILE" argument, one
--  "NAME value" line per parameter, and "--dump-params" prints the current
--  values in the same format. The names are the enumeration literals' own
--  images, so renaming a literal renames a user-facing parameter.
--

package BBChess.Tuning is

   type Search_Param_Id is
     (S_Futility_Margin,
      S_Futility_Base,
      S_Razor_Margin,
      S_Aspiration_Window,
      S_Delta_Margin,
      S_Max_Q_Depth,
      S_Null_Red_Base,
      S_Null_Red_Div,
      S_Lmp_Base,
      S_Lmp_Quad,
      S_Check_Ext_Min_Depth,
      S_Check_Ext_Ply_Guard,
      S_Counter_Score,
      S_Cont_History_Weight,
      S_History_Max,
      --  Experimental search features (each neutral at its default).
      S_Rfp_Depth,        -- reverse futility up to this depth (1 = historical)
      S_Rfp_Step,         -- extra RFP margin per ply beyond depth 1
      S_Qs_TT,            -- 1 = quiescence probes / stores the TT
      --  Time allocation (BBChess.Clocks.Clock_Based), in hundredths where a
      --  fraction is meant: defaults reproduce the historical policy.
      S_Tm_Div,           -- moves-to-go estimate when the GUI announces none
      S_Tm_Hard_100,      -- hard limit, in percent of the soft one
      S_Tm_Inc_100,       -- increment added to the soft budget, in percent
      S_Bad_Capture,      -- 1 = SEE-losing captures ordered after quiet moves
      --  Transposition-table replacement policy (S_Tt_Replace = 1): each slot
      --  gets a keep-score (depth + PV bonus - age penalty) and the lower of
      --  the two is replaced; 0 keeps the historical depth/age rule.
      S_Tt_Replace,       -- 1 = scored (depth + PV - age) replacement
      S_Tt_Pv_Bonus,      -- plies of extra value for an exact (PV) entry
      S_Tt_Age_Penalty,   -- value lost by an entry of an older generation
      --  ProbCut: at a non-PV node deep enough, a capture with a high static
      --  exchange value (>= S_Probcut_Margin) is searched with beta raised by
      --  that margin and a reduced depth; if the probe already beats the
      --  raised bound the node is refuted without the full-width search.
      S_Probcut,          -- 1 = ProbCut enabled
      S_Probcut_Depth,    -- minimum remaining depth
      S_Probcut_Margin,   -- beta raise and SEE threshold (centipawns)
      S_Probcut_Red,      -- depth reduction of the probe
      S_Probcut_Max,      -- maximum number of captures probed
      S_Lmr_Hist,         -- history units per LMR ply adjustment (0 = off)
      S_Asp_Grow,         -- 1 = aspiration window widened gradually
      --  Syzygy DTZ root (0 = off): when on, a root position in the 50-move
      --  zone (halfmove >= S_Syzygy_Root_Min_Hm) with at most
      --  S_Syzygy_Root_Max_Pieces men is played by the DTZ-optimal move.
      S_Syzygy_Root,          -- 1 = probe DTZ at the root
      S_Syzygy_Root_Max_Pieces,
      S_Syzygy_Root_Min_Hm,
      --  Contempt (the value of a draw, UCI option "Contempt"): a drawn
      --  position is scored -S_Contempt for the side to move. Positive values
      --  make the engine avoid draws, negative ones make it seek them; 0 (the
      --  default) is the objective value and leaves the search bit-identical.
      --  Applied to the search's draws only (repetition, stalemate, dead
      --  positions, the fifty-move draw), never to a Syzygy verdict.
      S_Contempt);

   type Search_Param_Array is array (Search_Param_Id) of Integer;

   type Search_Real_Param_Id is
     (S_Lmr_Base,
      S_Lmr_Divisor);

   type Search_Real_Param_Array is array (Search_Real_Param_Id) of Float;

   --  Defaults: the values the reference build ships. Search_Values starts as
   --  a copy, so running without a --params file reproduces the historical
   --  behaviour exactly.
   Search_Defaults : constant Search_Param_Array :=
     [S_Futility_Margin      => 180,
      S_Futility_Base        => 120,
      S_Razor_Margin         => 300,
      S_Aspiration_Window    => 40,
      S_Delta_Margin         => 200,
      S_Max_Q_Depth          => 8,
      S_Null_Red_Base        => 3,
      S_Null_Red_Div         => 4,
      S_Lmp_Base             => 4,
      S_Lmp_Quad             => 1,
      S_Check_Ext_Min_Depth  => 1,
      S_Check_Ext_Ply_Guard  => 4,
      S_Counter_Score        => 800_000,
      S_Cont_History_Weight  => 6,
      S_History_Max          => 16_384,
      --  Search campaign (DEVELOPMENT.md §71): RFP up to depth 6, the
      --  quiescence TT, SEE-losing captures after the quiet moves and the
      --  gradual aspiration window are on (combined SPRT PASS, +93 Elo).
      S_Rfp_Depth            => 6,
      S_Rfp_Step             => 80,
      S_Qs_TT                => 1,
      --  Time allocation: divisor 30, hard = 2 x soft, 75 % of the increment
      --  (the historical policy, now tunable; see BBChess.Clocks).
      S_Tm_Div               => 30,
      S_Tm_Hard_100          => 200,
      S_Tm_Inc_100           => 75,
      S_Bad_Capture          => 1,
      --  TT replacement policy: keep-score = depth + PV bonus - age penalty,
      --  the lower of the two bucket entries makes way (0 = the historical
      --  "deeper wins, stale first" rule). SPRT PASS vs the previous build at
      --  20 000 nodes/move, Hash 8 MiB: +8,1 +/- 2,9 Elo (nElo +42 +/- 15,
      --  LLR +2,97, H1 accepted at 2022 games); the released setting
      --  (10+0.1, Hash 64 MiB) gives +8,7 +/- 17,7 over 800 games, i.e. the
      --  same point estimate, unresolved -- DEVELOPMENT.md §93.
      S_Tt_Replace           => 1,
      S_Tt_Pv_Bonus          => 4,
      S_Tt_Age_Penalty       => 24,
      --  ProbCut (S_Probcut): at a non-PV node deep enough, a capture with a
      --  static exchange value >= S_Probcut_Margin is searched with beta
      --  raised by that margin at a reduced depth; a probe that beats the
      --  raised bound refutes the node without the full-width search.
      --  SPRT PASS vs the previous build at 20 000 nodes/move, Hash 8 MiB:
      --  +38,2 +/- 14,3 Elo (nElo +44 +/- 16, LLR +2,96, H1 at 1744 games)
      --  with margin 170 / max 8; margin 200 / max 3 was neutral
      --  (-0,0 +/- 10,5 over 3000 games) -- DEVELOPMENT.md §94.
      S_Probcut              => 1,
      S_Probcut_Depth        => 5,
      S_Probcut_Margin       => 170,
      S_Probcut_Red          => 4,
      S_Probcut_Max          => 8,
      S_Lmr_Hist             => 8_192,
      S_Asp_Grow             => 1,
      --  Syzygy DTZ root: off by default (strict SPRT baseline).
      S_Syzygy_Root          => 0,
      S_Syzygy_Root_Max_Pieces => 7,
      S_Syzygy_Root_Min_Hm   => 80,
      --  Draw value (UCI "Contempt"): 0 = an objective draw, which keeps the
      --  search tree identical; positive values make the engine avoid draws.
      S_Contempt             => 0];

   Search_Real_Defaults : constant Search_Real_Param_Array :=
     [S_Lmr_Base     => 0.75,
      S_Lmr_Divisor  => 2.25];

   --  Allowed ranges: Apply clamps a value to them. The integer ranges also
   --  keep the search arithmetic (margins multiplied by the depth, ordering
   --  scores) well inside a 32-bit Integer.
   Search_Min : constant Search_Param_Array :=
     [S_Futility_Margin      => -32_000,
      S_Futility_Base        => -32_000,
      S_Razor_Margin         => -32_000,
      S_Aspiration_Window    => 0,
      S_Delta_Margin         => 0,
      S_Max_Q_Depth          => 0,
      S_Null_Red_Base        => 0,
      S_Null_Red_Div         => 1,
      S_Lmp_Base             => 0,
      S_Lmp_Quad             => 0,
      S_Check_Ext_Min_Depth  => 0,
      S_Check_Ext_Ply_Guard  => 0,
      S_Counter_Score        => 0,
      S_Cont_History_Weight  => 0,
      S_History_Max          => 0,
      S_Rfp_Depth            => 0,
      S_Rfp_Step             => 0,
      S_Qs_TT                => 0,
      S_Tm_Div               => 1,
      S_Tm_Hard_100          => 100,
      S_Tm_Inc_100           => 0,
      S_Bad_Capture          => 0,
      S_Tt_Replace           => 0,
      S_Tt_Pv_Bonus          => 0,
      S_Tt_Age_Penalty       => 0,
      S_Probcut              => 0,
      S_Probcut_Depth        => 0,
      S_Probcut_Margin       => 0,
      S_Probcut_Red          => 0,
      S_Probcut_Max          => 0,
      S_Lmr_Hist             => 0,
      S_Asp_Grow             => 0,
      S_Syzygy_Root          => 0,
      S_Syzygy_Root_Max_Pieces => 0,
      S_Syzygy_Root_Min_Hm   => 0,
      S_Contempt             => -100];

   Search_Max : constant Search_Param_Array :=
     [S_Futility_Margin      => 32_000,
      S_Futility_Base        => 32_000,
      S_Razor_Margin         => 32_000,
      S_Aspiration_Window    => 32_000,
      S_Delta_Margin         => 32_000,
      S_Max_Q_Depth          => 128,
      S_Null_Red_Base        => 128,
      S_Null_Red_Div         => 128,
      S_Lmp_Base             => 256,
      S_Lmp_Quad             => 8,
      S_Check_Ext_Min_Depth  => 4,
      S_Check_Ext_Ply_Guard  => 64,
      S_Counter_Score        => 799_999,
      --  Bounded to keep the quiet-move ordering term sane: at the default
      --  History_Max (16_384) the largest term is 16_384 * (1 + 40) = 671_744,
      --  below the counter (800_000) and killer (900_000) scores. The default
      --  (6) and the SPSA range (<= 18) are unaffected. NOTE: raising
      --  History_Max towards its 1_000_000 maximum can still put a quiet move
      --  above those scores (deliberate allowance: History_Max is not tuned).
      S_Cont_History_Weight  => 40,
      -- S_History_Max may exceed Cont_Value'Last (16_384): the continuation
      -- history is then saturated at 16_384 by the second clamp in
      -- Bump_Cont_History. Both values stay far inside a 32-bit Integer. The
      -- max is deliberately NOT lowered to 16_384 because a params file that
      -- requests a larger value is well-formed and its (already documented)
      -- behaviour must not change; History_Max is not tuned by spsa.py.
      S_History_Max          => 1_000_000,
      S_Rfp_Depth            => 16,
      S_Rfp_Step             => 1_000,
      S_Qs_TT                => 1,
      S_Tm_Div               => 200,
      S_Tm_Hard_100          => 800,
      S_Tm_Inc_100           => 300,
      S_Bad_Capture          => 1,
      S_Tt_Replace           => 1,
      S_Tt_Pv_Bonus          => 64,
      S_Tt_Age_Penalty       => 128,
      S_Probcut              => 1,
      S_Probcut_Depth        => 16,
      S_Probcut_Margin       => 32_000,
      S_Probcut_Red          => 16,
      S_Probcut_Max          => 64,
      S_Lmr_Hist             => 1_000_000,
      S_Asp_Grow             => 1,
      S_Syzygy_Root          => 1,
      S_Syzygy_Root_Max_Pieces => 64,
      S_Syzygy_Root_Min_Hm   => 100,
      S_Contempt             => 100];

   --  Current values, read by the search through a rename of its own.
   Search_Values      : Search_Param_Array      := Search_Defaults;
   Search_Real_Values : Search_Real_Param_Array := Search_Real_Defaults;

   procedure Apply (Id : in Search_Param_Id; Value : in Integer);
   --  Store Value, clamped to Search_Min .. Search_Max (the setter's rule).

   procedure Apply (Id : in Search_Real_Param_Id; Value : in Float);
   --  Store a real parameter. No range: the LMR formula is defined for any
   --  positive divisor and the caller rebuilds the table.

   function Lookup (Name : in String; Id : out Search_Param_Id) return Boolean;
   --  Case-insensitive name to enumeration literal. False when unknown, in
   --  which case Id is meaningless and must not be used.

   function Lookup (Name : in String; Id : out Search_Real_Param_Id)
     return Boolean;
   --  Same, for the real parameters.

   --  Evaluation parameters: the same contract as the search ones, except that
   --  a value outside its range raises (the tuner must see its mistake) rather
   --  than being clamped.
   type Param_Id is
     (P_Pawn, P_Knight, P_Bishop, P_Rook, P_Queen,
      P_Bishop_Pair_Op, P_Bishop_Pair_Eg,
      P_Mobility_N, P_Mobility_B, P_Mobility_R, P_Mobility_Q,
      P_Mobility_N_Eg, P_Mobility_B_Eg, P_Mobility_R_Eg, P_Mobility_Q_Eg,
      P_Rook7_Op, P_Rook7_Eg, P_Rook7_King,
      P_RookOpen_Op, P_RookOpen_Eg, P_RookSemi_Op, P_RookSemi_Eg,
      P_RookConn_Op, P_RookConn_Eg,
      P_Doubled_Op, P_Doubled_Eg, P_Isolated_Op, P_Isolated_Eg,
      P_Protected_Op, P_Protected_Eg, P_Outside_Op, P_Outside_Eg,
      P_Shield1, P_Shield2, P_Shield3, P_OpenFile, P_Storm,
      P_Atk_N, P_Atk_B, P_Atk_R, P_Atk_Q, P_Exposed,
      P_Threat_Pawn, P_Threat_Minor,
      P_Passed_Rear, P_Passed_Blocked, P_PKing_Them, P_PKing_Us,
      P_Scale_NoPawn,
      P_Mob_Area,
      P_KS_Lo, P_KS_Hi);

   type Param_Array is array (Param_Id) of Integer;

   Eval_Defaults : constant Param_Array :=
     [P_Pawn            => 100,
      P_Knight          => 320,
      P_Bishop          => 330,
      P_Rook            => 484,
      P_Queen           => 996,
      P_Bishop_Pair_Op  => 26,
      P_Bishop_Pair_Eg  => 57,
      P_Mobility_N      => 4,
      P_Mobility_B      => 6,
      P_Mobility_R      => 6,
      P_Mobility_Q      => 3,
      --  Endgame mobility weights, tuned independently of the opening ones.
      P_Mobility_N_Eg   => 2,
      P_Mobility_B_Eg   => 2,
      P_Mobility_R_Eg   => 6,
      P_Mobility_Q_Eg   => 9,
      P_Rook7_Op        => 3,
      P_Rook7_Eg        => 25,
      P_Rook7_King      => 37,
      P_RookOpen_Op     => 40,
      P_RookOpen_Eg     => -8,
      P_RookSemi_Op     => 22,
      P_RookSemi_Eg     => 16,
      P_RookConn_Op     => 10,
      P_RookConn_Eg     => 20,
      P_Doubled_Op      => 20,
      P_Doubled_Eg      => 7,
      P_Isolated_Op     => 8,
      P_Isolated_Eg     => 12,
      P_Protected_Op    => 36,
      P_Protected_Eg    => 48,
      P_Outside_Op      => -14,
      P_Outside_Eg      => 31,
      P_Shield1         => 12,
      P_Shield2         => 4,
      P_Shield3         => -3,
      P_OpenFile        => 8,
      P_Storm           => -1,
      P_Atk_N           => 12,
      P_Atk_B           => 12,
      P_Atk_R           => 2,
     P_Atk_Q           => 16,
     P_Exposed         => 4,
     P_Threat_Pawn     => 9,
     P_Threat_Minor    => 6,
     --  Passed pawns: 1 = the rear pawn of a doubled passer gets no passed
     --  bonus; Blocked = % of the row bonus kept when the stop square is
     --  occupied (100 = no effect); king proximity to the stop square, in
     --  eighths of a centipawn per square and per unit of the row weight.
     P_Passed_Rear     => 1,
     P_Passed_Blocked  => 56,
     P_PKing_Them      => 29,
     P_PKing_Us        => 16,
     --
     --  Mobility area was measured beneficial after the Texel tuning
     --  (DEVELOPMENT.md §73) and stays enabled.
     --
     --  Endgame scaling, out of 64 (P_Scale_NoPawn 0 = off). A lone minor
     --  with no pawn of its own can only win by a smothered mate, and the
     --  position is otherwise a draw (e.g. Kieseritzky-Jaenisch); Scale_Factor
     --  keeps a small residue when enemy pawns can still mate.
     P_Scale_NoPawn    => 1,
     --  1 = mobility ignores the squares attacked by enemy pawns.
     P_Mob_Area        => 1,
     --  King safety phase gate: full above Hi, none at or below Lo, linear
     --  in between. Hi <= Lo is the historical hard gate at Lo.
     P_KS_Lo           => 20,
     P_KS_Hi           => 20];

   Eval_Values : Param_Array := Eval_Defaults;

   --  Allowed ranges of the evaluation parameters, expressed as data instead
   --  of the case statement that used to hold them: piece values, switches
   --  (0/1), percentages and everything else.
   Eval_Min : constant Param_Array :=
     [P_Pawn            => 0,
      P_Knight          => 0,
      P_Bishop          => 0,
      P_Rook            => 0,
      P_Queen           => 0,
      P_Passed_Rear     => 0,
      P_Scale_NoPawn    => 0,
      P_Mob_Area        => 0,
      P_Passed_Blocked  => 0,
      P_KS_Lo           => 0,
      P_KS_Hi           => 0,
      others            => -10_000];

   Eval_Max : constant Param_Array :=
     [P_Pawn            => 10_000,
      P_Knight          => 10_000,
      P_Bishop          => 10_000,
      P_Rook            => 10_000,
      P_Queen           => 10_000,
      P_Passed_Rear     => 1,
      P_Scale_NoPawn    => 1,
      P_Mob_Area        => 1,
      P_Passed_Blocked  => 100,
      P_KS_Lo           => 100,
      P_KS_Hi           => 100,
      others            => 10_000];

end BBChess.Tuning;

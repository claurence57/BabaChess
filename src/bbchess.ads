--
--  AdaChess-BB - Smart Chess Engine (bitboard edition)
--
--  BabaChess: the BBChess hierarchy. The units fall in three groups:
--    * declared pure (no mutable state of their own): Pieces, Clocks.
--      Several others are pure in practice (Board, Moves, Movegen, Fen,
--      Eval, See, Perft, Text, Notation) without declaring it;
--    * read-only tables built once at elaboration (pragma
--      Elaborate_Body): Attacks, Hash;
--    * explicit session state: Protocol (the position, the clocks and
--      the UCI session), Search (the transposition table, the game
--      history and the search parameters), Search.TT, Polyglot (the
--      opening book), Syzygy (the tablebase state), Eval.Tables and
--      Tunable (the parameter tables and their loaders). The mutable
--      state lives in those packages or in the position records passed
--      around, never hidden inside the pure units.
--

package BBChess is

   pragma Pure (BBChess);

end BBChess;

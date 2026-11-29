--
--  AdaChess-BB : perft
--
--  Perft counts the number of leaf nodes at a given depth, assuming
--  perfect legal move generation. It is the standard correctness oracle
--  for a move generator / make-unmake pair.
--

with Interfaces;

with BBChess.Board;
use BBChess.Board;

package BBChess.Perft is

   --  A perft leaf count can exceed 2**31 (Kiwipete at depth 6 already
   --  counts 8.03 billion leaves), so the counter is 64 bits wide: the
   --  recursive sum can no longer silently wrap the way the former
   --  Natural did in release builds (a negative count was reported
   --  instead of being refused).
   type Count_Type is new Interfaces.Unsigned_64;

   function Nodes (Position : in out Position_Type; Depth : in Natural)
     return Count_Type;
   -- Number of legal move sequences of length Depth from Position.

end BBChess.Perft;

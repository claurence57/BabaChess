--
--  AdaChess-BB : Zobrist hashing
--
--  Provides a 64-bit key for a position. The key is part of the private
--  derived state (read with Board.Hash_Key, written through
--  Board.Set_Derived_State); Make_Move updates it incrementally when hashing
--  is enabled, while Load and Start_Position initialise it with Compute.
--

with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Board;
use BBChess.Board;

with BBChess.Switches;
use BBChess.Switches;

package BBChess.Hash is

   pragma Elaborate_Body (BBChess.Hash);

   function Compute (Position : in Position_Type) return Bitboard;
   -- Deterministic key of the whole position state.

   -- Zobrist deltas used by Make_Move for incremental key updates. XORing
   -- these in/out reproduces exactly the value of Compute.
   function Piece_Key (Piece : in Piece_Type; Square : in Square_Type)
     return Bitboard with Inline;
   function Side_Key return Bitboard with Inline;
   function Castle_Key (Color : in Color_Type; Side : in Castle_Side_Type)
     return Bitboard with Inline;
   function Ep_Key (File : in Natural) return Bitboard with Inline;

   procedure Set_Keys_Enabled (State : in Switch);
   function  Keys_Enabled return Boolean with Inline;
   -- When enabled, Make_Move updates Position.Key incrementally (used by the
   -- search / transposition table). Disabled by default so move generation
   -- and perft do not pay for hashing.

end BBChess.Hash;

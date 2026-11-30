--
--  BabaChess : switches
--
--  The engine toggles that come from UCI ("Syzygy50MoveRule", "UCI" output,
--  transposition-table keys) took a Boolean parameter, which reads at the
--  call site as a bare literal: Set_UCI_Mode (True) says nothing about which
--  way round it is, and the protocol text still has to be turned into that
--  literal. One named enumeration keeps both conversions explicit -- and a
--  swapped literal becomes a compile error instead of a silent behaviour
--  change.
--

package BBChess.Switches is
   pragma Pure;

   type Switch is (Off, On);

   function From_Boolean (Value : in Boolean) return Switch is
     (if Value then On else Off);
   --  Boundary conversion for the protocol text ("true" / "false").

   function To_Boolean (Value : in Switch) return Boolean is
     (Value = On);
   --  Back to the internal flag representation.

   pragma Inline (From_Boolean);
   pragma Inline (To_Boolean);

end BBChess.Switches;

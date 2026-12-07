--
--  BabaChess : tunable parameters (body)
--

with Ada.Characters.Handling;
use Ada.Characters.Handling;

package body BBChess.Tuning is

   procedure Apply (Id : in Search_Param_Id; Value : in Integer) is
   begin
      if Value < Search_Min (Id) then
         Search_Values (Id) := Search_Min (Id);
      elsif Value > Search_Max (Id) then
         Search_Values (Id) := Search_Max (Id);
      else
         Search_Values (Id) := Value;
      end if;
   end Apply;

   procedure Apply (Id : in Search_Real_Param_Id; Value : in Float) is
   begin
      Search_Real_Values (Id) := Value;
   end Apply;

   function Lookup (Name : in String; Id : out Search_Param_Id) return Boolean is
      U : constant String := To_Upper (Name);
   begin
      for This in Search_Param_Id loop
         if U = Search_Param_Id'Image (This) then
            Id := This;
            return True;
         end if;
      end loop;
      return False;
   end Lookup;

   function Lookup (Name : in String; Id : out Search_Real_Param_Id)
     return Boolean
   is
      U : constant String := To_Upper (Name);
   begin
      for This in Search_Real_Param_Id loop
         if U = Search_Real_Param_Id'Image (This) then
            Id := This;
            return True;
         end if;
      end loop;
      return False;
   end Lookup;

end BBChess.Tuning;

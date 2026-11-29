--
--  AdaChess-BB : tunable-parameter plumbing (body)
--

with Ada.Text_IO;
with Ada.IO_Exceptions;

package body BBChess.Tunable is

   procedure Put (Name : in String; Value : in Integer) is
   begin
      Ada.Text_IO.Put_Line (Name & " " & Integer'Image (Value));
   end Put;

   procedure Put (Name : in String; Value : in Float) is
   begin
      Ada.Text_IO.Put_Line (Name & " " & Float'Image (Value));
   end Put;

   procedure Load_File (File_Name : in String) is
      F    : Ada.Text_IO.File_Type;
      Line : String (1 .. 256);
      Last : Natural;
   begin
      Ada.Text_IO.Open (F, Ada.Text_IO.In_File, File_Name);
      while not Ada.Text_IO.End_Of_File (F) loop
         Ada.Text_IO.Get_Line (F, Line, Last);
         --  A line longer than the buffer would be read back as a second
         --  (garbage) entry and silently misparsed; skip the remainder and
         --  warn instead.
         if Last = Line'Last and then not Ada.Text_IO.End_Of_Line (F) then
            Skip_Long : while not Ada.Text_IO.End_Of_File (F) loop
               Ada.Text_IO.Get_Line (F, Line, Last);
               exit Skip_Long when Last < Line'Last;
            end loop Skip_Long;
            Ada.Text_IO.Put_Line
              ("warning: params line longer than" & Natural'Image (Line'Last)
               & " characters, skipped: " & File_Name);
         else
            declare
               S        : constant String := Line (1 .. Last);
               I        : Natural := S'First;
               Name_End : Natural;
            begin
               while I <= S'Last and then S (I) = ' ' loop
                  I := I + 1;
               end loop;
               Name_End := I;
               while Name_End <= S'Last and then S (Name_End) /= ' ' loop
                  Name_End := Name_End + 1;
               end loop;
               if Name_End > I then
                  declare
                     Name   : constant String := S (I .. Name_End - 1);
                     VStart : Natural := Name_End;
                  begin
                     while VStart <= S'Last and then S (VStart) = ' ' loop
                        VStart := VStart + 1;
                     end loop;
                     if VStart <= S'Last then
                        declare
                           V : constant String := S (VStart .. S'Last);
                        begin
                           declare
                              Int_Value  : Integer := 0;
                              Is_Integer : Boolean := True;
                           begin
                              --  Only Integer'Value syntax errors enter the
                              --  real fallback. A Constraint_Error raised by
                              --  a setter is a rejected value and must
                              --  propagate, not be silently reclassified as
                              --  a real parameter.
                              begin
                                 Int_Value := Integer'Value (V);
                              exception
                                 when Constraint_Error =>
                                    Is_Integer := False;
                              end;
                              if Is_Integer then
                                 Set_Integer (Name, Int_Value);
                              else
                                 declare
                                    Real_Value : Float := 0.0;
                                    Is_Real    : Boolean := True;
                                 begin
                                    begin
                                       Real_Value := Float'Value (V);
                                    exception
                                       when Constraint_Error =>
                                          Is_Real := False;
                                    end;
                                    if Is_Real then
                                       Set_Real (Name, Real_Value);
                                    end if;
                                 end;
                              end if;
                           end;
                        end;
                     end if;
                  end;
               end if;
            end;
         end if;
      end loop;
      Ada.Text_IO.Close (F);
   exception
      when Ada.IO_Exceptions.Name_Error =>
         Ada.Text_IO.Put_Line ("warning: cannot open params file " & File_Name);
      when others =>
         if Ada.Text_IO.Is_Open (F) then
            Ada.Text_IO.Close (F);
         end if;
         raise;
   end Load_File;

end BBChess.Tunable;

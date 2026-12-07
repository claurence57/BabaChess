--
--  AdaChess-BB : FEN loading (body)
--
--  Strict six-field parser. Each field has its own lexical helper; a
--  malformed field raises Constraint_Error naming the field number and the
--  rejected value instead of being silently fixed up. Only two normalisations
--  remain, both documented and tested: an impossible castling right (king or
--  rook not home) is dropped after the field is lexically validated, and a
--  syntactically valid but unusable en-passant target is normalised to none.

with BBChess.Hash;
use BBChess.Hash;

with BBChess.Pieces;
use BBChess.Pieces;

with BBChess.Attacks;
use BBChess.Attacks;

with BBChess.Eval;
use BBChess.Eval;

with BBChess.Movegen;
use BBChess.Movegen;

package body BBChess.Fen is

   procedure Reject (Number : in Positive; Name  : in String;
                     Value  : in String; Reason : in String);
   pragma No_Return (Reject);
   --  Raise with the field number, its name and the rejected value: the
   --  diagnosis must name the field, not just say "bad FEN".

   procedure Reject (Number : in Positive; Name  : in String;
                     Value  : in String; Reason : in String) is
   begin
      raise Constraint_Error with
        "FEN field" & Integer'Image (Number) & " (" & Name & "): "
        & Reason & " '" & Value & "'";
   end Reject;

   --  Split Text into its space separated fields, field I (1-based).
   function Field (Text : in String; I : in Positive) return String is
      Idx     : Positive := Text'First;
      Current : Natural := 1;
      Start   : Positive;
   begin
      while Current < I loop
         -- Skip leading spaces.
         while Idx <= Text'Last and then Text (Idx) = ' ' loop
            Idx := Idx + 1;
         end loop;
         if Idx > Text'Last then
            return "";
         end if;
         -- Skip the token.
         while Idx <= Text'Last and then Text (Idx) /= ' ' loop
            Idx := Idx + 1;
         end loop;
         Current := Current + 1;
      end loop;

      while Idx <= Text'Last and then Text (Idx) = ' ' loop
         Idx := Idx + 1;
      end loop;
      Start := Idx;
      while Idx <= Text'Last and then Text (Idx) /= ' ' loop
         Idx := Idx + 1;
      end loop;
      return Text (Start .. Idx - 1);
   end Field;

   function Field_Required (Text   : in String;
                            Number : in Positive;
                            Name   : in String) return String is
      Value : constant String := Field (Text, Number);
   begin
      if Value'Length = 0 then
         Reject (Number, Name, "", "missing");
      end if;
      return Value;
   end Field_Required;

   function Kind_Of (C : in Character) return Kind_Type is
   begin
      case C is
         when 'P' | 'p' => return Pawn;
         when 'N' | 'n' => return Knight;
         when 'B' | 'b' => return Bishop;
         when 'R' | 'r' => return Rook;
         when 'Q' | 'q' => return Queen;
         when 'K' | 'k' => return King;
         when others =>
            raise Constraint_Error with
              "FEN field 1 (board): invalid piece '" & C & "'";
      end case;
   end Kind_Of;

   function File_Index (C : in Character) return Natural is
   begin
      case C is
         when 'a' => return 0;
         when 'b' => return 1;
         when 'c' => return 2;
         when 'd' => return 3;
         when 'e' => return 4;
         when 'f' => return 5;
         when 'g' => return 6;
         when 'h' => return 7;
         when others =>
            raise Constraint_Error with
              "FEN field 4 (en passant): invalid file '" & C & "'";
      end case;
   end File_Index;

   --  Field 1: the board. Ranks are given top (rank 8) to bottom (rank 1);
   --  every rank must describe exactly eight squares and eight ranks must be
   --  present, so a short rank, a long rank or trailing junk is rejected
   --  instead of silently misaligning every following rank.
   procedure Parse_Board (Text : in String; Pos : in out Position_Type) is
      Board : constant String := Field_Required (Text, 1, "board");
      Idx   : Positive := Board'First;
   begin
      for Rank_Token in 0 .. 7 loop
         declare
            Rank_Index : constant Integer := 7 - Rank_Token;
            File_Index_Of_Piece : Integer := 0;
         begin
            while File_Index_Of_Piece <= 7 loop
               if Idx > Board'Last then
                  Reject (1, "board", Board, "ends before eight ranks");
               end if;
               if Board (Idx) in '1' .. '8' then
                  File_Index_Of_Piece :=
                    File_Index_Of_Piece
                    + (Character'Pos (Board (Idx)) - Character'Pos ('0'));
               elsif Board (Idx) = '/' then
                  --  A '/' inside a rank means the rank is short; reject it
                  --  instead of silently merging the next rank into it.
                  Reject (1, "board", Board, "a rank is too short");
               else
                  declare
                     C : constant Character := Board (Idx);
                  begin
                     if C in 'A' .. 'Z' then
                        Put_Piece (Pos, Make (White, Kind_Of (C)),
                                   Square_Type (Rank_Index * 8
                                                + File_Index_Of_Piece));
                     else
                        Put_Piece (Pos, Make (Black, Kind_Of (C)),
                                   Square_Type (Rank_Index * 8
                                                + File_Index_Of_Piece));
                     end if;
                     File_Index_Of_Piece := File_Index_Of_Piece + 1;
                  end;
               end if;
               Idx := Idx + 1;
            end loop;

            --  The rank must describe exactly eight squares: fewer means a
            --  short rank (rejected above) and more means a bogus digit sum,
            --  both of which would misalign every following rank.
            if File_Index_Of_Piece /= 8 then
               Reject (1, "board", Board,
                       "a rank must hold exactly eight squares");
            end if;
         end;
         if Rank_Token < 7 then
            --  Skip the mandatory '/' separator between ranks.
            if Idx > Board'Last or else Board (Idx) /= '/' then
               Reject (1, "board", Board, "missing rank separator");
            end if;
            Idx := Idx + 1;
         end if;
      end loop;

      --  Nothing may follow the eighth rank: a ninth rank (or any trailing
      --  junk) means the board field is malformed.
      if Idx <= Board'Last then
         Reject (1, "board", Board, "more than eight ranks");
      end if;
   end Parse_Board;

   --  Field 2: the side to move, exactly "w" or "b".
   function Parse_Side (Text : in String) return Color_Type is
      Value : constant String := Field_Required (Text, 2, "side to move");
   begin
      if Value = "w" then
         return White;
      elsif Value = "b" then
         return Black;
      else
         Reject (2, "side to move", Value, "must be w or b, not");
      end if;
   end Parse_Side;

   --  Field 3: castling rights. "-" or a combination of KQkq without
   --  duplicates; any other character is rejected. Whether the requested
   --  rights are materially possible (king and rook on their home squares) is
   --  checked afterwards in Load: impossible rights are normalised away, as
   --  the move generator trusts them and does not re-check the rook.
   function Parse_Castling (Text : in String) return Castle_Rights_Type is
      Value  : constant String := Field_Required (Text, 3, "castling");
      Rights : Castle_Rights_Type := [others => [others => False]];
   begin
      if Value = "-" then
         return Rights;
      end if;
      for C of Value loop
         case C is
            when 'K' =>
               if Rights (White, King_Side) then
                  Reject (3, "castling", Value, "duplicate 'K' in");
               end if;
               Rights (White, King_Side) := True;
            when 'Q' =>
               if Rights (White, Queen_Side) then
                  Reject (3, "castling", Value, "duplicate 'Q' in");
               end if;
               Rights (White, Queen_Side) := True;
            when 'k' =>
               if Rights (Black, King_Side) then
                  Reject (3, "castling", Value, "duplicate 'k' in");
               end if;
               Rights (Black, King_Side) := True;
            when 'q' =>
               if Rights (Black, Queen_Side) then
                  Reject (3, "castling", Value, "duplicate 'q' in");
               end if;
               Rights (Black, Queen_Side) := True;
            when others =>
               Reject (3, "castling", Value, "invalid character in");
         end case;
      end loop;
      return Rights;
   end Parse_Castling;

   --  Field 4: the en-passant target. "-" means none; otherwise the field
   --  must be a real square [a-h][1-8], which is enforced lexically. A
   --  lexically valid target is then only kept when it matches the side to
   --  move (rank 6 for White, rank 3 for Black), an enemy pawn actually sits
   --  on the square directly behind it and a pawn of the side to move can
   --  capture it: those checks are the documented normalisation -- an
   --  unusable target does not belong in the position (it is not part of its
   --  identity and it changes the Zobrist key), so it is dropped exactly as
   --  Make_Move drops it, rather than rejected.
   function Parse_En_Passant (Text : in String; Pos : in Position_Type)
     return En_Passant_Type
   is
      Value : constant String := Field_Required (Text, 4, "en passant");
   begin
      if Value = "-" then
         return Ep_None;
      end if;
      if Value'Length /= 2
        or else Value (Value'First) not in 'a' .. 'h'
        or else Value (Value'Last) not in '1' .. '8'
      then
         Reject (4, "en passant", Value, "invalid square:");
      end if;

      declare
         File          : constant Natural := File_Index (Value (Value'First));
         Rank_Char     : constant Character := Value (Value'Last);
         Expected_Rank : constant Character :=
           (if Pos.Side = White then '6' else '3');
      begin
         if Rank_Char /= Expected_Rank then
            return Ep_None;
         end if;
         declare
            Rank   : constant Natural :=
              Character'Pos (Rank_Char) - Character'Pos ('1');
            Sq     : constant Square_Type := Square_Type (Rank * 8 + File);
            --  The pawn that could be captured stands directly behind the
            --  target: target - 8 (White) or target + 8 (Black).
            Behind : constant Integer :=
              (if Pos.Side = White
               then Integer (Sq) - 8
               else Integer (Sq) + 8);
            Pawn_P : Piece_Type;
         begin
            if Behind in 0 .. 63
              and then Piece_At (Pos, Square_Type (Behind), Pawn_P)
              and then Pawn_P = Make (Opposite (Pos.Side), Pawn)
              and then (Pawn_Attacks (Opposite (Pos.Side), Sq)
                         and Piece_Board (Pos, Make (Pos.Side, Pawn))) /= 0
            then
               return En_Passant_Type (Sq);
            end if;
         end;
         return Ep_None;
      end;
   end Parse_En_Passant;

   --  Fields 5 and 6: the clocks. Decimal digits only (no sign, no Ada
   --  underscore separator), with an explicit overflow check; a value below
   --  Min is rejected (the fullmove number starts at 1).
   function Parse_Counter (Text   : in String;
                           Number : in Positive;
                           Name   : in String;
                           Min    : in Natural) return Natural is
      Value  : constant String := Field_Required (Text, Number, Name);
      Result : Natural := 0;
   begin
      for C of Value loop
         if C not in '0' .. '9' then
            Reject (Number, Name, Value, "not a decimal number:");
         end if;
      end loop;
      for C of Value loop
         declare
            D : constant Natural :=
              Character'Pos (C) - Character'Pos ('0');
         begin
            if Result > (Natural'Last - D) / 10 then
               Reject (Number, Name, Value, "value overflows:");
            end if;
            Result := Result * 10 + D;
         end;
      end loop;
      if Result < Min then
         Reject (Number, Name, Value, "value below the minimum:");
      end if;
      return Result;
   end Parse_Counter;

   procedure Load (Position : out Position_Type; Text : in String) is
      Pos   : Position_Type;
      Half  : Natural;
      Full  : Positive;
   begin
      --  A FEN has exactly six fields; a seventh is malformed.
      if Field (Text, 7)'Length > 0 then
         raise Constraint_Error with "FEN has more than six fields";
      end if;

      Parse_Board (Text, Pos);
      Pos.Side := Parse_Side (Text);
      Pos.Castle := Parse_Castling (Text);

      --  Material coherence: a right is only kept when the king and the
      --  matching rook still stand on their home squares. The move
      --  generator trusts the right and does not check for the rook, so an
      --  impossible "right without a rook" would let the engine castle with
      --  a piece that is not there. A legal FEN always has both pieces home
      --  when the right is present, so nothing changes for well-formed
      --  input.
      declare
         function Home (Piece : in Piece_Type; Square : in Square_Type)
           return Boolean is
           ((Piece_Board (Pos, Piece) and Bit (Square)) /= 0);
      begin
         if Pos.Castle (White, King_Side)
           and then not (Home (White_King, 4) and then Home (White_Rook, 7))
         then
            Pos.Castle (White, King_Side) := False;
         end if;
         if Pos.Castle (White, Queen_Side)
           and then not (Home (White_King, 4) and then Home (White_Rook, 0))
         then
            Pos.Castle (White, Queen_Side) := False;
         end if;
         if Pos.Castle (Black, King_Side)
           and then not (Home (Black_King, 60) and then Home (Black_Rook, 63))
         then
            Pos.Castle (Black, King_Side) := False;
         end if;
         if Pos.Castle (Black, Queen_Side)
           and then not (Home (Black_King, 60) and then Home (Black_Rook, 56))
         then
            Pos.Castle (Black, Queen_Side) := False;
         end if;
      end;

      Pos.En_Passant := Parse_En_Passant (Text, Pos);
      Half := Parse_Counter (Text, 5, "halfmove clock", 0);
      Full := Parse_Counter (Text, 6, "fullmove number", 1);

      --  Validate the position: exactly one king per side and the side that
      --  does not have the move must not be left in check. This rejects
      --  illegal FENs (e.g. a capturable king) that would otherwise crash the
      --  search when it tries to locate a missing king.
      declare
         White_Kings : constant Natural :=
           Popcount (Piece_Board (Pos, Make (White, King)));
         Black_Kings : constant Natural :=
           Popcount (Piece_Board (Pos, Make (Black, King)));
      begin
         if White_Kings /= 1 or else Black_Kings /= 1 then
            raise Constraint_Error with "FEN must have exactly one king per side";
         end if;
      end;

      --  Material consistency: at most 8 pawns, none on rank 1/8, and no more
      --  promoted pieces than missing pawns. This bounds the pseudo-legal
      --  move count (Move_List is 1 .. 256 and unchecked under -gnatp).
      if ((Piece_Board (Pos, White_Pawn) or Piece_Board (Pos, Black_Pawn))
          and 16#FF000000000000FF#) /= 0
      then
         raise Constraint_Error with "FEN has a pawn on rank 1 or 8";
      end if;
      for C in Color_Type loop
         declare
            function N (K : Kind_Type) return Natural is
              (Popcount (Piece_Board (Pos, Make (C, K))));
            Extra : constant Natural :=
              Natural'Max (0, N (Queen) - 1) + Natural'Max (0, N (Rook) - 2)
              + Natural'Max (0, N (Bishop) - 2) + Natural'Max (0, N (Knight) - 2);
         begin
            if N (Pawn) > 8 or else Extra > 8 - N (Pawn) then
               raise Constraint_Error with "FEN material is impossible";
            end if;
         end;
      end loop;

      if King_In_Check (Pos, Opposite (Pos.Side)) then
         raise Constraint_Error with
           "FEN leaves the side not to move in check";
      end if;

      Position := Pos;
      --  The derived state (key, material, clocks) goes in through the only
      --  write path, freshly computed from the placement; the
      --  postcondition anchors its agreement with the board.
      Set_Derived_State (Position,
                         Hash.Compute (Position),
                         Compute_Material (Position),
                         Half, Full);
   end Load;

   ----------------
   -- To_String  --
   ----------------

   --  Piece letters: upper case for White, lower for Black (FEN convention).
   function Piece_Letter (P : in Piece_Type) return Character is
     (case Kind (P) is
        when Pawn   => (if Color (P) = White then 'P' else 'p'),
        when Knight => (if Color (P) = White then 'N' else 'n'),
        when Bishop => (if Color (P) = White then 'B' else 'b'),
        when Rook   => (if Color (P) = White then 'R' else 'r'),
        when Queen  => (if Color (P) = White then 'Q' else 'q'),
        when King   => (if Color (P) = White then 'K' else 'k'));

   function To_String (Position : in Position_Type) return String is
      --  Board: 8 ranks of at most 8 letters plus 7 digit runs, then the six
      --  fields. 96 characters is ample for any legal position: the material
      --  checks bound the piece count, and even maximal 10-digit clocks stay
      --  far below this.
      Buf : String (1 .. 96);
      Last : Natural := 0;
      P   : Piece_Type;

      procedure Put (C : in Character) is
      begin
         Last := Last + 1;
         Buf (Last) := C;
      end Put;

      --  Natural'Image keeps the leading space of a positive value; the
      --  protocol wants the bare number. A declare expression says it
      --  without a nested body.
      function Img (N : in Natural) return String is
        (declare S : constant String := Natural'Image (N);
         begin S (S'First + 1 .. S'Last));
   begin
      --  Ranks from the 8th down, files from a to h.
      for Rank in reverse 0 .. 7 loop
         declare
            Empty : Natural := 0;
         begin
            for File in 0 .. 7 loop
               if Piece_At (Position, Rank * 8 + File, P) then
                  if Empty > 0 then
                     Put (Character'Val (Character'Pos ('0') + Empty));
                     Empty := 0;
                  end if;
                  Put (Piece_Letter (P));
               else
                  Empty := Empty + 1;
               end if;
            end loop;
            if Empty > 0 then
               Put (Character'Val (Character'Pos ('0') + Empty));
            end if;
            if Rank > 0 then
               Put ('/');
            end if;
         end;
      end loop;

      Put (' ');
      Put ((if Position.Side = White then 'w' else 'b'));
      Put (' ');

      if not Position.Castle (White, King_Side)
        and then not Position.Castle (White, Queen_Side)
        and then not Position.Castle (Black, King_Side)
        and then not Position.Castle (Black, Queen_Side)
      then
         Put ('-');
      else
         if Position.Castle (White, King_Side) then Put ('K'); end if;
         if Position.Castle (White, Queen_Side) then Put ('Q'); end if;
         if Position.Castle (Black, King_Side) then Put ('k'); end if;
         if Position.Castle (Black, Queen_Side) then Put ('q'); end if;
      end if;

      Put (' ');
      if Position.En_Passant = Ep_None then
         Put ('-');
      else
         Put (Character'Val
                (Character'Pos ('a') + (Position.En_Passant mod 8)));
         Put (Character'Val
                (Character'Pos ('1') + (Position.En_Passant / 8)));
      end if;

      Put (' ');
      declare
         H : constant String := Img (Halfmove (Position));
         F : constant String := Img (Fullmove (Position));
      begin
         for C of H loop
            Put (C);
         end loop;
         Put (' ');
         for C of F loop
            Put (C);
         end loop;
      end;

      return Buf (1 .. Last);
   end To_String;

end BBChess.Fen;

--
--  AdaChess-BB : Polyglot opening book support
--
--  Computes Polyglot Zobrist keys and probes standard Polyglot .bin opening
--  books (16-byte entries, big-endian, sorted by key).
--

with BBChess.Board;
use BBChess.Board;

with BBChess.Moves;
use BBChess.Moves;

with BBChess.Embedded_Book;

package BBChess.Polyglot is

   --  Storage of one entry. The type (and the array type) comes from
   --  BBChess.Embedded_Book, which holds the book compiled into the
   --  executable: the file loader and the embedded table then share one
   --  storage shape, one probe implementation and one set of checks. The
   --  dependency runs one way only (this unit depends on Embedded_Book), so
   --  there is no cycle.
   subtype Book_Entry is BBChess.Embedded_Book.Book_Entry;
   subtype Book_Array is BBChess.Embedded_Book.Book_Entry_Array;

   function Polyglot_Key (Position : in Position_Type) return Bitboard;
   -- Polyglot Zobrist hash of Position, compatible with .bin book entries.

   type Load_Status is
     (Loaded,          -- a valid book is now in memory
      File_Not_Found,  -- the file cannot be opened
      Empty_File,      -- zero-length file
      Truncated,       -- shorter than one 16-byte entry
      Bad_Size,        -- size is not a multiple of the 16-byte entry size
      Too_Large,       -- more entries than the addressable table, or the
                       -- allocation failed (out of memory)
      Read_Error);     -- a short read / I/O error while loading

   function Open_Book (File_Name : in String) return Load_Status;
   -- Load a Polyglot .bin book into memory. Any previously loaded book is
   -- released first. Returns Loaded on success, or the precise reason the
   -- file was rejected. The book parser never lets a malformed file yield a
   -- crash or an illegal move: only well-formed 16-byte entries are stored,
   -- and Probe re-validates every move against the position. Expected
   -- failures -- open, size, short read, I/O errors and out-of-memory
   -- conditions -- are converted into a status and never escape: the file
   -- descriptor is closed and any partially loaded book is released on
   -- every exit, normal or abnormal. Only a programming error can escape
   -- (it is re-raised after that same cleanup, so it is never masked -- and
   -- never leaks either).

   function Status_Message (Status : in Load_Status; File_Name : in String)
     return String;
   -- Human-readable one-line explanation of a non-Loaded status, for the
   -- caller to report (keeps this package free of any I/O).

   procedure Close_Book;
   -- Release the in-memory book and stop using the embedded one: afterwards no
   -- book is active at all.

   procedure Use_Embedded_Book;
   -- Discard any file book and probe the book compiled into the executable.
   -- This is the fallback when no usable file is found, so the engine always
   -- has an opening book without depending on a file next to the binary.

   function Using_Embedded_Book return Boolean;
   -- True when the embedded book is the active one (false when a file is, or
   -- when no book is loaded at all).

   function Book_Loaded return Boolean;
   -- True when a book is currently loaded.

   function Probe (Position : in Position_Type; Move : out Move_Type)
     return Boolean;
   -- Pick a weighted random book move for Position. Returns False when the
   -- position is out of book or the entry is not legal (Move = Empty_Move).

end BBChess.Polyglot;

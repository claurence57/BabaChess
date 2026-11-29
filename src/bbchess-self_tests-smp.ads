--
--  BabaChess : self tests (smp)
--
--  Lazy SMP: helper threads produce the same best move as a single thread.
--

package BBChess.Self_Tests.Smp is

   procedure Run;
   --  Run every check of this domain, in the order the reference run uses.

end BBChess.Self_Tests.Smp;

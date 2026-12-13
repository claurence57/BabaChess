# Bibliography for the study of chess engine programming

A selection of books, monographs and online resources for anyone writing a
**classical** chess engine (HCE: alpha-beta search, hand-written evaluation), and
then wants to move on to the **NNUE** era. Entries are grouped by *use*, not by
date: each section matches a stage of the work, and each notice says what the
item contains, for which level, and how well it has aged.

Convention: the bracketed link points at the BabaChess guide chapter covering the
same ground (for instance [Search](04-search-en.md)). Self-published titles (FM
Bill Jordan, Erhard Henkes) have no stable identifier across retailers: Amazon
ASINs are given for identification, not as a bibliographic reference.

---

## 1. The foundations (1950-1991)

### 1. Claude E. Shannon — *Programming a Computer for Playing Chess* (1950)

*Philosophical Magazine*, vol. 41, no. 314, pp. 256-275. Reprinted in the
*Computer Chess Compendium* (no. 5).

- The founding paper: minimax, an evaluation function, and the "type A"
  (fixed-depth exhaustive search) / "type B" (selective exploration) taxonomy.
- Fifteen pages that already hold the skeleton of every classical engine.
- Read it first, before any book — and again once the rest is absorbed, to see
  how much of what follows is a commentary on these pages.

### 2. Monroe Newborn — *Computer Chess* (1975)

Academic Press, ACM Monograph Series, ISBN 0-12-517250-7.

- The first academic reference of the field: move generation, search (minimax,
  alpha-beta), evaluation, and the programs of the early ACM tournaments.
- Useful for the state of the art *before* the techniques of the 1980s became
  standard: the ideas are visible there in their raw form.

### 3. Peter W. Frey (ed.) — *Chess Skill in Man and Machine* (1977, 2nd ed. 1983)

Springer, ISBN 0-387-90790-4 (second edition).

- A collection of chapters signed by the engine authors of the day, including
  "CHESS 4.5 — The Northwestern University Chess Program" (Slate & Atkin) and
  "BELLE" (Condon & Thompson).
- The best snapshot of engine engineering at the moment the programs reached
  master strength, with the figures of the time.

### 4. David E. Welsh & Boris Baczynskyj — *Computer Chess II* (1985)

Wm. C. Brown, 371 pp., ISBN 0-697-09911-3.

- The "toolbox" manual of the next generation: move generation, minimax and
  alpha-beta, evaluation, data structures, implementation advice.
- The concepts survived, the machines did not: which is exactly why it remains
  readable.

### 5. David Levy (ed.) — *Computer Chess Compendium* (1988)

Batsford / Springer, 440 pp., ISBN 0-7134-4914-4.

- The best anthology of historical papers gathered in one volume (Shannon,
  alpha-beta, hashing, evaluation, tournament reports).
- Prefer it to scattered PDFs when a citable source is needed — and it is the
  only place where several of these texts appear in print.

### 6. David Levy & Monty Newborn — *How Computers Play Chess* (1991)

Computer Science Press, ISBN 0-7167-8239-1.

- A general-audience but rigorous synthesis: history, algorithms, comparative
  strengths and weaknesses of the programs.
- A useful panorama just before Deep Blue; read it for context, not for code.

### 7. Yann Takvorian — *Échecs et C : initiation à l'analyse et à la programmation* (1991)

Éditions Radio (in French).

- The only serious French-language book on the subject: game analysis, program
  structure, a complete implementation in C.
- Useful for French terminology as well as for teaching readers who do not work
  in English.

---

## 2. Building an engine, in practice

Five short self-published books by FM Bill Jordan, all built around complete,
annotated programs released on GitHub. They overlap heavily: buy them in the
order below and stop as soon as the material feels familiar.

### 8. FM Bill Jordan — *The Joy of Chess Programming: How Chess Engines Work* (2019)

- The entry point: board, move generation, evaluation, alpha-beta, and an engine
  that plays complete games.
- Short, with no exotic dependency, written for someone who can already program
  but knows nothing about computer chess.

### 9. FM Bill Jordan — *How to Write a Chess Program* (2019)

- A complete engine in a few hundred lines (the *Basic-Chess* project): useful to
  see the whole cycle — protocol, search, move played — without drowning in
  detail.
- Serves as a comparison skeleton when re-reading the BabaChess architecture
  ([Introduction](01-introduction-en.md)).

### 10. FM Bill Jordan — *How to Write a Bitboard Chess Engine: How Chess Programs Work* (2020, rev. 2022)

Self-published, ISBN 979-8632787437. The closest thing to BabaChess.

- Bitboards, sliding attacks, legal move generation, perft.
- Alpha-beta, move ordering, transposition tables.
- Annotated C++, code on GitHub (*Bitboard-Chess*): read both side by side, the
  text alone loses half its value.
- Matches the [Board and move generation](02-board-and-movegen-en.md) and
  [Search](04-search-en.md) chapters.

### 11. FM Bill Jordan — *Advanced Chess Programming: How Strong Chess Engines Work* (2021, paperback 2022)

Self-published, ISBN 979-8417911781.

- What separates a correct engine from a strong one: null-move pruning, late
  move reductions, aspiration windows, extensions, time management.
- It assumes a working engine: read it after no. 10, never before.
- Matches the [Search](04-search-en.md) chapter.

### 12. FM Bill Jordan — *How to Write a Complex Chess Engine: Chess Engine Source Code* (2023, 3rd ed.)

Self-published.

- The same journey, on a complete engine: iterative deepening, transposition
  table, killer and history heuristics, quiescence, null move.
- An ideal second pass: you re-read what you have already implemented, mentally
  ticking off the differences with your own code.

### 13. Other titles in the same series

- *How to Write a JavaScript Chess Engine* (2020) — the same engine ported to the
  browser: handy for prototyping an evaluation without a toolchain.
- *How to Write a 64-Bit Chess Engine: Faster and Deeper* — a reworked and retitled
  version of no. 10; check before buying, the content overlaps heavily.
- *How to Write a Checkers Program* (2021) — off-topic, but the same pedagogy if
  you want to see what changes outside chess.

---

## 3. Search, algorithms, monographs

### 14. Ernst A. Heinz — *Scalable Search in Computer Chess* (2000)

Vieweg, "Computational Intelligence" series.
<https://link.springer.com/book/10.1007/978-3-322-90178-1>

- The published form of a doctoral thesis: extensions, "search instability", and
  controlled experiments at high search depths on classical engines.
- The book that explains why searching deeper does not always win: read it
  before touching pruning, or you will add rules you cannot measure.

### 15. Donald E. Knuth & Ronald W. Moore — *An Analysis of Alpha-Beta Pruning* (1975)

*Artificial Intelligence*, vol. 6, no. 4, pp. 293-326.

- The theory behind the search: bounds, cutoffs, complexity (the square root of
  the branching factor in the best case).
- Essential for understanding what node counters actually measure, and why move
  ordering changes everything.

### 16. T. Anthony Marsland — *A Review of Game-Tree Pruning* (1986)

*ICCA Journal*, vol. 9, no. 1, pp. 3-18.

- A survey of pruning techniques with their real cost in nodes and time, written
  by one of the field's pioneers.
- A good bridge between the theoretical papers of the 1970s and the practice of
  1980s engines.

### 17. Albert L. Zobrist — *A New Hashing Method with Application for Game Playing* (1970)

Technical Report 88, Computer Sciences Department, University of Wisconsin;
reprinted in *ICCA Journal*, vol. 13, no. 2, 1990.
<https://research.cs.wisc.edu/techreports/1970/TR88.pdf>

- The original paper on incremental hashing: one key per position, updated by XOR
  at every move.
- Explains why the board key is updated during `Make_Move` rather than after it
  (see `Board.Hash_Key`): four pages that replace a lot of experimentation.

### 18. Cameron Browne — *Bitboard Methods for Games* (2014)

*ICGA Journal*, vol. 37, no. 2, pp. 67-84.
<https://eprints.qut.edu.au/85005/>

- The modern survey of bitboards: rotations, shifts, "magic bitboards", PEXT, and
  extensions to other games.
- Read it before writing sliding attack generation — that is, before choosing
  between PEXT and the software fallback used by the `portable` build mode.

---

## 4. Studying a real engine

### 19. Robert Hyatt — Crafty (source code and documentation)

<https://www.chessprogramming.org/Crafty>

- The best-documented classical engine: C, open source, and decades of articles
  by its author.
- Useful for comparing, term by term, its ordering and evaluation choices with
  ours — rather than for copying it.

### 20. Fabien Letouzey — Fruit (2.1 and 2.3.1)

<https://www.fruitchess.com/>

- The engine whose "well-ordered classical" architecture became the model for a
  whole generation, including Glaurung and then Stockfish.
- Read Fruit 2.1 after no. 10: every component is recognisable, and the
  differences become instructive.

### 21. Erhard Henkes — *Chess Engine Fruit 2.1 Explained: How Classical Chess Engines Really Work* (2026)

Self-published, ASIN B0GHPZ2J1H.
<https://www.amazon.com/dp/B0GHPZ2J1H>

- A guided tour of the Fruit 2.1 code: representation, move generation,
  evaluation, hashing, move ordering, alpha-beta, quiescence.
- The "book" companion to no. 20, for readers who prefer a guiding thread to
  reading the source directly.

---

## 5. History and backstage

### 22. Feng-Hsiung Hsu — *Behind Deep Blue: Building the Computer that Defeated the World Chess Champion* (2002)

Princeton University Press.

- The inside story of the Deep Blue project by its architect: evaluation chip
  engineering, academic politics, and both matches against Kasparov.
- A reminder that at that level raw hardware strength and teamwork matter as much
  as algorithmic finesse.

### 23. Monty Newborn — *Deep Blue: An Artificial Intelligence Milestone* (2003)

Springer.
<https://link.springer.com/book/10.1007/978-0-387-21560-0>

- The academic version of the same subject: architecture, search, and analysis of
  the 1996-1997 games.
- The technical counterpart to no. 22, if you want the figures rather than the
  atmosphere.

### 24. Garry Kasparov — *Deep Thinking: Where Machine Intelligence Ends and Human Creativity Begins* (2017)

<https://www.publicaffairsbooks.com/titles/garry-kasparov/deep-thinking/9781610397862/>

- The player's viewpoint: what machines changed in human preparation, analysis
  and evaluation.
- A step back, with no technique — but useful for understanding what an
  evaluation is trying to imitate.

---

## 6. The neural era (NNUE and networks)

### 25. Yu Nasu — *Efficiently Updatable Neural-Network-based Evaluation Functions for Computer Shogi* (2018)

- The Japanese paper that defines NNUE: incremental update of the first-layer
  accumulator, integer quantisation, fast evaluation on CPU.
- The original reference; translated and commented in the Stockfish
  documentation (no. 26), which remains the most accessible entry point.

### 26. Stockfish NNUE documentation

<https://github.com/official-stockfish/nnue-pytorch/blob/master/docs/nnue.md>

- The features (HalfKP, then HalfKAv2_hm), the incremental accumulator,
  quantisation, training with *nnue-pytorch*, and conversion to a `.nnue` file.
- The practical reference for grafting a network onto a classical engine without
  rewriting the search.

### 27. Leela Chess Zero — documentation

<https://lczero.org/dev/wiki/>

- Policy + value networks, Monte-Carlo tree search (PUCT), self-play,
  distillation.
- The AlphaZero model applied to chess; it does not transpose directly to an HCE,
  but it fixes the state of the art and the orders of magnitude of cost.

### 28. Dominik Klein — *Neural Networks for Chess* (2021)

Self-published; free PDF, also on arXiv (2209.01506).
<https://arxiv.org/abs/2209.01506>

- An introductory manual: dense and convolutional networks, position encoding,
  supervised then reinforcement training, and how to judge a network-based
  evaluation.
- The best starting point if you want to understand the subject without reading
  forty papers.

### 29. FM Bill Jordan — *How to Write a Chess Neural Network: A Chess Engine that Learns* (2026)

Independently published, ISBN 979-8162119289.
<https://www.amazon.com/dp/B0HNHX1B2J>

- A practical approach: a small network trained on an ordinary PC, then
  integrated into an engine that plays complete games.
- The shortest bridge between the engines of section 2 and those of section 6.

---

## 7. Online resources

### 30. Chess Programming Wiki

<https://www.chessprogramming.org>

- The technical reference of the field: one page per concept, with the primary
  references and often code.
- It is where you check a definition before implementing, and where you find what
  books do not cover: PEXT, recent pruning, UCI protocols.
- Cite it first whenever a book is silent.

### 31. The BabaChess guide

- [Introduction](01-introduction-en.md) — what an engine is, its components.
- [Board representation and move generation](02-board-and-movegen-en.md) —
  bitboards, perft.
- [Evaluation](03-evaluation-en.md) — terms, phase, tuning.
- [Search](04-search-en.md) — alpha-beta, ordering, pruning.
- [Testing and tuning](07-testing-en.md) — perft, self-tests, SPRT, Texel.

These chapters do not replace the books above: they describe what BabaChess does
and why, not what ought to be done in the abstract.

---

## 8. Recommended path for BabaChess

Six stages, in this order. Skipping the first costs more than reading it.

1. **Foundations, no code** — Shannon (no. 1), Newborn (no. 2), Welsh & Baczynskyj
   (no. 4): vocabulary and algorithms, before any implementation.
2. **Bitboards in practice** — Jordan, *Bitboard Chess Engine* (no. 10), with the
   code at hand: the section that looks most like the current engine.
3. **A complete engine** — Crafty (no. 19) then Fruit (no. 20): compare their
   choices with ours, component by component.
4. **Strength** — Heinz (no. 14) then Jordan, *Advanced* (no. 11): pruning,
   extensions, time management — and above all how to measure a gain.
5. **Theory** — Knuth & Moore (no. 15), Marsland (no. 16), Browne (no. 18): to
   understand what the engine's numbers actually mean.
6. **NNUE** — Nasu (no. 25), the Stockfish documentation (no. 26), Klein (no. 28):
   when the classical ceiling becomes visible
   ([Roadmap and limits](08-roadmap-and-limits-en.md)).

---

## 9. What this bibliography does not cover

- **Ada**: no chess programming book mentions it. The questions specific to
  BabaChess (contracts, `pragma Inline`, tasks for Lazy SMP, no PEXT on ARM64)
  are handled in the code and in `src/doc/`.
- **The most recent techniques**: they live in code and wikis (Stockfish, Lc0)
  long before they reach books; the titles listed here age quickly on that point.
- **Tournament material**: the annual ICGA reports and the Advances in Computer
  Chess proceedings hold much material found nowhere else, but they remain hard
  to obtain.

*References last checked: December 2026.*

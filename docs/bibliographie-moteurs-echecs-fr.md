# Bibliographie pour l'étude de la programmation des moteurs d'échecs

Sélection d'ouvrages, de monographies et de ressources en ligne pour qui écrit un
moteur d'échecs **classique** (HCE : recherche alpha-bêta, évaluation écrite à la
main), puis veut aborder l'ère **NNUE**. Les entrées sont classées par *usage*,
pas par date : chaque section correspond à une étape de travail, et chaque notice
dit ce qu'on y trouve, pour quel niveau, et à quel point elle reste utile
aujourd'hui.

Convention : entre crochets, le chapitre du guide BabaChess qui traite le même
sujet (par exemple [Recherche](04-search-fr.md)). Les titres auto-édités (FM Bill
Jordan, Erhard Henkes) n'ont pas d'identifiant stable chez les revendeurs : les
ASIN Amazon sont donnés à titre d'identification, pas comme référence
bibliographique.

---

## 1. Les fondations (1950-1991)

### 1. Claude E. Shannon — *Programming a Computer for Playing Chess* (1950)

*Philosophical Magazine*, vol. 41, n° 314, pp. 256-275. Repris dans le
*Computer Chess Compendium* (n° 5).

- L'article fondateur : minimax, fonction d'évaluation, et la taxonomie « type A »
  (recherche exhaustive à profondeur fixe) / « type B » (exploration sélective).
- Quinze pages qui contiennent déjà l'ossature de tout moteur classique.
- À lire en premier, avant n'importe quel ouvrage — et à relire une fois le reste
  assimilé, pour voir à quel point la suite est un commentaire de ces pages.

### 2. Monroe Newborn — *Computer Chess* (1975)

Academic Press, ACM Monograph Series, ISBN 0-12-517250-7.

- Premier ouvrage universitaire de référence du domaine : génération des coups,
  recherche (minimax, alpha-bêta), évaluation, et les programmes des premiers
  tournois ACM.
- Utile pour comprendre l'état de l'art *avant* la normalisation des techniques
  des années 1980 : on y voit les idées à l'état brut.

### 3. Peter W. Frey (dir.) — *Chess Skill in Man and Machine* (1977, 2e éd. 1983)

Springer, ISBN 0-387-90790-4 (2e édition).

- Recueil de chapitres signés par les auteurs des moteurs de l'époque, dont
  « CHESS 4.5 — The Northwestern University Chess Program » (Slate & Atkin) et
  « BELLE » (Condon & Thompson).
- Le meilleur instantané de l'ingénierie des moteurs au moment où ils atteignent
  le niveau maître, avec les chiffres de l'époque.

### 4. David E. Welsh & Boris Baczynskyj — *Computer Chess II* (1985)

Wm. C. Brown, 371 p., ISBN 0-697-09911-3.

- Le manuel « boîte à outils » de la génération suivante : génération des coups,
  minimax et alpha-bêta, évaluation, structures de données, conseils
  d'implémentation.
- Les concepts ont survécu, les machines non : c'est exactement pour cela qu'il
  reste lisible.

### 5. David Levy (dir.) — *Computer Chess Compendium* (1988)

Batsford / Springer, 440 p., ISBN 0-7134-4914-4.

- La meilleure anthologie d'articles historiques réunis en un seul volume
  (Shannon, alpha-bêta, hachage, évaluation, comptes rendus de tournois).
- À préférer aux PDF épars quand il faut une source citable — et le seul endroit
  où trouver plusieurs de ces textes imprimés.

### 6. David Levy & Monty Newborn — *How Computers Play Chess* (1991)

Computer Science Press, ISBN 0-7167-8239-1.

- Synthèse grand public mais rigoureuse : histoire, algorithmes, forces et
  faiblesses comparées des programmes.
- Panorama utile juste avant Deep Blue ; à lire pour le contexte, pas pour le
  code.

### 7. Yann Takvorian — *Échecs et C : initiation à l'analyse et à la programmation* (1991)

Éditions Radio (en français).

- Le seul ouvrage francophone sérieux sur le sujet : analyse du jeu, structure
  d'un programme, implémentation complète en C.
- Utile pour le vocabulaire français du domaine (et comme référence
  pédagogique auprès de lecteurs non anglophones).

---

## 2. Construire un moteur, en pratique

Cinq petits livres auto-édités de FM Bill Jordan, tous bâtis sur des programmes
complets et annotés, publiés sur GitHub. Ils se recoupent beaucoup : les acheter
dans l'ordre ci-dessous et s'arrêter quand le contenu devient familier.

### 8. FM Bill Jordan — *The Joy of Chess Programming: How Chess Engines Work* (2019)

- Le point d'entrée : plateau, génération des coups, évaluation, alpha-bêta, et
  un moteur qui joue des parties complètes.
- Court, sans dépendance exotique, écrit pour quelqu'un qui sait déjà programmer
  mais ignore tout des échecs programmés.

### 9. FM Bill Jordan — *How to Write a Chess Program* (2019)

- Un moteur complet en quelques centaines de lignes (projet *Basic-Chess*) :
  utile pour voir tout le cycle — protocole, recherche, coup joué — sans se
  noyer dans les détails.
- Sert de squelette de comparaison quand on relit l'architecture de BabaChess
  ([Introduction](01-introduction-fr.md)).

### 10. FM Bill Jordan — *How to Write a Bitboard Chess Engine: How Chess Programs Work* (2020, rév. 2022)

Auto-édition, ISBN 979-8632787437. Le plus proche de BabaChess.

- Bitboards, attaques glissantes, génération des coups légaux, perft.
- Alpha-bêta, ordonnancement des coups, tables de transposition.
- C++ annoté, code publié sur GitHub (*Bitboard-Chess*) : à lire les deux côte à
  côte, le texte seul perd la moitié de son intérêt.
- Correspond aux chapitres [Plateau et génération de coups](02-board-and-movegen-fr.md)
  et [Recherche](04-search-fr.md).

### 11. FM Bill Jordan — *Advanced Chess Programming: How Strong Chess Engines Work* (2021, broché 2022)

Auto-édition, ISBN 979-8417911781.

- Ce qui sépare un moteur correct d'un moteur fort : élagage par null move,
  réductions tardives, fenêtres d'aspiration, extensions, gestion du temps.
- Suppose déjà un moteur fonctionnel : à lire après le n° 10, jamais avant.
- Correspond au chapitre [Recherche](04-search-fr.md).

### 12. FM Bill Jordan — *How to Write a Complex Chess Engine: Chess Engine Source Code* (2023, 3e éd.)

Auto-édition.

- Le même parcours, mais sur un moteur complet : itération progressive, table de
  transposition, killer et history, quiescence, null move.
- Deuxième lecture idéale : on y relit ce qu'on a déjà implémenté, en cochant
  mentalement les différences avec son propre code.

### 13. Autres titres de la même série

- *How to Write a JavaScript Chess Engine* (2020) — le même moteur porté dans le
  navigateur : pratique pour prototyper une évaluation sans chaîne de
  compilation.
- *How to Write a 64-Bit Chess Engine: Faster and Deeper* — version remaniée et
  retitrée du n° 10 ; vérifier avant achat, le contenu se recoupe largement.
- *How to Write a Checkers Program* (2021) — hors sujet, mais même pédagogie si
  l'on veut voir ce qui change hors des échecs.

---

## 3. Recherche, algorithmes, monographies

### 14. Ernst A. Heinz — *Scalable Search in Computer Chess* (2000)

Vieweg, série « Computational Intelligence ».
<https://link.springer.com/book/10.1007/978-3-322-90178-1>

- Version publiée d'une thèse de doctorat : extensions, « search instability »,
  et expériences contrôlées à grande profondeur sur des moteurs classiques.
- Le livre qui explique pourquoi chercher plus profond ne fait pas forcément
  gagner : à lire avant de toucher aux élagages, sous peine d'ajouter des
  règles que l'on ne saura pas mesurer.

### 15. Donald E. Knuth & Ronald W. Moore — *An Analysis of Alpha-Beta Pruning* (1975)

*Artificial Intelligence*, vol. 6, n° 4, pp. 293-326.

- La théorie derrière la recherche : bornes, coupures, complexité (racine du
  facteur de branchement dans le meilleur cas).
- Indispensable pour comprendre ce que mesurent réellement les compteurs de
  nœuds, et pourquoi l'ordonnancement des coups change tout.

### 16. T. Anthony Marsland — *A Review of Game-Tree Pruning* (1986)

*ICCA Journal*, vol. 9, n° 1, pp. 3-18.

- Panorama des techniques d'élagage avec leur coût réel en nœuds et en temps,
  écrit par un des pionniers du domaine.
- Bonne passerelle entre les articles théoriques des années 1970 et la pratique
  des moteurs des années 1980.

### 17. Albert L. Zobrist — *A New Hashing Method with Application for Game Playing* (1970)

Technical Report 88, Computer Sciences Department, University of Wisconsin ;
réédité dans *ICCA Journal*, vol. 13, n° 2, 1990.
<https://research.cs.wisc.edu/techreports/1970/TR88.pdf>

- L'article d'origine du hachage incrémental : une clé par position, mise à jour
  par XOR à chaque coup.
- Explique pourquoi la clé du plateau se met à jour pendant `Make_Move` et non
  après (voir `Board.Hash_Key`) : quatre pages qui remplacent beaucoup
  d'expérimentation.

### 18. Cameron Browne — *Bitboard Methods for Games* (2014)

*ICGA Journal*, vol. 37, n° 2, pp. 67-84.
<https://eprints.qut.edu.au/85005/>

- Le tour d'horizon moderne des bitboards : rotations, glissements, « magic
  bitboards », PEXT, et extensions à d'autres jeux.
- À lire avant d'écrire la génération des attaques glissantes — donc avant de
  choisir entre PEXT et le repli logiciel du mode `portable`.

---

## 4. Étudier un moteur réel

### 19. Robert Hyatt — Crafty (code source et documentation)

<https://www.chessprogramming.org/Crafty>

- Le moteur classique le plus documenté : C, code source ouvert, et des décennies
  d'articles de son auteur.
- Utile pour comparer terme par terme ses choix d'ordonnancement et son
  évaluation avec les nôtres, plutôt que pour le copier.

### 20. Fabien Letouzey — Fruit (2.1 et 2.3.1)

<https://www.fruitchess.com/>

- Le moteur dont l'architecture « classique bien ordonnée » a servi de modèle à
  toute une génération, dont Glaurung puis Stockfish.
- Lire Fruit 2.1 après le n° 10 : on reconnaît chaque composant, et les
  différences deviennent instructives.

### 21. Erhard Henkes — *Chess Engine Fruit 2.1 Explained: How Classical Chess Engines Really Work* (2026)

Auto-édition, ASIN B0GHPZ2J1H.
<https://www.amazon.com/dp/B0GHPZ2J1H>

- Visite guidée du code de Fruit 2.1 : représentation, génération des coups,
  évaluation, hachage, ordonnancement, alpha-bêta, quiescence.
- Le complément « livre » du n° 20, pour qui préfère un fil conducteur à la
  lecture directe des sources.

---

## 5. Histoire et coulisses

### 22. Feng-Hsiung Hsu — *Behind Deep Blue: Building the Computer that Defeated the World Chess Champion* (2002)

Princeton University Press.

- Le récit de l'intérieur du projet Deep Blue par son architecte : ingénierie des
  puces d'évaluation, politique universitaire, et les deux matchs contre Kasparov.
- Rappelle qu'à ce niveau la force brute matérielle et le travail d'équipe pèsent
  autant que la finesse algorithmique.

### 23. Monty Newborn — *Deep Blue: An Artificial Intelligence Milestone* (2003)

Springer.
<https://link.springer.com/book/10.1007/978-0-387-21560-0>

- La version universitaire du même sujet : architecture, recherche, et analyse
  des parties de 1996-1997.
- Le pendant technique du n° 22, si l'on veut les chiffres et pas l'ambiance.

### 24. Garry Kasparov — *Deep Thinking: Where Machine Intelligence Ends and Human Creativity Begins* (2017)

<https://www.publicaffairsbooks.com/titles/garry-kasparov/deep-thinking/9781610397862/>

- Le point de vue du joueur : ce que les machines ont changé dans la préparation,
  l'analyse et l'évaluation humaine.
- Lecture de recul, sans technique — mais utile pour comprendre ce qu'on cherche
  à imiter quand on écrit une évaluation.

---

## 6. L'ère neuronale (NNUE et réseaux)

### 25. Yu Nasu — *Efficiently Updatable Neural-Network-based Evaluation Functions for Computer Shogi* (2018)

- L'article japonais qui définit NNUE : mise à jour incrémentale de l'accumulateur
  de la première couche, quantification entière, évaluation rapide sur CPU.
- La référence d'origine ; traduite et commentée dans la documentation Stockfish
  (n° 26), qui reste le point d'entrée le plus accessible.

### 26. Documentation NNUE de Stockfish

<https://github.com/official-stockfish/nnue-pytorch/blob/master/docs/nnue.md>

- Les features (HalfKP, puis HalfKAv2_hm), l'accumulateur incrémental, la
  quantification, l'entraînement avec *nnue-pytorch* et la conversion en fichier
  `.nnue`.
- La référence pratique pour qui veut greffer un réseau sur un moteur classique
  sans réécrire la recherche.

### 27. Leela Chess Zero — documentation

<https://lczero.org/dev/wiki/>

- Réseaux politique + valeur, recherche arborescente Monte-Carlo (PUCT),
  auto-jeu, distillation.
- Le modèle AlphaZero appliqué aux échecs ; ne se transpose pas directement à un
  HCE, mais fixe les idées de l'état de l'art et les ordres de grandeur de coût.

### 28. Dominik Klein — *Neural Networks for Chess* (2021)

Auto-édition ; PDF gratuit, également sur arXiv (2209.01506).
<https://arxiv.org/abs/2209.01506>

- Manuel d'introduction : réseaux denses et convolutifs, encodage des positions,
  entraînement supervisé puis par renforcement, et critique d'une évaluation de
  réseau.
- La meilleure entrée en matière si l'on veut comprendre le sujet sans lire
  quarante articles.

### 29. FM Bill Jordan — *How to Write a Chess Neural Network: A Chess Engine that Learns* (2026)

Independently published, ISBN 979-8162119289.
<https://www.amazon.com/dp/B0HNHX1B2J>

- Approche pratique : un petit réseau qui s'entraîne sur un PC ordinaire, puis
  son intégration dans un moteur qui joue des parties complètes.
- Le pont le plus court entre les moteurs de la section 2 et ceux de la
  section 6.

---

## 7. Ressources en ligne

### 30. Chess Programming Wiki

<https://www.chessprogramming.org>

- La référence technique du domaine : une page par concept, avec les références
  primaires et souvent du code.
- C'est là qu'on vérifie une définition avant d'implémenter, et là qu'on trouve
  ce dont les livres ne parlent pas : PEXT, élagages récents, protocoles UCI.
- À citer en priorité quand un ouvrage est muet.

### 31. Le guide BabaChess

- [Introduction](01-introduction-fr.md) — ce qu'est un moteur, ses composants.
- [Plateau et génération de coups](02-board-and-movegen-fr.md) — bitboards, perft.
- [Évaluation](03-evaluation-fr.md) — termes, phase, réglage.
- [Recherche](04-search-fr.md) — alpha-bêta, ordonnancement, élagages.
- [Tests et réglage](07-testing-fr.md) — perft, self-tests, SPRT, Texel.

Ces chapitres ne remplacent pas les ouvrages ci-dessus : ils décrivent ce que
BabaChess fait et pourquoi, pas ce qu'il faudrait faire dans l'absolu.

---

## 8. Parcours recommandé pour BabaChess

Six étapes, dans cet ordre. Sauter la première coûte plus cher que la lire.

1. **Bases sans code** — Shannon (n° 1), Newborn (n° 2), Welsh & Baczynskyj (n° 4) :
   le vocabulaire et les algorithmes, avant toute implémentation.
2. **Bitboards en pratique** — Jordan, *Bitboard Chess Engine* (n° 10), avec le
   code sous les yeux : c'est la section qui ressemble le plus au moteur actuel.
3. **Un moteur complet** — Crafty (n° 19) puis Fruit (n° 20) : comparer ses choix
   aux leurs, composant par composant.
4. **Force** — Heinz (n° 14) puis Jordan, *Advanced* (n° 11) : élagages,
   extensions, gestion du temps — et surtout comment mesurer un gain.
5. **Théorie** — Knuth & Moore (n° 15), Marsland (n° 16), Browne (n° 18) : pour
   comprendre ce que les chiffres du moteur veulent dire.
6. **NNUE** — Nasu (n° 25), documentation Stockfish (n° 26), Klein (n° 28) :
   quand le plafond du moteur classique devient visible
   ([Feuille de route et limites](08-roadmap-and-limits-fr.md)).

---

## 9. Ce que cette bibliographie ne couvre pas

- **Ada** : aucun ouvrage de programmation des échecs n'en parle. Les questions
  propres à BabaChess (contrats, `pragma Inline`, tâches pour le Lazy SMP,
  absence de PEXT en ARM64) se traitent dans le code et dans `src/doc/`.
- **Les techniques les plus récentes** : elles vivent dans le code et les wikis
  (Stockfish, Lc0) bien avant les livres ; les ouvrages cités ici vieillissent
  vite sur ce point.
- **Les documents de tournoi** : les rapports annuels de l'ICGA et les actes des
  conférences (Advances in Computer Chess) contiennent beaucoup de matière
  introuvable ailleurs, mais restent difficiles à se procurer.

*Dernière vérification des références : décembre 2026.*

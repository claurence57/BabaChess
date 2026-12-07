# Changelog — BabaChess

> Titled *Changelog — AdaChess-BB* before the fork was named.
>
> **BabaChess is a fork of [AdaChess](https://github.com/adachess/AdaChess).**
> The entries below are the **historical** changelog inherited from AdaChess, and
> keep the pre-fork names they were written with (`src_bb/`, `adachess_bb.gpr`,
> `bin_bb/adachess_bb`). In BabaChess the sources now live in `src/` and the
> engine builds as `babachess.gpr` → `bin/babachess`; see `NOTICE.md`.

## 2.0.1 — 2026-12-07

Correctif de la 2.0.0 : le livre compilé **tirait toujours le même coup**.
Cent processus neufs sur la position initiale, dont les cinq entrées pèsent
21/14/14/14/12, jouaient cent fois `d2d4` — toutes les parties s'ouvraient donc
à l'identique, ce qu'un livre pondéré existe précisément pour éviter.

La cause tenait à une ligne. Ouvrir un livre **fichier** réensemence le
générateur par `Random_Weight.Reset (Gen)`, qui chez GNAT prend sa graine sur
l'horloge (`s-rannum.adb`, `Random_Seed.Get_Seed`) ; le passage au livre
embarqué ne le faisait pas, et le générateur restait dans son état d'élaboration.
La copie de `books/book.bin` masquait le défaut : le binaire la trouvait par
`<dir>/../books/book.bin` et la variété venait d'elle.

Mesuré sur le binaire copié seul, sans aucun des six chemins sondés, cent
lancements : cinq coups distincts, aucun hors livre, **khi² = 1,51 pour 4 degrés
de liberté** (p ≈ 0,83), et aucune ligne `info depth`. Un auto-test interdit le
retour du défaut : vingt tirages doivent contenir au moins deux coups distincts.

Compteurs : **332** (release, portable) et **345** (debug, checked). Arbre de
recherche inchangé : 467 051 / 1 809 934 / 4 767 382 nœuds. Aucun gain de force
n'est revendiqué.

Le workflow de release refuse désormais un tag absent de `main` et un binaire qui
n'annonce pas la version du tag ; le repli silencieux sur `1.6.0` dans
l'empaquetage devient une erreur.

## 2.0.0 — 2026-12-07

La 2.0 réunit trois chantiers : la migration vers **Ada 2022**, le **livre
d'ouverture compilé dans l'exécutable**, et une passe de correction
documentaire. Le moteur ne change pas de force mesurée ; les compteurs de
self-test passent à **331** (release, portable) et **344** (debug, checked),
les cinq nouveaux contrôles portant sur le livre embarqué.

- **Livre d'ouverture embarqué.** `books/book.bin` n'est plus un fichier à
  côté du binaire : ses 22 688 entrées (363 008 octets, 354,5 Kio, produites par le moteur
  lui-même via `book/make_seeds.py`) sont compilées dans
  `BBChess.Embedded_Book`, régénérables par `scripts/gen_embedded_book.py`
  (`--verify-unit` en CI : la table doit correspondre au condensat que son
  en-tête déclare, sans avoir besoin du `.bin`). Le chaînage est explicite : `OwnBook = false` désactive
  tout livre ; un `BookFile` explicite qui se charge l'emporte ; un fichier
  absent, illisible ou malformé fait basculer sur le livre embarqué, signalé
  une fois par `info string`. Les archives continuent de fournir le `.bin`
  comme bonus (asset séparé et `books/book.bin` dans chaque archive) pour qui
  veut le remplacer sans rebâtir.
- **Migration Ada 2022.** Les quatre modes compilent en `-gnat2022` (GNAT 13
  minimum), 179 agrégats de tableau passent en `[...]`, et les nouveautés de la
  norme sont appliquées là où elles gagnent (declare expressions, agrégats
  delta et itératifs, `'Reduce`). Détail : §122 à §124 de `DEVELOPMENT.md`.
- **Corrections documentaires.** `UCI_LimitStrength` était décrit comme absent
  dans une section alors qu'il existe et est documenté dans une autre ; le
  CHANGELOG reprend son titre ; les résidus « Ada 2012 » des documents d'état
  sont corrigés.


- **`'Reduce`, `Default_Initial_Condition`, `Global`.** La somme des nœuds
  Lazy SMP devient une réduction `'Reduce ("+", 0)` (et la boucle ne garde que
  la sélection du meilleur coup). `Default_Initial_Condition` sur
  `Derived_State` et `Global => null` sur les quatre lecteurs d'état dérivé :
  **GNAT 13.3 accepte les deux sans les contrôler** (un prédicat violé
  délibérément ne produit aucune erreur, même avec `-gnata`), donc deux
  assertions de self-test exercent l'invariant à l'exécution.
- **Nouveautés Ada 2022 appliquées là où elles gagnent.** Neuf expressions
  `declare` remplacent des corps à constante intermédiaire (`Fen`, `Protocol`,
  `Search.Report`, `Search.Root_Search`, `Search.TT`) ; trois agrégats delta
  remplacent des affectations jumelles de la politique d'horloge de
  `Handle_UCI_Go` ; trois agrégats itératifs remplacent les boucles
  d'élaboration des tables de sauteurs d'`Attacks` (`Leaper` et `Pawn_Attack`
  deviennent des fonctions pures). `Put_Image` est **bloqué** : le runtime de
  GNAT 13.3 ne fournit pas `Ada.Strings.Text_Builder`, et dépendre de
  l'extension pré-norme `Text_Buffers` casserait la compilation sur GNAT 14.
  Preuves : benches identiques au nœud près, perft 30/30, trace de surface UCI
  byte-identique.
- **Le livre livré est produit par le moteur.** Les archives embarquent un
  livre généré par BabaChess lui-même (`make book-engine`, `book/make_seeds.py` :
  coups à moins de 20 centièmes du meilleur à la profondeur 9, huit demi-coups,
  363 008 octets, 354,5 Kio) au lieu d'un livre dérivé de parties Lichess. Aucune
  donnée tierce, reproductible depuis le tag ; le livre humain reste
  disponible en local. Coût : ~80 min de moteur par release.
- **Paramètres de tuning dans un seul package.** Les 89 scalaires réglables
  passent dans `BBChess.Tuning` (énumérations, défauts, bornes, valeurs) ; la
  recherche et l'évaluation en gardent un `renames`, donc aucun accès du chemin
  chaud ne change et aucun nœud ne bouge. `Eval_Min`/`Eval_Max` remplacent le
  `case` de validation de l'éval. Preuve : `--dump-params` identique sur 319
  lignes et `--eval-fens` identique.
- **Norme Ada 2022.** Les quatre modes de `babachess.gpr` passent de
  `-gnat2012` à `-gnat2022` (GNAT 13 minimum). Seul changement de code exigé :
  les 179 agrégats de tableau écrits `(...)`, obsolètes en 2022 (`-gnatwj`),
  passent en `[...]` dans 21 fichiers. Preuve de neutralité : self-tests
  324/324 et 337/337, `--bench` identique au nœud près (467 051 / 1 809 934 /
  4 767 382) et trace de surface UCI byte-identique au binaire Ada 2012.
- **Commentaires : l'archéologie sort du code.** Les commentaires qui
  racontaient l'état antérieur (« previous arithmetic », « used to be parsed »,
  « the old scheme ») sont réécrits en énoncé du mécanisme ou de la garantie ;
  l'historique concerné reste dans `DEVELOPMENT.md`. Les mentions légitimes de
  « previous » (le coup du pli précédent, le livre déjà chargé) sont conservées.
- **Trente fonctions d'expression.** Les fonctions dont le corps se réduisait à
  `begin return X; end;` passent en `is (X);` (attaque, board, hash, protocole,
  recherche, tables de test). Même code généré ; `-gnatwe` propre sur `obj/`
  nettoyé.
- **Contrat unifié des générateurs.** Les quatre postconditions identiques de
  `BBChess.Movegen` deviennent une seule fonction d'expression `Squares_Valid`,
  donc un seul endroit à corriger quand le domaine évolue.
- **Contrats de `Make_Move` / `Unmake_Move`.** `Make_Move` gagne un
  `Contract_Cases` par drapeau (promotion, double poussée, roques) et des
  postconditions d'horloge (règle des 50 coups, compteur de coups) ;
  `Unmake_Move` vérifie que la clé, le matériel et les horloges restaurés
  égalent exactement ceux consignés dans `Undo` — c'est-à-dire que la mise à
  jour incrémentale s'annule exactement. Coût : quelques chargements en
  debug/checked, rien en release ; `--bench` inchangé.
- **Piège GNAT découvert : les `Contract_Cases` sont évalués après le corps.**
  Un contrôle de case qui lit un paramètre `in out` voit l'état *modifié* par
  la procédure (diagnostic mené par adresse mémoire identique et valeur
  changée). Le contrôle de la cible en passant, qui lit `Position`, est donc
  resté dans le `Pre`, et les cases ne lisent que le paramètre `in` `Move`.
  À retenir pour tout contrat futur : `Pre` pour l'état d'entrée, cases pour
  les obligations portant sur des paramètres `in`.
- **Self-tests découpés.** `bbchess-self_tests.adb` (2 203 lignes) devient une
  façade de 58 lignes plus sept paquets enfants par domaine (Board, Position,
  Eval, Search, Tables, Text, Smp) ; ordre d'exécution et compteurs inchangés
  (322/335), `with`/`use` réduits au strict nécessaire.
- **`Inline` unifié.** Aspect `with Inline` sur les déclarations des specs
  (47 conversions), `pragma Inline` conservé dans les corps, seule orthographe
  légale. Le conflit `Inline`/`No_Inline` conditionnel de `Board` et `Static`
  est résolu en bloc exclusif.
- **Test de propriété de la TT.** `Test_TT_Round_Trip` : 40 positions réelles,
  aller-retour `Store`/`Probe` exact, seuil de profondeur, bornes `Lower`/
  `Upper`, et légalité de tout coup rendu. Validé par sabotage.
- **`Ghost` et `make check`.** `Squares_Valid` (postcondition partagée des
  générateurs) est `Ghost` : elle sort des binaires sans assertions. Nouvelle
  cible `make check` (self-tests + docs + style). Le `* 16` du MVV-LVA est
  nommé `Mvv_Lva_Scale`.
- **Test de propriété de l'état incrémental.** Huit positions, 120 coups
  légaux pseudo-aléatoires chacune : clé, matériel et cohérence vérifiés après
  chaque coup, restauration exacte du tuple d'`Undo_Info` après chaque
  annulation. Validé par sabotage sur la clé de l'en passant.
- **`Switch` (`Off`/`On`) et bandes d'ordre nommées.** Les quatre
  interrupteurs UCI ne prennent plus un `Boolean` ; les six scores de
  `Order` ont un nom.
- **Garde de style en CI** (`scripts/check_style.py`) : 100 colonnes, pas de
  tabulation, pas d'espace final ; table Polyglot repliée en conséquence.
- **`Positional_Score` rend un record.** Les trois paramètres `out` (danger
  proche, danger lointain, nombre d'attaquants) deviennent un résultat
  `Side_Score` ; dix paramètres tombent à sept, les calculs sont inchangés et
  les nœuds de bench identiques.
- **Rupture 2.x dans la documentation.** Le README et le guide portent un
  bandeau « 2.x » et renvoient à la ligne 1.x figée sur `main` ; le tag
  `v1.x-final` marque le commit gelé, ce qui conserve l'historique 1.x sans
  branche séparée.

### Portage ARM64 (AArch64)

- **Build portable.** `babachess.gpr` gagne une variable `BABA_TARGET`
  (`x86_64` par défaut, donc une construction x86-64 directe reste inchangée) :
  sur `aarch64` elle retire `-mpopcnt -mbmi -mbmi2`, ne définit pas `REL` et
  laisse `bbchess-attacks.adb` importer `baba_pext` au lieu de l'intrinsèque
  BMI2. `bbchess-bits.c` n'inclut `immintrin.h` que sous `__BMI2__`. Le
  `Makefile` lit `uname -m`, passe `BABA_TARGET` à gprbuild et choisit
  `-march=armv8-a` par défaut sur ARM.
- **Table de transposition : schéma auto-vérifiant documenté comme portable.**
  Aucun changement de code : les deux mots 64 bits `Atomic` (Data,
  `Key_Xor = Key xor Data`) suffisent. `pragma Atomic` implique `Volatile` et
  GNAT émet des accès séquence-cohérents (`xchg`/`mov` en x86-64, `stlr`/`ldar`
  en AArch64) ; si les deux mots viennent de deux `Store` différents, l'équation
  `Key_Xor xor Data = Key` force `Data` à être la charge publiée par l'écriture
  de `Key_Xor`, donc aucune paire étrangère ne peut être acceptée sur un modèle
  mémoire faible. Le commentaire « x86-64 TSO uniquement » est corrigé.
- **Validation croisée.** `gnat-13-aarch64-linux-gnu` + qemu-user : binaire
  AArch64 réel, `--selftest` 322/322, perft départ 20/400/8 902/197 281/
  4 865 609, roque 48/2 039/97 862, prise en passant 14/191/2 812, suite
  30/30, `--bench` 9/12/14 aux mêmes comptes de nœuds qu'en x86-64. Fathom et
  Polyglot ne demandent aucune retouche (endianness explicite, `memcpy` pour
  les accès non alignés, `__builtin_popcountll`).
- **Documentation et branches.** `docs/10-build-arm64-fr.md` / `-en.md`
  (build natif, croisé, validation, limites) ; `main` reste la ligne 1.x figée
  (référence x86-64, correctifs seulement) et `babachess-2.x` devient le
  développement actif avec ARM64.

### Durcissement : horloge, FEN strict, ressources et contrats

- **Horloge épuisée = réponse immédiate.** Un `go` avec `wtime`/`btime` nuls ou
  un overhead supérieur au reliquat ne lance plus une recherche d'une seconde :
  `Clocks.Immediate` (zéros construits directement, jamais via `Exact` dont le
  plancher à 1 ms transformerait l'épuisement en budget) est interprété par
  `handle_uci_go`, qui répond aussitôt par un coup légal (`bestmove 0000`
  sinon). `Clock_Based` porte `Pre`/`Post` et les horloges négatives sont
  coupées à l'entrée du parseur.
- **FEN strict à six champs.** Chaque champ malformé est rejeté avec son numéro
  et sa valeur : trait exactement `w`/`b`, roque `-` ou sous-ensemble de `KQkq`
  sans doublon, compteurs décimaux avec contrôle de débordement, septième champ
  rejeté. Deux normalisations documentées subsistent (droit de roque sans
  pièce en place retiré, cible en passant inutilisable mise à néant). La raison
  remonte jusqu'à UCI et au mode `--perft`.
- **Perft 64 bits.** Le mode `--perft` rapportait un compte emballé au-delà de
  2³¹ feuilles (kiwipete profondeur 6 affichait `-558286907`) ;
  `Perft.Count_Type` compte sur 64 bits, et la suite `--deep` (profondeur 6)
  passe de faussée à 32/32.
- **Mat au seuil des 50 coups.** La racine applique désormais la règle des
  nœuds internes : le mat prime sur la revendication, une racine matee à 100
  demi-coups rapporte `score mate` (et non une nulle), le pat reste nul.
- **Livres Polyglot sans fuite.** Toute sortie anormale d'`Open_Book` ferme le
  descripteur et libère le livre partiel : E/S → `Read_Error`, allocation ou
  livre trop grand → nouveau statut `Too_Large`, le reste est re-propagé après
  nettoyage. Vérifié par surveillance de descripteurs : aucun ne fuit.
- **Contrats de Make/Unmake et API validée.** Préconditions de domaine sur le
  drapeau (promotion, en passant, double poussée, roque) et postconditions O(1)
  de cohérence. `Movegen.Is_Legal` est le point d'entrée validé pour les
  entrées non fiables ; le chemin interne de la recherche reste rapide, sans
  génération ajoutée.
- **État dérivé encapsulé.** Clé Zobrist, matériel et horloges vivent dans un
  `Derived_State` privé lu par accesseurs inlinés et écrit par le mutateur
  unique `Set_Derived_State`. `Load` garantit en postcondition l'accord
  clé/matériel avec le plateau, et `Position_Coherent` énonce l'invariant
  structurel (un roi par couleur, droits de roque cohérents).
- **Bornes nommées et diagnostics explicites.** `Max_Uci_Line` (8192) et
  `Max_Fen_Length` (256) sont les constantes des invariants de ligne ; une
  ligne trop longue est diagnostiquée et ignorée au lieu d'être relue en
  commande parasite, un FEN trop long rapporte sa longueur. Les lecteurs de
  paramètres et d'évaluations ne tronquent plus silencieusement ; un jeu de
  données absent est une erreur explicite. Les plages d'options UCI annoncées
  sont des constantes partagées avec les clamps.
- **Requêtes d'attaque mutualisées.** `Is_Attacked` et `Attackers_To` partagent
  un cœur unique ; fusion validée par A/B entrelacé (kiwipete d5 :
  3826→3500 ms au médian, bench 12 : 3047→2992 ms), sans régression mesurée.
- **`sym_check.py` canonicalise son corpus.** Les EPD à quatre champs de
  `openings.epd` étaient rejetés par le parseur strict tandis que leurs
  miroirs à six champs s'évaluaient : 63 faux écarts. Le script normalise via
  python-chess ; l'évaluation n'était pas en cause.
- **Non-régression.** `--selftest` : **322** en release/portable, **335** en
  debug/checked ; perft CPW **32/32** jusqu'à profondeur 6 ; symétrie
  **0/1000** ; benches inchangés à **467 051 / 1 809 934 / 4 767 382** nœuds
  à chaque étape.

### Plateau et évaluation statique

- **Quatre vues cohérentes encapsulées.** `Pieces`, `All_Occ`, `Color_Occ` et
  `Squares` sont réunies dans un `Board_State` privé. Les lectures utilisent des
  accesseurs inlinés ; `SEE` reçoit des snapshots par valeur. Les autres champs
  indépendants de `Position_Type` restent publics.
- **Contrats publics réels.** `Lowest_Bit` exige `Board /= 0`. Les mutateurs
  vérifient case vide, pièce source et cases distinctes, puis leurs postconditions
  contrôlent les vues mises à jour. `Invariant_Holds` offre une validation
  complète pour les tests. En checked/debug, les fonctions contractuelles ne sont
  pas inlinées, car GNAT ne contrôle pas leurs contrats à `-O3` sinon.
- **`Bit` immuable et statique.** Agrégat constant de 64 masques, sans code
  d'élaboration ; une sonde externe qui écrit `Bit` ou `All_Occ` ne compile plus.
- **En passant borné.** `En_Passant_Type` est un entier distinct limité à
  `-1 .. 63`, avec `Ep_None` inchangé ; les conversions sont explicites aux
  frontières FEN, Zobrist, Syzygy et null-move.
- **Diagnostic d'évaluation fidèle.** La mobilité, l'activité des tours
  (7ᵉ rangée, colonnes) et les menaces de pièces mineures sont trois catégories
  distinctes dans `Breakdown` et dans la commande UCI `eval`. Elles réutilisent
  les mêmes attaques ; la séparation ne change pas le score.
- **`Scale_Factor` corrigé.** Le camp favorisé doit avoir au moins autant de
  matériel non-pion que l'adversaire avant d'appliquer la règle « sans pion et
  au plus une mineure d'avance ». Un avantage purement positionnel avec moins de
  matériel n'est plus atténué par cette heuristique.
- **Rois et paramètres contrôlés.** `Static`, `Evaluate` et `Breakdown` exigent
  un roi de chaque couleur. Les poids et entrées de tables sont bornés à
  ±10 000, les valeurs matérielles à 0..10 000, les interrupteurs à 0..1 et les
  phases/pourcentages à 0..100. Une erreur de valeur connue est propagée avant
  mutation, sans être confondue avec une erreur de syntaxe du loader.
- **Tests d'évaluation renforcés.** Couvrent les catégories du diagnostic, les
  trois cas de matériel non-pion de `Scale_Factor`, le miroir et le tempo, les
  bornes et erreurs de paramètres, puis le matériel/PST après coups, captures,
  promotions et annulations. Les sorties extrêmes ±10 000 ne débordent pas sur
  le corpus de contrôle.
- **Non-régression.** `--selftest` : 289 en release/portable, 299 en
  debug/checked (violations de contrat incluses) ; perft CPW 30/30 ; symétrie
  0/3000 ; benches inchangés à **467 051 / 1 809 934 / 4 767 382** nœuds.
  Dix paires A/B à profondeur 12 donnent +0,05 % de temps en médiane : aucun
  effet de vitesse n'est établi dans le bruit.

## 1.6.0 (2026-11-27)

Notes de release et détail des vérifications : `RELEASE_NOTES_1.6.0.md`.
Aucun gain Elo contre 1.5.0 n'est revendiqué : cette version porte sur le
protocole, les corrections, l'architecture et la documentation.

**Le protocole XBoard est supprimé : le moteur ne parle plus qu'UCI.**
`--bench 9/12/14` a changé de repère avec les deux correctifs ci-dessous
(455 176 / 1 784 546 / 5 214 141 → **467 051 / 1 809 934 / 4 767 382**) ;
`--selftest` passe de 146 à **176** vérifications (les assertions du paquet
`BBChess.Protocol.Self_Tests` lèvent au lieu de compter, elles ne gonflent pas
le total).

- **XBoard retiré.** Disparaissent : le paquet `BBChess.Protocol.XBoard`
  (`level`/`time`), les commandes `xboard`, `protover`, `new`, `setboard`,
  `force`, `white`, `black`, `level`, `time`, `otim`, `st`, `sd`, `ping`,
  `usermove`/`move`, `?`, `post`/`nopost`, `accepted`/`rejected`,
  `easy`/`hard`/`hint`, l'état de session associé (`Engine_Side`, `Force`,
  `Protocol`, `Moves_Per_Session`, `Consume_Move_Count`, `Play_If_My_Turn`,
  l'horloge XBoard) et la sortie « thinking » (`Set_Post`). Toute ligne
  inconnue — y compris ces commandes — est désormais ignorée sans réponse ni
  effet sur la position. `scripts/sprt.sh` et `ab.sh` passent en `proto=uci`.

- **Correction — case en passant inutilisable.** `Make_Move` posait
  `En_Passant` après tout double pas, même sans preneur : deux clés de Zobrist
  pour une même position (`moves e2e4` ≠ `fen`), FEN non standard (`e3` au
  lieu de `-`), répétitions manquées et cohérence rompue avec la clé Polyglot
  (qui appliquait déjà la bonne règle). `Make_Move` et `Fen.Load` ne gardent
  plus la case que si un pion adverse peut capturer. Perft inchangé.
- **Correction — nulle à la racine ignorée.** Les nulles n'étaient testées
  qu'un pli sous la racine : une position déjà nulle (triple répétition,
  50 coups, matériel insuffisant) était évaluée normalement (`cp 35` sur une
  triple répétition). `Root_Is_Draw` court-circuite maintenant l'approfondissement :
  score `Draw_Value (0)`, un coup légal, `info depth 0`.
- **`Clear Hash` annoncé.** L'option existait et était acceptée, mais absente de
  la poignée de main : aucun GUI ne pouvait la proposer. Elle est maintenant
  émise en `type button`, juste après `Hash` (les GUI qui lisent la première
  option `spin` sont inchangés), et la poignée de main passe de 9 à 10 lignes.
- **`id author` renseigné** : `BabaChess` → `claurence57` (identité du dépôt ;
  une seule ligne à changer dans `bbchess-protocol.adb`).
- **`info` porte `seldepth` et `tbhits`** : plie la plus profonde réellement
  atteinte par la recherche (extension et quiescence comprises), et nombre de
  sondes Syzygy WDL réussies. Les deux sont remis à zéro au début de chaque
  recherche ; `tbhits` est un compteur protégé, exact sous Lazy SMP.
- **`go searchmoves <coups…>`** restreint la liste de coups à la racine. Les
  jetons sont résolus contre la position courante (un coup inconnu donne
  `info string searchmoves: unknown move …` et est ignoré) ; le filtre est posé
  avant le départ de la recherche et retiré au `go` suivant.
- **`go perft <n>`** (1 à 7) : comptes de feuilles par coup racine puis total,
  sans `bestmove`, comme les autres moteurs.
- **Commande `d`** (non standard, attendue par les auteurs de moteurs) :
  échiquier, `Fen:`, trait et droits de roque.
- **`BBChess.Fen.To_String`**, inverse de `Load` (six champs, roques et case en
  passant compris), testé en aller-retour et réutilisable pour journaliser une
  position.
- **`MultiPV`** (`option name MultiPV`, 1 à 8) : chaque coup racine est cherché
  en fenêtre pleine par le fil rapporteur, donc chaque score est exact, et les
  K meilleurs sont rapportés en `info … multipv i …` avec leur propre PV. Le
  filtre `searchmoves` s'applique avant le tri.
- **`currmove` / `currmovenumber`** dans la ligne `info` à partir de la
  profondeur 8 (confort de GUI ; rien en dessous pour ne pas noyer le flux).
- **`go mate N`** : l'approfondissement s'arrête dès qu'un mat en ≤ N coups est
  prouvé, la profondeur est plafonnée à 2N plies (`go mate 1` sur un mat en 1 :
  50 nœuds, `score mate 1`).
- **`UCI_LimitStrength` + `UCI_Elo` (1200-2800)** : plafond de **nœuds** par
  coup interpolé entre 1 000 et 10 000 000 (indépendant de la cadence), livre
  court-circuité tant que le limiteur est actif. La courbe est monotone mais
  **non calibrée** : `UCI_Elo` est un réglage de force, pas une promesse de
  classement.
- **Commande `eval`** : score statique **décomposé par terme** (matériau + PST,
  paire de fous, mobilité, rooks connectés, structure et menaces de pions,
  activité et sûreté du roi, échelle de nulle), phase et score du trait.
  `BBChess.Eval.Breakdown` renvoie exactement `Static` ; l'instrumentation est
  nulle dans le chemin chaud.
- **Clé Zobrist dans `d`** : `Key: <16 chiffres hexadécimaux>`, recalculée par
  `Hash.Compute` (nouvelle fonction `BBChess.Text.Hex_Image`).
- **`Syzygy50MoveRule`** (check, défaut true) : la règle des 50 coups est
  honorée par les deux sondes (la recherche ne sonde qu'une horloge nulle, où
  `rule50` ne peut rien changer) ; `false` ignore la règle (`rule50 = 0` passé
  aux deux sondes, une horloge non nulle devient sondable, un cursed win
  redevient un gain) — usage analyse / correspondance.
- **`Contempt`** (spin, défaut 0, -100..100) : valeur de la nulle selon le
  modèle d'adversaire (nous −c, lui +c, donc −c pour nous à toute distance via
  la parité de `Ply`). Appliqué aux nulles de recherche seulement, jamais aux
  verdicts Syzygy. Défaut 0 : arbre inchangé. Paramètre `S_CONTEMPT` exposé à
  `--dump-params` / SPSA.
- **Poignée de main : 15 lignes**, `Parse_Integer` ajouté pour les valeurs
  négatives.

- **Nettoyage du code mort et des expériences rejetées.** Suppression de
  `Transposition_Hashfull` sans appelant, d'un doublon de test Syzygy et des
  branches `S_QChecks`, `S_Nmp_Eval`, `S_Iir_Depth`, `S_Tm_Stable`. Les termes
  d'évaluation Hanging, Threat_RQ, Connected/Backward, Imbalance, Outpost,
  RookBehind et Scale_OCB, tous désactivés et non retenus, sont également retirés
  avec leurs paramètres. Les scores par défaut et les nœuds du bench restent
  identiques.
- **Requête de recherche unifiée.** `Search_Request` porte profondeur, limites
  soft/hard et plafond de nœuds ; ces derniers ne s'excluent plus mutuellement
  dans la tâche UCI. Deux tests couvrent notamment soft + node cap. Les champs
  temporels obsolètes du protocole deviennent locaux ; `position`, `go` et la
  découverte livre/Syzygy passent en subunits, avec des chemins factorisés.
- **TT mieux découplée et moins de lectures.** `Replacement_Policy` est injecté
  dans `Search.TT` au lieu de rappeler `Search_Param`. `Store` réutilise un seul
  snapshot de chaque entrée pour la clé, la sélection et le remplacement.
  L'arbre reste identique dans les deux politiques ; aucun gain NPS n'est
  revendiqué sans mesure probante.
- **Micro-optimisations.** `Piece_On` évite un second test d'occupation quand la
  case est connue occupée (les promotions sans capture gardent leur cas
  particulier) ; deux instances statiques de la mobilité évitent de collecter le
  danger du roi lorsque la phase ne le consomme pas. Scores identiques aussi avec
  rampe KS et KS désactivée.

## 1.5.0 (2026-11-23)

**Force mesurée : +19,0 ± 9,4 Elo à `10+0.1` contre la 1.4.0** (3 000 parties,
LOS 100 %, intervalle excluant 0). Résumé et rupture d'outillage :
`RELEASE_NOTES_1.5.0.md` ; détail des mesures : `DEVELOPMENT.md` §92-§99.

**Texel : valeurs des deux termes d'éval trouvées, effet non tranché ; nouvel
outil `gen_balanced_openings.py`.** Auto-jeu depuis une suite de 2 500 ouvertures
générées (positions aléatoires 6-10 plis, matériel ±1 pion, `|Static| ≤ 60`) :
5 000 parties, **50 504 positions**. Le tuner (`texel.py --only`, 21 s) retient
`P_OUTPOST_OP 20`, `P_OUTPOST_EG −12`, `P_ROOKBEHIND_OP 6`,
`P_ROOKBEHIND_EG 20` — valeurs plausibles (outpost négatif en finale, tour
surtout utile en finale) mais gain d'erreur **infime** (−0,05 % en validation).
Écran : **+8,34 ± 12,73** Elo sur 2 000 parties, non tranché — à comparer aux
valeurs manuelles de §97 (−11,5 et −16,2) : le tuner n'abîme pas l'évaluation, il
ne la bonifie pas de façon prouvée. **Confirmation à `10+0.1` (3 000 parties) :
+1,74 ± 9,24 Elo, zéro** — rien à activer. Défauts laissés à 0, valeurs consignées
dans `DEVELOPMENT.md` §98.4-98.5.

**Évaluation : deux termes ajoutés (`P_Outpost_*`, `P_RookBehind_*`), tous deux
mesurés négatifs.** Outposts (cavalier/fou défendu par un pion, hors de portée
des pions adverses) : **−11,47 ± 10,99** Elo ; tour derrière un pion passé :
**−16,17 ± 11,64** Elo (2 000 parties en nœuds fixes chacune, intervalles
excluant 0). Les deux termes restent dans le code **désactivés** (défauts 0, bench
inchangé) comme paramètres `P_*` : `scripts/texel.py` les lit et une campagne de
réglage les ajustera conjointement au reste, seule voie qui a un sens sur une
évaluation déjà réglée globalement. Détail : `DEVELOPMENT.md` §97.

**Temps : allocation réglable, variante `div 20` mesurée perdante.**
`BBChess.Clocks` expose désormais `Time_Policy` (diviseur quand le GUI n'annonce
pas de `movestogo`, multiple `hard/soft`, part de l'incrément), piloté par
`S_Tm_Div` (30), `S_Tm_Hard_100` (200) et `S_Tm_Inc_100` (75) — les défauts
reproduisent l'ancienne allocation à l'identique. Mesure à `10+0.1` en
auto-match (`div 20` contre 30), 999 parties : brut **−5,7 ± 15,9** Elo,
hors pertes au temps **−1,8 ± 21,7** ; les drapeaux passent de 2 à 13. Dépenser
les ~30 % de pendule inutilisés ne rapporte donc rien et coûte des parties :
réglage livré inchangé (30 / 200 / 75). Détail : `DEVELOPMENT.md` §96.

**Confirmation longue du lot TT + ProbCut (`10+0.1`) : +19,0 ± 9,4 Elo.**
3 000 parties, binaires figés, ouvertures jouées avec les deux couleurs :
956–792–1252 (52,73 %), LOS 100 %, LLR +2,80 (borne 2,94 manquée de 0,14 au
plafond de campagne) ; 18 pertes au temps (7/11) retirées → +18,7. Le gain se
manifeste surtout avec les Blancs (55,8 % contre 49,7 % avec les Noirs).
Détail : `DEVELOPMENT.md` §95.

**Recherche : ProbCut (`S_Probcut`, activé par défaut).** Sur un nœud non PV,
hors échec et à `Depth >= 5`, une capture dont la SEE atteint
`S_Probcut_Margin = 170` est cherchée avec une borne bêta relevée de cette
marge et 4 plis de moins (8 captures au plus) ; si la sonde atteint la borne
relevée, le nœud est réfuté sans la recherche pleine.

- Mesure **PASS** en nœuds fixes (auto-match, même binaire, 20 000 nœuds/coup,
  `Hash 8 Mio`) : **+38,20 ± 14,29** Elo, nElo +43,98 ± 16,31, LOS 100 %,
  LLR +2,96, H1 accepté à 1 744 parties. Réglage plus restrictif
  (marge 200, 3 captures) mesuré **neutre** (+0,23 ± 10,45 sur 3 000 parties).
- Configuration livrée (`10+0.1`, `Hash 64`) : **+13,03 ± 18,17** Elo sur
  800 parties (LOS 92 %), non tranché à cette cadence mais du même signe.
  Détail : `DEVELOPMENT.md` §94.
- Coût : `--bench 9/12/14` = **455 176 / 1 784 546 / 5 215 141** nœuds
  (−7 % / −28 % / −4 %), knps inchangé ; `S_Probcut 0` rend l'arbre
  bit-identique à HEAD (488 704 / 2 467 322 / 5 454 471).
- La doc de recherche ne décrit plus ProbCut comme « en cours
  d'expérimentation ».
- **Balayage des paramètres** (marge 150, réduction 5, profondeur minimale 4
  puis 3), chacun contre le réglage livré : marge et réduction **neutres**
  (−2,8 ± 13,6 et −2,3 ± 12,5 sur 2 000 parties) ; la profondeur minimale 4
  gagne **+37,7 ± 13,7** en nœuds fixes (SPRT PASS) mais **perd −15,8 ± 23,2**
  à `10+0.1` (420 parties) → **aucun changement retenu**, réglage livré
  (170 / 8 / 5 / 4) conservé. Détail : `DEVELOPMENT.md` §94.6.

**Recherche : politique de remplacement de la transposition table
(`S_Tt_Replace`, activée par défaut).** L'ancienne règle était purement
*depth-preferred* ; chaque entrée a désormais une valeur de conservation
`profondeur + bonus PV − pénalité d'âge` et c'est la moins utile des deux du
bucket qui cède, avec `S_Tt_Pv_Bonus = 4` et `S_Tt_Age_Penalty = 24` réglables.

- Mesure **PASS** en table saturée (auto-match, même binaire, 20 000 nœuds/coup,
  `Hash 8 Mio`) : **+8,08 ± 2,91** Elo, nElo +41,98 ± 15,14, LOS 100 %,
  LLR +2,97, H1 accepté à 2 022 parties.
- Configuration livrée (`10+0.1`, `Hash 64`) : **+8,69 ± 17,70** Elo sur
  800 parties (LOS 83 %), non tranché à cette cadence mais cohérent avec la
  mesure ci-dessus. Détail : `DEVELOPMENT.md` §93.
- `--bench 9/12/14` reste **488 704 / 2 467 322 / 5 454 471** : à 64 Mio les
  positions du bench ne saturent pas la table, la politique n'y est jamais
  décisive (vérifié à la main : à `Hash 1`, −7 % de nœuds sur la même position).
- L'élagage SEE des captures, essayé juste avant, est **mesuré non concluant**
  (+10,4 ± 18,1 Elo sur 800 parties) : **code retiré**, résultat consigné
  (`DEVELOPMENT.md` §92) pour ne pas le re-tester à l'identique.

**Configuration UCI et protocole.** Arbre de recherche inchangé (les compteurs
de nœuds de `--bench 9/12/14` sont identiques : 488 704 / 2 467 322 / 5 454 471).

- **Table de transposition dimensionnable** : allouée à l'exécution (64 Mio par
  défaut) au lieu d'être un tableau statique ; l'option UCI `Hash` accepte
  1 à 1024 Mio, arrondit au nombre d'entrées puissance de deux inférieur et
  réalloue. `Clear Hash` vide la table. En cas de `Storage_Error` la demande est
  divisée par deux jusqu'à tenir, et l'ancienne table reste valide.
- **`hashfull`** dans la ligne `info` (occupation de la table par la génération
  courante, échantillonnée sur ~1000 emplacements).
- **`go ponder`** : le moteur cherche la position prédite et **retient** son
  `bestmove` jusqu'à `ponderhit` ou `stop`. Auparavant il répondait
  immédiatement, ce qui cassait la pondération côté GUI. La recherche garde son
  budget normal : le temps passé à pondérer n'est pas récupéré.
- **`Move Overhead`** (0 à 5000 ms, 10 par défaut) : temps rendu au GUI/OS à
  chaque coup, déduit de l'horloge avant le calcul du budget.
- **Analyseur `setoption` multi-mots** : le nom de l'option est désormais tout
  ce qui sépare `name` de `value`. L'ancien analyseur ne lisait qu'un seul mot,
  ce qui rendait inatteignable toute option à nom composé (`Move Overhead`) et
  obligeait à un cas particulier pour `Clear Hash`. Les espaces sont ignorés à
  la répartition, donc `Syzygy Path` et `SyzygyPath` aboutissent au même code.
- **Correctif** : `Setoption_Params.Is_Value` n'avait pas de valeur par défaut
  (champ non initialisé quand la ligne ne contenait pas `value`).
- **Tests** : deux vérifications mises à jour (poignée de main à 9 lignes,
  `Clear Hash` analysé comme nom composé) et une ajoutée (option à nom composé
  avec valeur). Suite : 146 vérifications suivies par le harnais, 0 échec ; les
  assertions du paquet protocole, qui lèvent au lieu de compter, restent vertes.

## 1.4.0 (2026-10-30)

**Performance + configuration.** SEE inliné, auto-configuration Syzygy,
optimisation iso-comportement, et nouvelle chaîne d'évaluation Elo.

- **SEE inliné** (`pragma Inline_Always` sur `Static_Exchange_Value`) : LTO le
  laissait hors ligne (~6 % du temps en auto sur `--bench`) ; le forcer supprime
  l'appel et la pression de cache autour des tableaux. Arbre inchangé. Le
  warning « `Pre` non vérifié » qui cassait le build `debug -gnatwe` est
  neutralisé localement dans la spec.
- **Auto-configuration Syzygy** (`Load_Default_Syzygy`) : sonde `syzygy`,
  `<exe>/syzygy`, `~/.babachess/syzygy` et `<exe>/../syzygy` (`.rtbw`) au
  démarrage, silencieusement, sans écraser un `SyzygyPath` explicite. Inerte
  sans tables.
- **Perf iso-comportement** : le balayage d'aging de l'historique saute la
  première itération (tables déjà remises à zéro par `Init_Context`).
- **Outillage** : `spsa.py --only <regex>` ; correction de la fuite de wrapper
  de `sprt_params.sh` ; **système d'évaluation Elo ancré** (`scripts/elo_rate.py`,
  `scripts/elo_eval.sh`, `scripts/elo_pool.conf`) ; archive des 800 parties
  d'évaluation dans `pgn/`.
- **Mesure** : 800 parties vs Stockfish `UCI_Elo` 1800/2200/2600/3000 (10+0.1)
  → **2655** (IC 95 % 2618–2693) sur cette échelle, à lire avec une marge
  systématique (±150–200 Elo) car les ancres ne sont pas parfaitement cohérentes
  (Elo impliqués 2331…2756). Voir `pgn/README.md`.
- `--selftest` **146/146**, `--bench 9/11/12` = **488 704 / 1 166 698 / 2 467 322**
  (inchangés depuis 1.3.3). Version : `BabaChess 1.4.0`.

## 1.3.3 (2026-10-25)

**Correctif d'évaluation : les finales nulles sont correctement écrêtées
(`P_Scale_NoPawn`).**
Corrige une évaluation qui donnait les Noirs gagnants (+1,5) dans une position
nulle (Kieseritzky–Jaenisch, 1939 : fou et pion contre roi et deux pions ;
« fou contre deux pions » = WDL 0 en Syzygy). Détail : `DEVELOPMENT.md` §89.

- `Scale_Factor` (branche « sans pion ») ne renvoie **0** que si la partie faible
  n'a **aucun pion** (nulle morte) ; sinon un petit facteur (4/64), afin de ne
  pas annuler les **mats étouffés** possibles (fou/cavalier contre pion(s)).
- `P_Scale_NoPawn` **actif par défaut** (était 0).
- Nouveau banc de régression `scripts/draw_scale_bench.py` +
  `bench/endgames_scale.fen` : nulles ramenées de **0/9 à 9/9**, **0** gagnante
  mise à 0. Position rapportée : recherche **+3 cp** (contre +98…+155).
- `--selftest` **146/146**, `sym_check` 3000/0, `--bench 9/11/12` =
  **488 704 / 1 166 698 / 2 467 322**. SPRT 1000 parties `1+0.1` :
  NEW **197–176–627** (51,0 %), **+7,3 ± 13,1 Elo**, LOS 86,2 % → **INCONCLUANT**
  (positif, aucune régression).
- Version : `BabaChess 1.3.3`.

## 1.3.2 (2026-10-17)

**Release de documentation (bilingue).** Même moteur que 1.3.1 ; aligne les
archives sur la documentation désormais **bilingue**.

- Référence technique `src/doc/` en **français (`*-fr.md`) et anglais
  (`*-en.md`)** ; toutes les références mises à jour selon la langue du fichier.
- **`CONTRIBUTING-fr.md`** (contrepartie française de `CONTRIBUTING.md`).
- **Vérification CI de la documentation** (`scripts/check_docs.py`) : parité des
  titres FR/EN et validité des liens internes, sur `docs/` et `src/doc/`.
- Les archives embarquent donc la documentation dans **les deux langues**.
- Aucun changement de moteur : `--selftest` 146/146, `--bench 9/11/12` =
  492 444 / 1 176 310 / 2 467 856. Version : `BabaChess 1.3.2`.

## 1.3.1 (2026-10-17)

**Release de documentation.** Même moteur que 1.3.0 ; cette version embarque la
documentation dans les archives.

- **Guide général bilingue** `docs/` : huit chapitres (introduction, plateau et
  génération de coups, évaluation, recherche, livre d'ouvertures, tables de
  finales, tests, feuille de route) en `-en.md` et `-fr.md`, plus un index.
- **`README-fr.md`** (traduction du README racine) et **`CONTRIBUTING.md`**.
- Les archives incluent désormais `docs/` (le guide), `src/doc/` (la référence
  technique), `README-fr.md` et `CONTRIBUTING.md`.
- Aucun changement de moteur : `--selftest` 146/146, `--bench 9/11/12` =
  492 444 / 1 176 310 / 2 467 856. Version : `BabaChess 1.3.1`.

## 1.3.0 (2026-10-15)

**Gain de force modéré + nettoyage.** Un lot de recherche mesuré par SPRT, plus
de la vitesse iso-comportement et la suppression de code mort. Détail :
`DEVELOPMENT.md` §80-§85.

### Résumé de haut niveau (1.3.0)

- **Recherche** : régime LMR (PV −1 ply, nœuds cut +1, killers et coups donnant
  échec jamais réduits), aging de l'history, flag PV, table de transposition
  portée de 16 à **64 MiB** → **+15 Elo** (deux graines de 1 000 parties).
- **Propreté** : code mort supprimé ; `Gives_Check` + SEE sur les coups calmes
  (infrastructure iso-comportement, §S1.1).
- **Vitesse** : optimisations iso-comportement (SEE, quiescence, éval), nœuds
  `--bench` **identiques**.
- **Outillage** : juge de gauntlet GNU, vérificateur de symétrie, SPSA parallèle.
- **Mesuré et non retenu** (§81-§85) : échecs en quiescence (désactivé), PGO,
  continuation history 2-ply, flag `improving`, imbalance matérielle (désactivée).
- Self-test : **146 contrôles**. `--bench 9/11/12` = 492 444 / 1 176 310 / 2 467 856.
- Version : `BabaChess 1.3.0` (UCI, XBoard, `--version`).

### Recherche : régime LMR, aging de l'history, flag PV, TT 64 MiB (+15 Elo)

- Table de transposition portée de 16 à **64 MiB** (4 194 304 entrées).
- **Flag PV** (`Beta − Alpha > 1`) propagé au régime LMR.
- **Aging** de `History`/`Cont_History` (halvés à chaque itération).
- **Régime LMR** : PV −1 ply, nœuds cut +1, killers jamais réduits, coups donnant
  échec −1 (testé après `Make_Move`), `S_Lmr_Hist` réactivé à 8 192.
- Deux graines indépendantes : **+16,0 ± 14,1** (graine 7) et **+14,3 ± 14,1**
  (graine 11), soit **+15,1 ± 10,0 Elo sur 2 000 parties**. Détail :
  `DEVELOPMENT.md` §80.

### Propreté et vitesse

- Suppression de code mort : `Piece_Board`, `Clear_Lowest_Bit`, `From_Color`,
  `Engine_Side_Of` et 7 constantes Syzygy inutilisées.
- Optimisations de vitesse sans changer l'arbre ni l'évaluation : SEE (`Weakest`,
  `See_Board`), quiescence (delta avant SEE), éval (pawn-attack sets par couleur
  calculés une fois). `--bench` nœuds **identiques**, gain mesuré **+1 à +3,6 %**.

### Mesuré et non retenu (§81-§85)

- **Échecs en quiescence** (`S_QChecks`, 1ᵉʳ pli) : **−35 Elo**, laissé désactivé.
- **PGO** : re-mesuré plus lent ; jamais proposé.
- **Continuation history 2-ply** : −9 Elo, retirée.
- **Flag `improving`** : neutre, retiré.
- **Imbalance matérielle** (`P_Imb_KBNB`) : −8 Elo, laissée désactivée.

## 1.2.0 (2026-10-07)

**Gain de force majeur.** Quatre campagnes mesurées par SPRT (fastchess,
1000 parties par test) ; chaque gain retenu a été confirmé sur une seconde
série indépendante ou par un SPRT PASS.

### Résumé de haut niveau (1.2.0)

- **Évaluation réglée par Texel sur parties d'auto-jeu** : +104 / +131 Elo.
- **Recherche** : captures perdantes après les coups tranquilles, fenêtre
  d'aspiration progressive, table de transposition en quiescence, reverse
  futility jusqu'à la profondeur 6 : +93 Elo.
- **Évaluation** : pions passés (proximité des rois, pion bloqué, doublé
  arrière) +30 Elo ; zone de mobilité +18 / +31 Elo.
- **Contre GNU Chess 6.2.7** (60+1, 100 parties) : **48,5 / 100**, égalité
  (contre 0-8-2 puis 1-13-6 historiquement). Détail : `DEVELOPMENT.md` §76.
- **Sonde Syzygy DTZ à la racine** (`S_Syzygy_Root`), désactivée par défaut.
- Self-test : **145 contrôles**. `--bench 9` = 546 046 nœuds.
- Version : `BabaChess 1.2.0` (UCI, XBoard, `--version`).
- Mesuré sans gain et laissé désactivé ou non fusionné (voir `DEVELOPMENT.md`
  §70-§77) : réduction des finales nulles, pièces en prise, pions
  connectés/arriérés, rampe de sécurité du roi, IIR, LMR guidé par l'history,
  null move conditionné par l'éval, gestion du temps par stabilité, second
  passage Texel, correction history.

### Évaluation : zone de mobilité (+18 à +31 Elo)

- La mobilité ne compte plus les cases attaquées par un pion adverse.
  Neutre avec l'ancienne évaluation, ce terme gagne une fois l'évaluation
  réglée par Texel : **+18,1 ± 16,2** puis **+31,4 ± 17,1 Elo** (deux séries
  de 1000 parties).
- Les autres termes rejetés en §70 ont été retestés avec des poids réglés
  (finales nulles, pièces en prise, pions connectés, rampe de sécurité du
  roi) : toujours sans gain, ils restent désactivés. Détail :
  `DEVELOPMENT.md` §73.
- `scripts/texel.py --only REGEX` règle un sous-ensemble de paramètres.
- `--bench 9/11/12` = 546 046 / 1 343 555 / 2 646 747 nœuds.

### Évaluation : réglage Texel sur parties d'auto-jeu (+100 Elo et plus)

- **274 paramètres d'évaluation réglés** (valeurs scalaires, tables
  pièce-case, tables de pions passés) sur 670 679 positions calmes extraites
  de 56 576 parties du moteur contre lui-même.
- Mesure : **+104,2 ± 23,2 Elo** (SPRT PASS, 608 parties), confirmé par
  **+131,3 ± 26,3 Elo** (SPRT PASS, 546 parties, graine différente).
- Les tables pièce-case et de pions passés sont désormais réglables par
  `--params` (`P_PST_*`, `P_PASSED_OP_*`, `P_PASSED_EG_*`).
- Nouveaux outils : `scripts/texel_extract.py` (jeu de données depuis des PGN
  d'auto-jeu) et `scripts/texel.py` (réglage). Détail : `DEVELOPMENT.md` §72.
- `--bench 9/11/12` = 520 079 / 1 467 094 / 3 020 821 nœuds.

### Recherche : quatre améliorations cumulées (+93 Elo)

- **Captures perdantes** (SEE < 0) jouées après les coups tranquilles au lieu
  d'avant les killers : +49 Elo à elles seules.
- **Fenêtre d'aspiration** élargie progressivement au lieu d'une relance en
  fenêtre pleine.
- **Table de transposition en quiescence**.
- **Reverse futility** étendu jusqu'à la profondeur 6.
- Test combiné contre la version précédente : **+93,4 ± 20,7 Elo, SPRT PASS**.
- Quatre autres idées mesurées et laissées désactivées (null move conditionné
  par l'éval, IIR, LMR guidé par l'history, temps selon la stabilité du
  meilleur coup). Détail : `DEVELOPMENT.md` §71.
- `--bench 9/11/12` = 460 479 / 1 442 602 / 2 692 597 nœuds.

### Évaluation : connaissance des pions passés (+30 Elo)

- **Pions passés** : le pion arrière d'un doublé ne reçoit plus le bonus de
  pion passé ; un passé dont la case d'arrêt est occupée garde 60 % de son
  bonus ; en finale, bonus de **proximité des rois** à la case d'arrêt (roi
  adverse loin, roi ami près), pondéré par la rangée.
- Mesure : **+32,4 ± 17,4 Elo** (1000 parties, 4+0.04), confirmée par
  **+30,7 ± 16,7 Elo** sur une seconde série (graine différente).
- Cinq autres termes testés et **non retenus** (défauts neutres, arbre
  identique, pilotables par `--params`) : réduction des finales nulles,
  zone de mobilité, pièces en prise, pions connectés/arriérés, rampe de phase
  de la sécurité du roi. Détail : `DEVELOPMENT.md` §70.
- Self-test : 143 contrôles (sept positions de symétrie ajoutées).
- `--bench 9/11/12` = 555 169 / 1 610 806 / 2 745 245 nœuds.

### Syzygy : sonde DTZ à la racine (infrastructure, désactivée par défaut)

Nouveau paramètre `S_Syzygy_Root` (défaut 0) + `S_Syzygy_Root_Max_Pieces` (7) et
`S_Syzygy_Root_Min_Hm` (80) : dans la zone des 50 coups, avec peu de pièces et
une victoire DTZ, le moteur joue le coup DTZ-optimal au lieu de chercher.
Conversion vérifiée DTZ-optimale 6/6 contre `python-chess` ; KBNvK converti
(nulle → mat) là où la recherche seule échouait. Désactivé par défaut : aucune
régression possible. Détail : `DEVELOPMENT.md` §78.

## 1.0.0 (2026-09-29)

**Première release publique de BabaChess.** Moteur d'échecs bitboard en Ada 2012
(UCI + XBoard), Lazy SMP, livre Polyglot, tablebases Syzygy via Fathom. Cette
release ne modifie **pas** la force du moteur : elle fige une version
fonctionnellement stable, unifie la chaîne de version, ajoute un livre
d'ouvertures distribuable, durcit et étalonne, puis outille l'empaquetage.

> **Note de numérotation.** Les versions historiques `bb-1.0` et `bb-2.0` sont
> des tags pré-fork d'*AdaChess-BB* (hérités du développement AdaChess) et sont
> **antérieurs** au fork BabaChess : ils n'entrent pas dans sa numérotation. Le
> tag `v4.0` présent dans le dépôt est également un artefact pré-fork.
> **BabaChess repart à `1.0.0`.**

### Résumé de haut niveau (1.0.0)

- **Version unique** : une seule constante (`BBChess.Text.BabaChess_Version`)
  alimente `id name` (UCI), `myname` (XBoard), l'option `--version` et la
  bannière ; le moteur annonce désormais `BabaChess 1.0.0`.
- **Livre Polyglot** générique sous licence libre (dérivé CC0 de la base
  Lichess), livré dans les archives et régénérable par `scripts/make_book.py`.
- **Robustesse mesurée** : suite perft multi-positions, stress UCI/XBoard en 1
  et 4 threads, tablebases Syzygy 3-5 pièces.
- **Étalonnage de force honnête** : gauntlet, Elo relatif avec intervalle, ou
  mention explicite de ce qui n'a pas pu être vérifié (jamais de chiffre
  inventé).
- **Empaquetage** : workflow de release (brouillon), archives `release`
  (BMI2/POPCNT) et `portable`, `SHA256SUMS`, binaires sans dépendance
  d'exécution GNAT.

### Release R1 : version unique et modes CLI (R1.1-R1.3)

- **R1.1 — version unique.** `BBChess.Text.BabaChess_Version = "1.0.0"` est la
  seule source ; `id name`, `myname`, `--version` et la bannière la lisent.
  Les deux assertions de self-test (`uci: id name`, `protover: myname`) sont
  mises à jour pour composer la chaîne depuis la constante.
- **R1.2 — option `--version`** : affiche `BabaChess 1.0.0` et rend la main.
- **R1.3 — option `--perft FEN DEPTH`** : oracle de correction minimal
  (comptage des séquences légales), utilisé par `scripts/perft_suite.sh`. La
  bibliothèque `BBChess.Perft` existait déjà ; seule l'exposition CLI est
  ajoutée. Aucun changement de recherche ni d'évaluation.
- Iso-comportement vérifié : `--bench 9/11/12` = 518 612 / 1 286 807 /
  2 358 722 nœuds **exacts** dans les quatre modes ; `--selftest` 136/136 vert
  (release, checked, portable, debug) ; `debug` sans avertissement, y compris
  le build CI `-cargs:ada -gnatwe`. Détail : `DEVELOPMENT.md` §66.

### Release R2 : livre Polyglot distribué (R2.1-R2.3)

- **R2.1 — `scripts/make_book.py`.** Génère un livre Polyglot depuis **un mois**
  de la base Lichess standard rated (**CC0**, 2016-01 ; SHA256 du fichier source
  consigné). Lecture en streaming du `.pgn.zst` ; filtrage **sur les en-têtes
  avant** de parser le movetext (un mois décompressé fait des dizaines de Go) ;
  statistiques par (position, coup) ; sélection par seuils ; poids
  `parties × score²` normalisés dans [1, 65535] ; écriture stricte 16 octets
  big-endian triée par clé non signée. Étape optionnelle Stockfish disponible
  (**non exécutée** : aucun binaire fourni).
- **R2.2 — calibrage des seuils.** Les valeurs par défaut « suggérées »
  (`min_pos 40`, `min_move 12`, part 3 %, 6 coups max) ne produisent que
  ~1 417 entrées et **échouent au test de couverture obligatoire** : `e2e4 g8f6`
  n'est que le **7ᵉ** coup après 1.e4, et `d2d4 e7e5` (1,0 %), `d2d4 c7c6`
  (2,4 %), `d2d4 e7e6` (score 0,4497) passent sous les seuils. Seuils retenus :
  `--min-elo 2000 --min-pos 5 --min-move 4 --min-move-share 1 --min-score 0.44
  --max-moves 10` → **38 191 entrées** (611 056 octets). Le plancher 2200 n'est
  pas tenable sur un mois (**29 438** parties qualifiantes contre **168 262** à
  2000) : repli documenté sur 2000.
- **R2.3 — provenance.** `books/README.md` (mois, URL, SHA256 source et livre,
  filtres, paramètres, régénération) ; mention CC0 (données dérivées) dans
  `NOTICE.md` ; le `.bin` **n'est pas** commité (`.gitignore`), seul le
  `README.md` l'est.
- Validations : (a) taille multiple de 16 et clés triées OK ; (b) parcours
  d'arbre : 14 547 positions atteignables ; (c) couverture minimale OK ;
  (d) 100 parties livre activé, UCI, 1 thread : 0 coup illégal, 0 perte au
  temps, 0 plantage ; (e) 300 parties livre on/off (voir §67). Détail :
  `DEVELOPMENT.md` §67.

### Release R3-R4 : robustesse, mesure, paquetage (R3.x, R4.x)

- **R3.1 — suite perft** `scripts/perft_suite.sh` : positions 1-6 (CPW) jusqu'à
  la profondeur 6 quand la référence existe → **32/32 exactes**, écart nul.
- **R3.2 — stress** : 250 parties par (protocole × threads) = **500 par
  protocole**, 1 et 4 threads, cadences 10+0.1 et 20+0.2, livre désactivé :
  **1 000 parties, 0 crash, 0 coup illégal, 0 perte au temps**. Commandes
  exactes consignées.
- **R3.3 — Syzygy 3-5 pièces** : téléchargées (WDL). Conversion **instable**
  (KQvK/KRvK/KBBvK convertissent ; KBNvK/KQvKR/KRPvKR échouent selon la
  graine) — limite **WDL sans DTZ à la racine**, documentée en « Known
  limitations » (pas corrigée).
- **R3.4 — étalonnage** : 1 000 parties contre 4 Stockfish bridés
  (`UCI_LimitStrength/UCI_Elo` 1900/2000/2100/2300) → Elo **relatif** mesuré
  **+315/+185/+184/+139** (IC 95 % ci-dessus), notes CCRL non vérifiables ici →
  **aucun Elo absolu publié**. GNU Chess écarté (déconnexions propres, résultat
  négatif rapporté). Détail : `DEVELOPMENT.md` §68 et
  `RELEASE_NOTES_1.0.0.md`.
- **R2.3(e) — livre on/off** (contrôle de cohérence) : 300 parties,
  **98-88-114 (51,7 %)**, **+11,6 ± 31,0 Elo** (IC contient 0).
- **R4 — paquetage** : `release.yml` (tags `v*` / dispatch) construit
  Linux+Windows en `release`/`portable`, `--selftest` par binaire, archives
  nommées `babachess-1.0.0-<os>-x86_64-<build>.(tar.gz|zip)` avec binaire,
  `LICENSE`, `NOTICE.md`, `src/fathom/LICENSE`, `README.md`,
  `RELEASE_NOTES_1.0.0.md`, `books/book.bin` ; `SHA256SUMS` ; release en
  **BROUILLON**. Binaires **sans dépendance d'exécution GNAT** (liaison
  statique de `libgnat`/`libgnarl`, vérifiée par `ldd`). Détail :
  `DEVELOPMENT.md` §69.
- **R4.5 — workflow validé par une exécution réelle** : un déclencheur de
  branche temporaire (`release/1.0-ci`) a exercé le workflow sans tag ni
  publication. Deux blocages corrigés : (1) **Windows** —
  `alire-project/setup-alire` ne met que `alr` sur le `PATH`, pas
  `gnat`/`gprbuild` → action locale `.github/actions/setup-gnat`
  (`alr install … --prefix` + `$GITHUB_PATH`) ; (2) **version** — hors tag,
  `github.ref_name` vaut le nom de branche → version forcée à `1.0.0` sauf
  forme de tag. `needs: [book]` ajouté (les jobs Linux/Windows dépassaient
  l'artefact en course). **Exécution finale verte** : `book` + 4 cellules,
  `--selftest` 136/136, `ldd`/DLL propres, archives nommées `1.0.0`, livre
  régénéré **bit-identique** au SHA256 documenté. Le job `draft-release` reste
  gaté sur tag `v*` (aucune publication). Détail : `DEVELOPMENT.md` §69.5-69.6.

### Phase P3 : mesures contre hypothèses (P3.2, P3.3, P3.4)

Détail : `DEVELOPMENT.md` §65.

- **P3.2 (table de pions) : non implémentée, sur mesure.** Le profil `perf`
  montre que `Pawn_Structure_Term` ne pèse que **1 %** du temps total (la
  mobilité en pèse 11,35 %) : la spécification la supposait « le gain le moins
  cher », c'est faux pour ce moteur (déjà entièrement bitboard). Gain nps
  plafonné à ~0–0,5 %, indétectable en Elo.
- **P3.3 (tuning Texel) : déjà tenté et négatif**, à grande échelle (§21 :
  100 000 positions, **−38 Elo**), confirmé par SPSA sur résultats réels (§20 :
  +0,6 Elo sur 600 parties). Ne pas refaire (consigne explicite).
- **P3.4 : sécurité du roi close** (trois tentatives négatives, §17). **Mobilité
  pondérée par phase** implémentée comme *infrastructure* : nouveaux paramètres
  `P_Mobility_*_Eg` de défaut **égal** aux poids d'ouverture, donc évaluation
  **bit-identique** (nœuds, `--eval-fens`, A/B 0,0 %) tant qu'aucun fichier ne
  les change — patron D4 §43. Un candidat (majeurs plus mobiles en finale,
  `P_MOBILITY_R_EG 3`, `P_MOBILITY_Q_EG 2`) a été testé par SPRT : **600
  parties, 171-185-244 (48,8 %), −8,1 ± 21,4 Elo, LOS 22,9 % → INCONCLUSIVE**
  au plafond, estimation **négative** → **candidat rejeté** (règle : un patch
  neutre/négatif n'est pas fusionné). L'infrastructure reste (bit-identique,
  coût nul).

### Élagage de la documentation (P2.6)

`DEVELOPMENT.md` (2 780 lignes) est scindé : la partie courante (§48-§62,
solidité/propreté/performance) reste dans `DEVELOPMENT.md` (758 lignes, 0
référence pré-fork) et l'historique pré-fork (§1-§47) part dans le nouveau
`DEVELOPMENT_HISTORY.md` (2 035 lignes). Les références obsolètes
(`adachess_bb.gpr`, `bin_bb/`, `src_bb/`) de la partie courante sont corrigées,
la duplication de §48 avec `CHANGELOG_TECHNIQUE.md` est réduite à un pointeur
(rationale et mesures conservés), et `AGENTS.md` pointe désormais vers le bon
fichier. Aucune donnée d'ingénierie perdue (§68 sections = 15 + 53).

### Décomposition de `Positional_Score` en termes nommés (P3.1)

La fonction (281 lignes) est scindée en six termes nommés et mesurables
(`Bishop_Pair_Term`, `Mobility_Term`, `Connected_Rooks_Term`,
`Pawn_Structure_Term`, `Pawn_Threats_Term`, `King_Activity_Term`). Détail :
`DEVELOPMENT.md` §63.

- Iso-comportement **strict** : nœuds `--bench 9/11/12` identiques, évaluations
  `--eval-fens` identiques (et identiques entre `debug` et `release`), A/B
  entrelacée à **0,0 %** médian.
- Aucun changement de force (refactoring) ; prérequis à tout tuning terme par
  terme.

### Durcissement du parseur Polyglot (P2.5)

`Open_Book` valide désormais le livre et renvoie un statut explicite
(`File_Not_Found`, `Empty_File`, `Truncated`, `Bad_Size`, `Read_Error`,
`Loaded`) : taille multiple de 16 obligatoire, aucune lecture partielle
tolérée, livre à moitié lu libéré. Un `--book`/`setoption BookFile` invalide
est **rejeté proprement** avec `info string book not found: ...` (le sondage
silencieux des emplacements par défaut reste muet). Détail :
`DEVELOPMENT.md` §62.

- 6 cas de test ajoutés (absent / vide / tronqué / taille invalide / chargé /
  sonde absente), sans crash ni coup illégal : `--selftest` passe de 126 à
  **136 vérifications**, toutes vertes.
- `--bench 9/11/12` = 518 612 / 1 286 807 / 2 358 722 nœuds, inchangés ;
  `debug` sans avertissement.

### Style et hypothèse mémoire x86-64 (P2.3, P2.4)

- `-gnatyy` a été activé puis **retiré** : le style du projet n'est pas propre
  (1 445 messages `(style)` dans 38 fichiers), et la CI (`-gnatwe`) est passée
  au rouge. Le reformatage des 38 unités sort du périmètre « écarts
  résiduels » ; `debug` revient à ses commutateurs d'origine et la CI repasse
  au vert. Détail et analyse de l'erreur : `DEVELOPMENT.md` §61.1 et §64.
- L'hypothèse mémoire **x86-64 TSO** de la TT lock-free est documentée
  explicitement (3 `pragma Atomic`, 0 `Volatile`, aucune barrière ; casse sur
  modèle faible ARM/POWER). Aucune modification du code de la TT. Détail :
  `DEVELOPMENT.md` §61.2.

### Robustesse tâches : busy-wait et exceptions avalées (P2.1, P2.2)

- `Reclaim_Worker` ne tourne plus en boucle active (`delay 0.0` → `delay
  0.001`) ; la barrière `Completion` ne peut pas le remplacer, `Is_Terminated`
  étant observable *après* `Done.Signal`. Détail : `DEVELOPMENT.md` §59.
- Deux `when others => null` (workers Lazy SMP, tâche de recherche UCI)
  journalisent désormais l'exception sur `stderr` (`Log_Worker_Exception`),
  sans toucher `stdout` : un crash de worker n'est plus un ralentissement
  silencieux. Vérifié par injection. Détail : `DEVELOPMENT.md` §60.
- Iso-comportement : `--bench 9/12` = 518 612 / 2 358 722 nœuds, inchangés ;
  `--selftest` vert ; `debug` sans avertissement.

### Encapsulation des tables d'attaque (P1.4)

Les neuf tables d'attaque globales de `bbchess-attacks.ads` passent en partie
`private`, exposées par des accesseurs `Inline` de même nom (les sites d'appel
sont inchangés) : plus aucun module extérieur ne peut les corrompre après
`Init`. Détail : `DEVELOPMENT.md` §58.

- Coût nul à -O3, vérifié : accesseurs entièrement inlinés (aucun symbole de
  fonction dans le binaire), A/B entrelacée à **−1,2 %** (bruit), nœuds
  `--bench 9/11/12` identiques.
- `--selftest` vert (126/126) dans les quatre modes ; `debug` sans
  avertissement.

### Allègement de `Negamax` (P1.3)

Les décisions d'élagage de `Negamax` (razoring, reverse futility, null-move,
LMP, futilité) sont extraites en prédicats purs `Inline`
(`Can_Razor`, `Can_Reverse_Futility`, `Can_Null_Move`, `Can_Late_Move_Prune`,
`Can_Futility_Prune`). Détail : `DEVELOPMENT.md` §57.

- Iso-comportement : `--bench 9/11/12` = 518 612 / 1 286 807 / 2 358 722 nœuds,
  identiques.
- Le bloc **LMR** a été testé extrait puis **remis inline** : l'extraction
  coûtait +3,3 % de nps (mesure A/B entrelacée) à nœuds identiques, en
  perturbant l'allocation de registres de la boucle de coups. Après retour,
  parité (delta médian 0,0 %).
- `--selftest` vert (126/126) dans les quatre modes ; `debug` sans
  avertissement.

### Découpage des self-tests et harnais pass/fail (P1.2)

`Self_Tests.Run` (823 lignes, 116 vérifications) est scindé en dix-neuf
procédures par domaine ; un nouveau harnais (`BBChess.Test_Harness`) compte les
succès/échecs au lieu de s'arrêter au premier, affiche le bilan et sort en code
non-zéro si un test échoue. Détail : `DEVELOPMENT.md` §56.

- Couverture **identique** (aucune vérification perdue : 116 → 116).
- `--selftest` : `126 checks passed, 0 failed` (le compteur inclut les tests
  protocole de P1.1), exit 0.
- Le harnais a révélé et permis de corriger un défaut du test protocole de P1.1
  (état global UCI/threads non restauré rendant un test de recherche
  non déterministe).
- `--bench 9` = 518 612 nœuds, inchangé ; `debug` sans avertissement ;
  `--selftest` vert dans les quatre modes.

### Extraction de la couche protocole (P1.1)

`babachess.adb` (1 180 lignes) ne contient plus le protocole : celui-ci vit dans
`BBChess.Protocol` (+ `.UCI`, `.XBoard`), et `babachess.adb` retombe à 256 lignes
(boucle mince + modes CLI). Détail : `DEVELOPMENT.md` §55.

- La couche protocole est **découplée de `Text_IO`** : chaque ligne sortie passe
  par un callback `Line_Writer`, que `babachess.adb` branche sur
  `BBChess.Search.Locked_Put_Line` (le verrou console partagé avec la tâche de
  recherche). La recherche UCI asynchrone (`bestmove` émis après le `go`,
  `readyok` pendant la recherche) est préservée à l'identique.
- **Tests unitaires** de la couche ajoutés (`Protocol.Self_Tests`, exécutés par
  `--selftest`) : parsers `go`/`setoption`/`level`/`time` et dispatch capturé
  (`uci`, `position`, FEN rejetée, `ping`, `quit`, coup nu, entrées malformées).
- Aucune clause `with` inutile : `babachess.adb` passe de 20 à 13.
- Iso-comportement : `--bench 9/11/12` = 518 612 / 1 286 807 / 2 358 722 nœuds
  (identiques), transcripts UCI/XBoard octet pour octet identiques (hors
  `time`/`nps`), `--selftest` vert dans les quatre modes, `debug` sans
  avertissement.

### Contrats Ada 2012 (`Pre`/`Post`) et mode `checked` — durcissement P0.3

Premiers contrats du projet, ajoutés là où ils sont utiles **et** sûrs, et
**gratuits en release** (`-gnata` uniquement, donc `debug`/`checked`). Détail :
`DEVELOPMENT.md` §54.

- `Pre` sur `Make_Move` (pièce présente sur la case de départ, arrivée non
  occupée par une pièce amie, cases distinctes), sur `Unmake_Move` (trait =
  adversaire du joueur, arrivée occupée, cases distinctes) et sur
  `Static_Exchange_Value` (coup bien formé).
- `Post` sur `Generate_Pseudo_Moves` : `Count ≤ 256` — le tampon `Move_List`
  n'est jamais débordé (contrat dont dépend le `release` sans `-gnatp`).
- `--bench 9/12` = 518 612 / 2 358 722 nœuds, **identiques** ; `--selftest` vert
  en `debug`, `checked`, `release` et `portable` ; `debug` sans avertissement.
- **Écart assumé** : le `Type_Invariant` sur `Position_Type` demandé n'est pas
  exprimable tel quel (Ada l'interdit sur un type public ; `Position_Type` a
  ~395 accès directs dans 13 fichiers). L'ersatz `Dynamic_Predicate` a été
  mesuré (~2,6× en `checked`) puis écarté ; à revisiter après l'encapsulation
  P1.4. Voir `DEVELOPMENT.md` §54.3.

### Revue externe — correctifs sûrs (`67cc5ea`, `a77bd4f`)

Correctifs d'une seconde revue externe (rapport et patch indépendants), chacun
revérifié ici (bug reproduit puis correctif testé). Aucun ne change l'arbre :
`--bench 9/11/12` = 518 612 / 1 286 807 / 2 358 722, `--selftest` vert. Détail :
`DEVELOPMENT.md` §52.

- **Syzygy (B1)** : ne sonder le WDL qu'après un coup irréversible
  (`Halfmove = 0`). Avant, chaque coup gagnant valait `TB_Win - 1` et l'itération
  s'arrêtait : le moteur **perdait des finales gagnées** en jouant au hasard.
- **UCI (B3/B4/B5)** : `score cp -558` et `score mate -N` correctement formés ;
  `go infinite` n'émet `bestmove` qu'après `stop` ; `go depth N` sans pendule
  n'est plus coupé à 1 s.
- **FEN (B6)** : validation matérielle (≤ 8 pions, aucun en rang 1/8, promotions
  bornées par les pions manquants). Une FEN hostile (29 dames) **plantait** en
  release `-gnatp` (corruption de pile) ; désormais `bad FEN`.
- **UCI (B7/B19)** : `position fen <courte> moves …` n'oublie plus les coups ;
  un coup invalide stoppe l'application au lieu de désynchroniser le moteur.
- **Polyglot (B8)** : décodage des roques (« roi prend sa tour ») — un roque du
  livre est désormais joué.
- **Divers (B10/B11/B12/B14/B15/B16/B20)** : couleur des fous `(colonne+rang) mod
  2` ; XBoard (clés de partie en mode force, `memory=1` mensonger retiré,
  `sigint/sigterm=0`) ; `or terminate` sur la tâche UCI ; âge TT par `/=`
  (robuste au repli 2¹⁵) ; `movetime 0` borné ; `CR` retiré par `Trim_Both` ;
  `setoption` destructif ignoré pendant une recherche.

### SEE — reprise par le roi sur une case encore défendue (corrigé)

`bbchess-see.adb` comptait la reprise par le **roi** comme terminale sans
vérifier qu'elle est légale, alors qu'un roi ne peut pas capturer sur une case
encore attaquée (même par une pièce clouée, et via les rayons X). Des captures
gagnantes étaient donc élaguées en quiescence. Correctif : fonction locale
`Attacked` (sans filtre d'épingle) testée après avoir posé le roi sur la case ;
si la case reste attaquée, l'étape est annulée. Détail : `DEVELOPMENT.md` §51.

- Deux cas de test ajoutés au `--selftest` (Qd5 → +100 avec défense par rayons X,
  −800 sans) ; les 5 cas SEE existants restent verts.
- **Validation honnête** : le bug est corrigé et verrouillé par les tests.
  SPRT 2000 parties : **52,0 %, +13,7 ± 11,6 Elo, LOS 99,0 %, LLR +1,60 →
  INCONCLUSIVE**. Le signe est très probablement positif (pas de régression),
  mais le gain de force n'est **pas prouvé** ; le correctif est conservé pour la
  correction du bug, pas pour un gain Elo.

### Correctifs d'audit externe — recherche / FEN / UCI (`98c48ee`)

Audit Oracle du moteur BabaChess. Correctifs de correction et de robustesse,
dont plusieurs gains de qualité de recherche ; perft et générateur de coups
intacts. Détail : `DEVELOPMENT.md` §50.

- **Répétition vers la racine** : une ligne revenant à la position racine est
  désormais vue comme nulle (`Search_Path (0)` écrit au départ de la recherche) ;
  borne du scan `≤ Max_Ply` (plus de lecture hors bornes sous extensions d'échec).
- **Null-move** : interdiction de deux null-moves consécutifs.
- **TT (Lazy SMP)** : copie de l'entrée puis test de la clé **sur la copie** (une
  écriture concurrente ne peut plus faire utiliser la charge utile d'une autre clé).
- **Robustesse tâches** : `Searcher` et `UCI_Search_Task` ne peuvent plus mourir
  sans libérer le barrier / `UCI_Busy` (fin de l'interblocage possible et de la GUI
  figée).
- **UCI** : plus de double `bestmove` (livre sauté si une recherche tourne);
  `position fen` invalide ne réapplique plus les `moves` sur la position précédente.
- **Mat vs 50 coups** : un mat au 100ᵉ demi-coup n'est plus noté comme nulle.
- **`go nodes` multi-thread** : ~N nœuds au total (plafond réparti entre workers).
- **FEN** : validation stricte des rangs (8 cases exactement, séparateurs, pas de
  9ᵉ rang).
- **Validation** : `--bench 9` = 496 570 nœuds (arbre mono-thread identique),
  `--selftest` vert ; **SPRT long 1818 parties : NEW 53,2 %, +21,9 ± 11,2 Elo,
  PASS**.

### Solidité / propreté / performance (chantier P0-P7)

- **P0** `bbchess-bits.c` **conservé** (le `baba_pext` sert au build *portable*) : seules
  les fonctions mortes `bb_popcountll`/`bb_ctzll` retirées.
- **P1** invariant `Position.Squares` **documenté + `pragma Assert`** (pas d'écriture
  d'une valeur « vide », qui aurait été incohérente avec `Remove_Piece`).
- **P2** `-gnatwa`/`-gnatVa` en build *debug* : **38 avertissements → 0**.
- **P3** `BBChess.Piece_Values` : `Ordering_Value` (Roi=0) vs `SEE_Value`
  (Roi=10 000) — fin du doublon `Kind_Value`.
- **P4** SEE réécrite en **itérative** (0 divergence sur 592 M d'évaluations,
  +0,22 % NPS).
- **P5** `BBChess.Pin_Mask` partagé movegen/SEE et `BBChess.Tunable` factorisant la
  sérialisation des paramètres (`--dump-params` byte-identique).
- **P6** `Cont_History` en **16 bits** (−1,1 Mo, arbre bit-identique ; pas de gain de
  vitesse — table non goulot).
- Gates identiques à chaque étape : perft 1→5 exact, `--bench 9/11` =
  **496 570 / 1 434 292**, `--selftest` vert (release/portable/debug). Détail :
  `CHANGELOG_TECHNIQUE.md` et `DEVELOPMENT.md` §48.


> **Développement assisté par IA.** Toutes les entrées ci-dessous (postérieures
> au fork initial) ont été développées **avec l'aide d'agents IA** ; **aucun
> développement n'a été fait manuellement**. Modèle principal : **DeepSeek V4.1
> Flash** ; corrections et compléments apportés par des **prompts générés avec
> Claude** et **Kimi K3**. Outils de travail de base : **opencode** (plugin
> **oh-my-openagent**) et des **interfaces web**. Voir `DEVELOPMENT.md`
> (note en tête et §11).

### Recherche — Lazy SMP : interblocage, fuite mémoire, sélection du coup (D6)

- **Interblocage** : `setoption name Threads` pendant une recherche faisait
  attendre la barrière de fin un effectif jamais lancé (4→8 en cours de route =
  blocage définitif). L'effectif est désormais **figé au lancement**
  (`Root_Num_Threads`). Voir `DEVELOPMENT.md` §45.
- **Fuite mémoire** : un objet tâche par thread et par recherche n'était jamais
  libéré (~34 kB/recherche à 8 threads) ; il est maintenant récupéré après
  terminaison de la tâche.
- **Sélection du coup** : priorité au résultat **complet du thread primaire**
  (celui qui imprime le PV), repli sur le plus profond des helpers ; le
  `bestmove` ne pouvait auparavant pas correspondre à la dernière ligne `post`.
  Une itération d'aspiration interrompue ne peut plus être rapportée (instantané
  du dernier itéré complet).
- **Identité mono‑thread conservée** : `--bench` 1→12 bit‑identique, `--bench
  9/11` = 496 570 / 1 434 292 exactement, `--selftest` vert, `portable` et
  `release` propres. Scalabilité mesurée : 1,59× à 2 threads, 1,94× à 4,
  plateau à 8 (pas de régression).

### Performance — optimisation CPU #7 (arbre identique)

- `Poll_Time` scindé (test par nœud inliné, contrôles hors ligne),
  `Generate_Legal_Tactical_Moves` saute un test d'échec redondant,
  `Suppress_Initialization (Undo_Info)`.
- A/B bench 11 : **instructions −0,81 %, cycles −1,47 %** ; nœuds
  **496 570 / 1 434 292** exacts, éval byte-identique, `--selftest`/`portable`
  verts. Voir `DEVELOPMENT.md` §46.

### Version 2.0 — build documenté, alias `-T#`, bilan CPU

- **`AdaChess-BB 2.0`** (`id name`/`myname`), tag `bb-2.0`.
- Alias du nombre de threads : **`-TN`** et **`--thread=N`** (en plus de
  `--threads N`), via `BBChess.Text.Thread_Count` (testé en `--selftest`) ;
  nœuds `--bench` inchangés.
- Nouveau `src_bb/doc/build-and-cpu.md` : commutateurs exacts `release` /
  `portable` / `debug`, mode **portable** (repli PEXT logiciel, tout x86-64,
  ≈ 25 % plus lent), tableau des 7 passes CPU (×2,3 ⇒ +123 ± 31,6 Elo).
- Bilan : micro-optimisations sûres **épuisées** ; réserves restantes =
  évaluation incrémentale et refonte du TT (risquées, à valider par SPRT long).
  Voir `DEVELOPMENT.md` §47.

### Recherche — 17 constantes exposées en params + tuning SPSA (D4/D4b)

- Marges de recherche (futilité, razoring, aspiration, delta, null, LMP, garde
  d'extension d'échec), ordonnancement (counter‑move, continuation‑history,
  history) et constantes LMR exposées via `--params`/`--dump-params` ; **défauts
  bit‑identiques** (`--bench 9/11` = 496 570/1 434 292).
- `scripts/spsa.py` lit les réels, gagne `--search-only`, et ses pas sont
  **normalisés par l'échelle** (corrige une divergence aux bornes). Voir
  `DEVELOPMENT.md` §43.
- **Campagne SPSA recherche (24×80) : neutre** — θ quasi inchangé (< 1 %), et
  `SPRT 500 : +2,1 ± 20,8 Elo, LOS 58 %`. Bug de format corrigé (les marges
  entières écrites en flottant étaient ignorées). Voir `DEVELOPMENT.md` §44.

### Gestion du temps — séparation soft/hard

- Nouveau module pur `BBChess.Clocks` : `soft = restant/movestogo + 0,75×inc`,
  `hard = 2×soft`, **réserve de 0,1 s** (contre 0,05 s) ; `movestogo`/`level`
  lus et décrémentés.
- `Iterative_Search` consulte le **soft** entre itérations (arrêt si
  `écoulé ≥ soft` ou si l'itération suivante dépasserait le soft d'après la
  précédente) et arme le **hard** comme échéance interruptible ; `movetime`/`st`
  inchangés (soft = hard exact).
- Sur-ensemble strict des points d'entrée existants (`go depth/nodes/infinite`
  et recherche à profondeur fixe passent `soft = hard = échéance`) :
  `--bench 9/11` = 496 570 / 1 434 292 nœuds exacts, perft 1→5 exact,
  `--selftest` vert, `portable` vert.
- **SPRT 1 000 part. à 1+0.1 vs HEAD : +49,6 ± 17,6 Elo, LOS 100 % → PREMIER
  `PASS` de la campagne**, 0 forfait au temps. Voir `DEVELOPMENT.md` §41.

### Outillage UCI — Phase 5 (asynchrone)

- La recherche UCI s'exécute désormais dans une **tâche** : `go` rend la main
  immédiatement. `isready` répond `readyok` pendant la recherche, `stop`
  l'interrompt (le `bestmove` suit en < 1 ms) et `quit` arrête la recherche puis
  sort sans blocage.
- Nouveaux modes `go nodes N` (arrêt au plafond de nœuds, pollé dans la
  récursion comme l'échéance) et `go infinite` (borné par `stop`). Aucun
  changement de décision de recherche : `--bench 9/11` = 801 778 / 2 618 135
  nœuds exacts, XBoard inchangé, `go depth 10` OLD vs NEW identique (bestmove et
  nœuds). Mécanisme : seconde demande d'arrêt atomique `Abort_Request` et plafond
  par contexte de recherche, plus un verrou console partagé pour les sorties.

### Recherche — Phase 0/1 (correctness + élagage)

- **Phase 0 (correctness)** : re-recherche pleine de tout fail-high de la
  réduction LMR ; history quadratique (`depth²`, plafonnée) avec **malus** des
  coups calmes qui n'améliorent pas la fenêtre ; nulles terminales (règle des
  50 coups, matériel insuffisant, répétition dès la 2ᵉ occurrence dans la
  ligne) ; **mate-distance pruning**.
- **Phase 1 (élagage)** : LMR en **formule log** (`0.75 + ln(d)·ln(m)/2.25`)
  avec PVS correct (re-recherche pleine sur fail-high réduit), **late move
  pruning**, **futility pruning** des coups calmes, **razoring**, **delta
  pruning** en quiescence.
- Mesures blitz 1 s+0,1 s : arbre ÷ ~11 à profondeur 9 (7,6 M → 0,67 M nœuds),
  A/B self-play ≈ **+61 Elo** vs version d'origine, match contre GNU Chess
  **1-13-6 (≈ -241 Elo)** contre 0-8-2 (≈ -382) avant, soit ≈ **+140 Elo**.
  `--selftest` vert (perft 1→5 inchangé).

### Recherche — Phase 2 (ordonnancement) : essayée puis revertée

- Tentative : history **persistante entre les coups** (table au niveau paquetage,
  partagée) + **countermove** + tri SEE des captures.
- Mesures : self-play non concluant (les trois A/B se contredisaient dans le
  bruit, ±65 Elo), mais **régression nette contre GNU Chess** en gauntlet
  (Phase 1 : 8/30 ; Phase 2 : 2/30). Le tri SEE coûtait en plus ~13 % de knps.
- Décision : **changement annulé**, retour à l'état Phase 1 (bench 668 081
  nœuds identique). Leçon : à 1 s+0,1 s le self-play entre versions voisines est
  trop bruité (~47 % de nulles) ; juger sur le match contre GNU, pas sur l'A/B.

### Évaluation — Phase 4a (threats)

- Terme `threats` ajouté à l'évaluation : pions attaquant des pièces ennemies,
  et pièces mineures (C/F) attaquant tours/dames adverses, bonus proportionnel
  à la valeur de la victime (`P_Threat_Pawn`, `P_Threat_Minor`). Calcul
  bitboard par couleur, donc symétrique (`--selftest` vert, départ = 0).
- Gauntlet vs GNU Chess (30 parties) : Phase 1 ≈ 1,5/30, Phase 4a ≈ 3,5/30 —
  léger mieux, **non significatif** à cette taille d'échantillon.

### Ouvertures — livre Polyglot

- Module `BBChess.Polyglot` : clé Zobrist Polyglot (table de 781 constantes),
  lecture d'un `.bin` standard (16 o/entrée, big-endian, trié) et probe avec
  sélection pondérée + vérification de légalité.
- Intégration driver (XBoard + UCI) : `--book <fichier>`, recherche par défaut
  (`books/book.bin`, répertoire de l'exécutable, `~/.adachess/book.bin`),
  options UCI `OwnBook`/`BookFile`, limite 16 plies, désactivé pour
  `--selftest`/`--bench`/`--eval-fens`.
- `scripts/fetch_book.sh` : télécharge un book **CC0** (Lichess/jja) et
  l'installe en `books/book.bin` (non commité, gitignoré).
- Cross-check de la clé Polyglot ajouté au `--selftest` (startpos, roque,
  en passant capturable/non capturable, milieu de partie).
- Mesure : gauntlet vs GNU, avec book ≈ -352 Elo vs sans book ≈ -382
  (≈ +30 Elo, non significatif à 30 parties) ; l'ouverture `1.Nc3` disparaît
  au profit de e4/d4/Nf3/c4.

### Finales — tablebases Syzygy (Fathom)

- Fathom (C, licence MIT) vendu dans `src_bb/fathom/` + wrapper
  `bbchess-tbwrap.c` + binding Ada `BBChess.Syzygy`.
- Probe WDL exact dans `Negamax` (matériel couvert, sans droits de roque) :
  `TB_Win`/`TB_Loss`/nulle, avec sortie anticipée de l'itération.
- Driver : `--syzygy <dossier>` et UCI `setoption name SyzygyPath`.
- Testé avec les tables 3-pièces : KQvK blanc → score **19999** dès depth 2.
  Inerte sans fichiers `.rtbw`/`.rtbz` (aucun surcoût au bench).
- Limite : pas de DTZ au root (progression en finale gagnée).

### Recherche — singular extensions

- Extension singulière dans `Negamax` : paramètre `Excluded` (défaut
  `Empty_Move`) ; probe à `(Depth-1)/2` en excluant le coup TT, extension de
  +1 ply si les alternatives sont nettement moins bonnes ; TT ni lue ni écrite
  pendant le probe.
- Coût : `--bench 11` +12,5 % de nœuds (+17 % temps). A/B self-play 60 parties :
  **neutre** (PRE +5,8 ± 67,9 Elo, LOS 57 %).
- **SPRT 300 parties** : **neutre** (singular `+4,6 ± 31,3 Elo`, LOS 38,6 %) →
  technique et paramètre `Excluded` **retirés** (commit `f17f217`). Voir
  `DEVELOPMENT.md` §13.

### Évaluation — optimisations mesurées (prompt `/tmp/kk`)

- **B1** : `Defended_By_Pawn` remplacé par un lookup inversé unique
  (`Pawn_Attacks (Opposite (Color), Square) and pions amis`) — simplification à
  sémantique identique, **conservée**.
- **B6** : `pragma Inline` sur les helpers chauds de l'éval (`Both`, `"+"`,
  `Blend`, `PST`, `Piece_Value`, `Own_Row`, `Defended_By_Pawn`) pour activer
  l'inlining frontend (`-gnatN`) — **conservé** (neutre au bench, sans coût).
- **B3** (phase incrémentale) : implémentée et cross-checkée par self-test, mais
  **revertée** — gain non mesurable (bench 11 : médianes 1,80 s avant vs 1,81 s
  après). Le profil `-pg` surestimait `popcount` (instruction unique en build
  optimisé) ; le champ ajouté à `Position`/`Undo` n'était pas justifié.
- Profilage : `perf` bloqué (`perf_event_paranoid=4`), repli `gprof` via `-pg`
  (build distordu ×4,7) → `positional_score` ≈ 20 %, `order` ≈ 10 %.
- Bilan : aucune optimisation d'éval du prompt n'apporte de gain mesurable ;
  l'axe utile reste la qualité de recherche.

### Outillage — harnais SPRT

- **`scripts/sprt.sh`** : test séquentiel (Wald) entre deux binaires, avec bornes
  `elo0`/`elo1`, `alpha`/`beta`, plafond de parties et graine ; verdict
  `PASS`/`FAIL`/`INCONCLUSIVE` (codes 0/1/2). Remplace les A/B à taille fixe
  dont le bruit (±65-80 Elo sur 20-60 parties) rendait les petits gains
  inmesurables (cf. `DEVELOPMENT.md` §9.3).
- **`openings/openings.epd`** (+ `scripts/gen_openings.py`) : 65 ouvertures
  équilibrées (4-6 plis, SAN validé par `python-chess`) ; chaque position est
  jouée dans les deux couleurs (`-repeat`) pour supprimer le biais de couleur
  et décorréler les parties.
- **Ordre des moteurs (corrigé)** : `cutechess-cli` applique le SPRT au
  **premier** moteur ; `sprt.sh` liste désormais **NEW en premier** (sinon un
  NEW nettement meilleur donnait un LLR négatif et les verdicts PASS/FAIL
  sortaient inversés).
- **Reproductibilité** : la recherche temporisée étant non déterministe, la même
  graine ne rejoue pas les mêmes parties ; « prolonger » un SPRT donne un
  échantillon indépendant (voir `DEVELOPMENT.md` §15.4).
- Protocole documenté en `DEVELOPMENT.md` §15.

### Outillage — build portable (sans POPCNT/BMI)

- Nouveau mode `-XMode=portable` dans `adachess_bb.gpr` : mêmes optimisations
  (`-O3 -gnatN`) mais **sans** `-mpopcnt -mbmi -mbmi2`.
- `bbchess-bits.c` : `baba_pext` garde `_pext_u64` si `__BMI2__` est défini,
  sinon repli logiciel (boucle sur les bits du masque) ; `__builtin_popcountll`
  et `__builtin_ctzll` se rabattent sur les routines libgcc.
- Le binaire portable tourne sur **n'importe quel x86-64** (~27 % plus lent :
  `--bench 9` ≈ 1,07 vs 1,46 M knps), arbre identique (780 851 nœuds),
  `--selftest` vert et perft 1→5 inchangé. Le mode `release` est inchangé.

### Évaluation — sécurité du roi : deux tentatives négatives

- **Version forte** : zone 5×5, unités d'attaque pondérées (+ pions), danger
  non linéaire plafonné. Corrige le blunder ciblé (`f6g5` → `f6e6`) mais
  **SPRT vs HEAD ≈ −137 Elo, LOS 99,5 %** → revertée.
- **Version chirurgicale** : zone lointaine ÷2, quadratique plafonné à 400,
  `P_King_Danger = 60`. Corrige aussi le blunder et améliore la calibration
  (biais décision +10 vs +53) mais **SPRT 300 parties ≈ −96 Elo** (HEAD
  +96,2 ± 36,4, LOS 100 %) → revertée.
- Détails et leçon en `DEVELOPMENT.md` §17.
- **Revérification (15/09)** : patch « version forte » reconstruit hors dépôt et
  re-mesuré avec le harnais corrigé (livre neutralisé, NEW en premier) :
  **≈ −124 ± 36 Elo** en 300 parties vs HEAD (LOS 0 %) → le −137 original est
  **confirmé**, ce n'était pas un artefact de livre. Toujours reverté.
  `DEVELOPMENT.md` §17.4.
- **Réplication indépendante** (graine 13, 300 parties) : NEW 32,7 %,
  ≈ **−125,7 ± 36,2 Elo**, LOS 0 % → mesure **reproductible**.

### Recherche — extensions, IID, checks en quiescence (résultats)

- **Extension en échec** : arbre ×2,8 (2,19 M nœuds), ne corrige pas le coup
  ciblé → revertée.
- **Extension « recapture »** : arbre ×3,1 (2,40 M nœuds), ne corrige pas le
  coup ciblé → revertée.
- **IID** : +5 % de nœuds ; SPRT 300 parties = **neutre** (HEAD +6,9 ± 32,5) →
  non retenu.
- **Checks en quiescence** : corrige le coup ciblé mais **+49 % de temps** →
  écarté. Détails en `DEVELOPMENT.md` §18.

### Recherche — ProbCut : essayé puis retiré

- Bloc ProbCut avant l'ordonnancement (coups tactiques de SEE ≥
  `ProbCut_Margin`, `Depth ≥ 5`, jusqu'à 2 coups, recherche réduite de 4 plis en
  fenêtre nulle) : `--bench 9` **−4,6 %** de nœuds mais banc diagnostique
  **dégradé** (16 → 13 coups corrects sur 40).
- **SPRT 300 parties** : ProbCut **+15,1 ± 31,1 Elo** (LOS 82,9 %) →
  INCONCLUSIF. **SPRT 600 parties** (échantillon indépendant) : **−10,4 ± 21,8
  Elo** (LOS 82,6 % pour HEAD) → INCONCLUSIF. Cumul ≈ 0 : **aucun gain démontré**
  → **retiré**. Voir `DEVELOPMENT.md` §22.

### Recherche — multi-cut : essayé puis rejeté

- Variante « passe préliminaire réduite » dans `Negamax` (nœud non‑PV, hors
  échec, `Depth ≥ 6` ; jusqu'à 6 coups sondés à `Depth − 4` en fenêtre nulle ;
  coupure si ≥ 3 dépassent `Beta`). `--selftest` vert, `--bench 9` 801 778 →
  **787 300** nœuds.
- **SPRT 300 parties vs HEAD : NEW 43,0 %, ≈ −49 ± 31 Elo, LOS 0,1 %** →
  régression nette, **non retenu**. Voir `DEVELOPMENT.md` §23.

### Évaluation — outposts : neutre (non retenu)

- Terme outpost (cavalier/fou sur case défendue par un pion et inattaquable par
  les pions ennemis) : `P_Outpost_N = 25`, `P_Outpost_B = 10`, `--selftest` vert.
- **SPRT 300 parties vs HEAD : NEW 49,8 %, ≈ −1 ± 31 Elo, LOS 47 %** → **neutre,
  non retenu**. Voir `DEVELOPMENT.md` §24.

### Recherche — move picker (staged) : neutre (non retenu)

- Picker incrémental (`BBChess.Move_Picker`, sélection partielle O(n)) intégré à
  `Negamax`/`Quiescence`. **A0** (ordre identique) : nœuds `--bench`
  **inchangés** (801 778 / 2 618 135) + debug `--picker-check` « set + ordre
  identiques » (0 mismatch). **A1** (tri SEE) : −18 % de nœuds mais
  **SPRT +5,8 ± 30,4 Elo (LOS 64,6 %) → neutre**. **A2** (counter-move) :
  −16 % de nœuds mais **SPRT +6,9 ± 30,8 Elo (LOS 67,1 %) → neutre**. Aucune
  variante retenue. Voir `DEVELOPMENT.md` §27.

### Recherche — modulation LMR (killer) : négatif (non retenu)

- Premier incrément de la modulation LMR : killer → `R−1` (réduire moins).
  `--bench 9` −5,5 % de nœuds mais **SPRT 300 = NEW 45,0 %, −34,9 ± 29,8 Elo,
  LOS 1,1 %** → régression nette, **non retenu**. Voir `DEVELOPMENT.md` §28.

### Matchs — vs GNU Chess : instabilité de GNU 6.2.7

- Match 2+1, 30 parties, **sans livre des deux côtés** (BB : livre masqué par le
  SPSA ; GNU : `OwnBook = false`) : **BB 3-20-7 = 21,7 %, ≈ −223 ± 134 Elo**,
  0 forfait au temps.
- `GNU Chess 6.2.7` **segfault de façon chronique** (`segfault … in libc.so.6`,
  offset `0x2d0`) et peut faire avorter un match ; **BB n'a jamais planté**.
  Voir `DEVELOPMENT.md` §26.

### Performance — optimisations guidées par perf (×1,59, arbre identique)

- `pragma Inline` des primitives chaudes, `Piece_At` **O(1)** incrémental,
  `Is_Tactical`/pièce capturée calculés une fois dans `Order`, `Move_List` sans
  initialisation, fusion éval mobilité / sécurité‑roi / threats, `ctz`/`popcount`
  en intrinsèques.
- `--bench 9` 0,517 → 0,325 s (**×1,59**) et `--bench 11` ×1,60 ; **nœuds
  inchangés** (801 778 / 2 618 135), `--selftest` vert, perft 1→5 inchangé,
  build `portable` vérifié. Voir `DEVELOPMENT.md` §25.

### Performance — validation en force de l'optimisation (×1,59 → +84 Elo)

- SPRT 300 à 1+0.1 (binaire optimisé vs pré-optimisation, livre neutralisé) :
  **NEW 128-57-115 (61,8 %), +83,8 ± 31,2 Elo, LOS 100 %** → le gain CPU **se
  traduit directement en force** (~+84 Elo) : c'est le seul gain majeur de la
  campagne. Voir `DEVELOPMENT.md` §29.

### Performance — optimisation CPU #2 (×1,13, arbre identique)

- **PEXT inliné** (intrinsèque BMI2 via préprocesseur GNAT en `release`, repli
  logiciel en `portable` ; nouveau `src_bb/prep.data`), `Make_Move` (victime
  O(1), Zobrist roque évité), `Movegen` (chemin rapide, génération en place),
  éval (attaques de pions par shifts, scans de roi restreints).
- `--bench 11` **−11,9 % d'instructions** (9,43 → 8,31 G), `--bench 9` ×1,13 ;
  **nœuds identiques** (801 778 / 2 618 135), `--selftest` et `portable` verts.
  SPRT vs opt1 : **+13,9 ± 29,8 Elo (LOS 82 %)**. Voir `DEVELOPMENT.md` §30.

### Performance — optimisation CPU #3 (×1,13, arbre identique)

- **Movegen** (préfixe non-roi sans copie, `King_First`, `Add` inliné), **SEE**
  (copie bitboard-only), **éval** (mobilité scindée, phase, pions), **null-move**
  (copie minimale). `--bench 11` **−12,2 % d'instructions** (8,31 → 7,29 G),
  `--bench 9` 0,326 → 0,274 s ; **nœuds identiques**, éval byte-identique,
  `--selftest`/`portable` verts. SPRT vs opt2 : **+16,2 ± 30,3 Elo, LOS 85 %**.
  Voir `DEVELOPMENT.md` §31.

### Performance — optimisation CPU #4 (×1,08, arbre identique)

- **`Negamax`** (prefetch TT à l'entrée du nœud, `Is_Tactical` hissé), **movegen**
  (`Target_Mask` hissé), **éval** (structure de pions repliée par fichier,
  bouclier/tempête du roi en pur bitboard, `Front_Blockers` Kogge-Stone),
  **quiescence** (partition tactique sautée hors échec).
- `--bench 11` **−6,9 % d'instructions** (7,29 → 6,79 G), ×1,08 en cycles A/B ;
  **nœuds identiques**, éval byte-identique (41 diag + 10 000 aléatoires),
  bestmoves identiques ; `--selftest`/`portable` verts. SPRT vs opt3 :
  **+15,1 ± 29,5 Elo, LOS 84 %**. Voir `DEVELOPMENT.md` §33.

### Bilan — optimisations CPU cumulées (×2,01, +170 Elo)

Trois passes d'optimisation sans changement d'arbre (§29-31). SPRT 300 à 1+0,1
du moteur actuel vs baseline pré-optimisation : **NEW 122-19-86 (72,7 %),
+170,0 ± 36,8 Elo, LOS 100 %, PASS**. `--bench 9` 0,589 → 0,278 s (×2,1).
La 4ᵉ passe (§33) ajoute **×1,08** (cumul ≈ **×2,17**). Re-mesure avec les 4
passes (bench 9 0,561 → 0,264 s, ×2,12) : **NEW 144-42-114 (67,0 %),
+123,0 ± 31,6 Elo, LOS 100 %** — compatible avec les +170, cumul réel vers
**+140 ± 35 Elo**. Voir `DEVELOPMENT.md` §32-33.

### Performance — optimisation CPU #5 (arbre identique)

- **`Negamax` — tableau `Tac` supprimé** : le drapeau « tactique » n'est plus
  transporté dans un troisième tableau à travers le tri par sélection ; il est
  recalculé après le tri (même prédicat), de sorte que seuls `Moves` et `Ord`
  sont permutés. C'est le gain principal.
- **`Make_Move`/`Unmake_Move` — `Move_Piece` fusionné** : le déplacement d'une
  pièce non-promotion se fait en trois XOR (`Bit (From) xor Bit (To)`) au lieu
  d'un `Remove_Piece` + `Put_Piece` (six and/or).
- **LTO** (`-flto`) activé en `release` (Ada et C) ; `Insufficient_Material` et
  `Syzygy.Enabled` inlinés (appelés à chaque nœud).
- `--bench 11` **−3,1 % d'instructions** (6,79 → 6,58 G), A/B entrelacé
  **−3,9 % de cycles** (min de 21 répétitions) ; `--bench 9/11` = **801 778 /
  2 618 135** nœuds exacts, éval byte-identique (41 diag + 10 000 aléatoires),
  perft 1→5 et `Static` inchangés, bestmoves identiques profondeur 8 (40) et
  10 (sous-ensemble), `--selftest` et `portable` verts. Voir `DEVELOPMENT.md`
  §36.

### Performance — optimisation CPU #6 (TT 24 octets, arbre identique)

- **Entrée de table de transposition 32 → 24 octets** : `Depth` porté en 16 bits
  (`TT_Depth_Type`, borné à `Max_Ply`) et membres larges regroupés → table
  32 → 24 Mo, plus proche du L3. Valeurs, condition d'acceptation et politique
  de remplacement **inchangées** → arbre bit-identique.
- A/B entrelacé bench 11 (min de 31 répétitions) : **cycles −2,3 %** (×1,024),
  **instructions −0,1 %** → gain **purement mémoire/cache**. `--bench 9/11` =
  801 778 / 2 618 135 nœuds exacts, éval byte-identique (40 diag + 12 000
  aléatoires), bestmoves identiques d8/d10, `--selftest`/`portable` verts.
  SPRT vs opt5 : **+8,1 ± 28,1 Elo, LOS 71 %**. Voir `DEVELOPMENT.md` §37.

### Recherche — NMP adaptatif et borne de quiescence (adoptées)

- **NMP à réduction adaptative** : `R := 3 + Depth/4` au lieu de `R = 2` fixe
  (gardes `Depth>=3`, hors échec, `Has_Non_Pawn` conservées). Nœuds 801 778 →
  593 786 (−25,9 %) / 2 618 135 → 1 585 577 (−39,4 %) ; **SPRT +18,5 ± 28,9 Elo,
  LOS 90 %**.
- **Borne de quiescence** `Max_Q_Depth = 8` : au plafond, stand‑pat borné alpha
  hors échec, toutes les évasions notées statiquement en échec (mat préservé).
  Nœuds −6,4 % / −21,9 % ; **SPRT +15,1 ± 29,7 Elo, LOS 84 %**.
- Combiné : **+10,4 ± 29,4 Elo, LOS 76 %** (subadditif). Audit complet
  (existant vs ajouté) dans `NOTES_TUNING.md`. Voir `DEVELOPMENT.md` §38.

### Recherche — ordonnancement counter-move + continuation history (gain confirmé)

- **Counter-move** (`Counter (camp,depuis,vers)`, score 800 k) et **continuation
  history 1 ply** (`768×768`, pondérée ×6), tables par thread + `Move_Path` copié
  par valeur (null-move remis à `Empty_Move`). Nœuds `--bench 9` 593 576 →
  496 570 (−16 %) ; `--bench 11` 1 769 154 → 1 434 292 (−19 %).
- **SPRT 1 000 parties à 1+0.1 : +22,3 ± 15,5 Elo, LOS 99,8 %** (IC excluant 0) —
  le gain de recherche le plus net et confirmé de la campagne. Voir
  `DEVELOPMENT.md` §40.

### Corrections — audit Oracle B1-B6 + outillage de match

- **B1** répétition morte sous UCI (`Sync_Game_History` jamais appelé hors XBoard) ;
  **B2** fuite `Stop_Search` après MT→ST (jeu quasi aléatoire) ; **B3** fuite du
  `Search_Context` (~41 Ko/recherche) ; **B4** débordement tampon sous `-gnatp`
  (nouveau `BBChess.Text`) ; **B5** course d'écriture TT sous Lazy SMP (clé
  publiée en dernier).
- **B6** borne quiescence non sound en échec : au plafond, détection du mat puis
  **fail‑low** au lieu d'un score statique ; **SPRT +11,6 ± 28,7 Elo, LOS 79 %**.
- Invariants préservés : `--selftest` vert, perft 1→5 exact, `portable` vert,
  `--bench` bit‑identique pour B1‑B5 (593 601/1 769 496). Deux tests de
  régression ajoutés au `--selftest`.
- **Outillage** : `vs_gnuchess.sh` utilise la même suite d'ouvertures que
  `sprt.sh` et neutralise le livre (l'ancien match partait de startpos → 70 % de
  victoires Blanc). Voir `DEVELOPMENT.md` §39.

### Recherche — modulation du LMR par `improving` (rejetée)

Flag `improving` (éval à 2 plis, même camp) modulant le LMR : arbre réduit
(bench 9 801 778 → 733 011) mais **SPRT 300 : −20,9 ± 28,7 Elo, LOS 8 %** →
**négatif**. Avec la variante killer (§28), la modulation LMR est close.
Voir `DEVELOPMENT.md` §34.

### Outillage — harnais A/B équitable

- `sprt.sh`/`ab.sh` désactivent le livre des deux moteurs pendant le match
  (sinon un binaire de `bin/` utilisait `books/book.bin` et pas l'autre) ;
  contrôle HEAD vs HEAD à 40 parties = ±87 Elo → décisions en 300 parties
  (±33-36). Voir `DEVELOPMENT.md` §15.4.

### Outillage — banc diagnostique et tuner SPSA

- **`scripts/diag_bench.py`** (`build`/`score`) + **`bench/diag.tsv`** : banc de
  40 positions tirées des défaites vs GNU, avec le coup attendu de Stockfish,
  pour mesurer un taux de réussite **global** (baseline HEAD : 28 % de coups
  corrects, +0,33 pion de perte moyenne).
- **`scripts/spsa.py`** : tuner SPSA des paramètres d'éval (deux jeux de
  `--params` sur le même binaire, match A/B, livre neutralisé/restauré).
  Infrastructure validée ; voir `DEVELOPMENT.md` §19-20.
- **Run SPSA complet (16/09) : arrêté car inerte.** Après 27 itérations (~18 h),
  `theta` n'avait pas bougé d'une unité (`a_k` ~30-100× trop petit face à
  l'arrondi entier) ; aucun gain possible, revalidation non lancée. Voir
  `DEVELOPMENT.md` §20.1.
- **Run corrigé (17-18/09)** : `theta` en flottants + `--a` (les pilotes
  confirment que θ bouge). Run 1 (graine 1, 50×200) : **22/35 paramètres
  déplacés**, revalidation SPRT 300 = **+8,1 ± 30,2 Elo, LOS 70,1 % →
  INCONCLUSIF**, **non adopté**. Run 2 (graine 2) en cours. Voir `DEVELOPMENT.md`
  §20.2.
- **Revalidations (18/09)** : run 1 = **+8,1 ± 30,2 Elo (LOS 70,1 %)** ; run 2 =
  **28/35 paramètres, +19,7 ± 30,1 Elo (LOS 90,1 %)** — meilleur signal du projet
  mais **INCONCLUSIF** → **non adoptés** (SPRT PASS requis). **SPRT étendu
  600 part.** : **+0,6 ± 21,8 Elo (LOS 52,1 %) → le +19,7 était du bruit**, effet
  réel ≈ 0. Tuning d'éval automatique (Texel + SPSA) **clos comme non concluant**.
  Voir `DEVELOPMENT.md` §20.3.

### Outillage — tuning d'éval à grande échelle (dataset Lichess)

- `scripts/gen_dataset.py` lit les `.pgn.zst` et accepte `--max`.
- Dataset **100 000 positions (~97 400 distinctes)** depuis Lichess CC0
  (parties humaines variées) ; pipeline Texel (`scripts/tune.py`) validé
  (MSE réduite sur tranche 10k). Validation du jeu tuné **imposée par SPRT
  300 parties** (jamais sur la seule MSE). Voir `DEVELOPMENT.md` §21.
- **Résultat : négatif.** Le jeu tuné (100k positions, 6 rounds) réduit la MSE
  mais **perd ≈ 38 Elo** en SPRT 300 parties vs HEAD → **rejeté**. La MSE reste
  déconnectée de la force à cette échelle.

### Documentation — `src_bb/doc/`

- Nouveau dossier `src_bb/doc/` : 7 fichiers Markdown (français) expliquant les
  principes du moteur — bitboards, évaluation, recherche, finales, ouvertures,
  outillage/tests — avec diagrammes Mermaid et liens Chess Programming Wiki.
  Index dans `src_bb/doc/README.md`.

### Performance
- Harnais `--bench [profondeur]` (8 positions, nœuds/s).
- Intrinsèques bits (`popcnt`/`bsf`) via shim C + `-mpopcnt -mbmi`, inlining
  (`-gnatN`), `pragma Inline` sur les helpers chauds.
- **Zobrist incrémental** dans `Make_Move`, occupancy/couleur incrémentales,
  détection de capture O(1).
- Quiescence en **génération tactique** seule, `Is_Repetition` borné à la
  fenêtre réversible, statut d'échec mis en cache.
- Éval : table plate matériel+PST, zones d'attaque du roi précalculées,
  `Pin_Mask` par rayons/between, **matériel+PST incrémental** (`Position.Material`
  maintenu par Make/Unmake).
- Résultat : ~470 → ~2550 knps à profondeur 9 (×5,5), self-tests verts.

### Génération de coups & table de transposition (M1/M2)
- Tables `Between`/`Line`, pions générés par shifts groupés, **légalité
  directe** (échecs/clouages/roi) sans make/unmake (hors en-passant).
- Coups encodés en 32 bits, **TT à 2 voies avec aging**.
- `--bench 9` ≈ **2,8 M knps** ; perft exact (KiwiPete d1-d3), A/B sans régression.

### Protocole
- **Support UCI** (en plus de XBoard) : `uci`, `isready`, `ucinewgame`,
  `position`, `go` (temps/profondeur), `setoption`, `stop`, `bestmove`.
- Buffer d'entrée porté à 8192 octets (les longues lignes `position ... moves`
  étaient tronquées).

### Outillage
- Constantes d'éval paramétrables (`--dump-params`, `--params`, `--eval-fens`).
- `scripts/gen_dataset.py` et `scripts/tune.py` (tuner Texel). Expérience de
  tuning non concluante sur petit dataset : paramètres par défaut conservés
  (cf. `DEVELOPMENT.md` § 7sexies).

### Recherche & bitboards
- **Lazy SMP** : TT partagée, état de recherche par thread (tâches Ada),
  `--threads N` / UCI `setoption name Threads value N`. +127 Elo à 4 threads.
- **Attaques par PEXT** (BMI2) à la place des magics : démarrage ~1,9 s → ~0,03 s.

### Évaluation
- Sécurité du roi renforcée (zone à distance 2, danger non linéaire, roi
  exposé) — cf. `DEVELOPMENT.md` § 7bis.

## bb-1.0 (2026-09-10)

Première version « figée » d'AdaChess-BB (moteur bitboard en Ada), utilisée
désormais comme **référence** pour les A/B de développement.

### Recherche
- Alpha-bêta negamax + **itération itérative** et **PVS** (root et nœuds).
- **TT** 1 M entrées (Zobrist), ordonnancement hash move → MVV-LVA →
  promotions → killers → **historique**.
- **LMR** léger, **null-move pruning**, **reverse futility**, **extension en
  échec**, **fenêtres d'aspiration**.
- **SEE** en quiescence (pruning des captures perdantes), évasions/mat détectés
  à l'horizon.
- Recherche **interruptible** (deadline pollée) + repli `Quick_Move`.

### Évaluation
- Matériel + **PST**, interpolé ouverture/finale par phase.
- Paires de fous, mobilité, tours (colonnes ouvertes/semi-ouvertes, 7ᵉ,
  connectées), **structure de pions en pur bitboard** (doublés, isolés, passés
  protégés/éloignés), sécurité du roi, activité du roi en finale, **tempo**.
- `Static` symétrique (départ = 0, miroir ⇒ `-Static`) ; symétrie testée.

### Protocole / temps
- XBoard/Winboard : `level`/`time`/`otim`, `st`/`sd`, `ping`, `setboard`,
  `usermove`/`move`. Pas de forfaits sous cutechess.

### Outillage de test
- `--selftest` (perft 1→5, roque, éval/symétrie, SEE, recherche).
- Mini-matchs vs GNU Chess (UCI) et A/B vs référence via `scripts/`.

## Lignes précédentes (développement, non taguées)

Historique complet des chantiers dans `DEVELOPMENT.md` (§ 1 à 6).

### Campagne « écart vs GNU Chess » — étape 1 (recherche) : aucun lot retenu

Instrumentation ajoutée : `scripts/gauntlet_gnu.sh` (juge 400 parties contre
GNU Chess 6.2.7, écart Elo relatif) et `scripts/sym_check.py` (symétrie de
l'évaluation, ≥ 3 000 positions, 0 écart). Point zéro mesuré : **25,5 %**
(−186 Elo) — pas les 15 %/≈ −300 annoncés.

Quatre lots de recherche implémentés puis **mesurés et rejetés** (aucun gain
≥ +15 Elo ; aucun arbre conservé) : échecs calmes en quiescence (**−42,7**),
élagage conscient des échecs (**+0,0**, +31 % nœuds), SEE dans le tri des
prises (**−7,0**), null move `Eval ≥ β` (**−51,9**). Le null move avec
vérification suggérait +17,8 Elo contre GNU mais l'auto-match donne −5,9
(INCONCLUSIVE) : non retenu.

Seule l'infrastructure iso-comportement est conservée : `Gives_Check` (vérifié
sur 733 130 coups) et SEE sur les coups calmes. Détail : `DEVELOPMENT.md` §70.
### Recherche : régime LMR, aging de l'history, flag PV, TT 64 MiB (+15 Elo, deux graines)

Quatre changements mesurés ensemble par SPRT (1+0.1, livre neutralisé, 1 000
parties, bornes `[0, 5]`) : table de transposition portée à **64 MiB** (16 MiB
avant), **flag PV** (`Beta − Alpha > 1`) propagé au régime LMR, **aging** de
`History`/`Cont_History` (halvés à chaque itération), et **régime LMR complet**
(PV −1 ply, nœuds cut +1, killers jamais réduits, coups donnant échec −1,
`S_Lmr_Hist` réactivé à 8 192). Deux graines indépendantes donnent le même
résultat : **+16,0 ± 14,1** (graine 7) et **+14,3 ± 14,1** (graine 11), soit
**+15,1 ± 10,0 Elo sur 2 000 parties** (score 0,522, LOS ~98 %). Les deux runs
s'arrêtent au plafond (LLR ~1,2 < 2,94) : tendance **reproductible mais non
prouvée** au sens SPRT strict, adoptée par défaut selon la convention du projet.
`--selftest` 145/145 ; `--bench 9/11/12` = 492 444 / 1 176 310 / 2 467 856.
Détail : `DEVELOPMENT.md` §80.

### Recherche : échecs en quiescence (`S_QChecks`) — négatif, désactivé

Échecs tranquilles cherchés au **premier pli de quiescence seulement** (hors
échec), après les captures et le stand-pat, derrière `S_QChecks` (défaut 0). Le
test de sûreté est `not Is_Attacked` (SEE renvoie 0 sur un coup calme), et la
génération est bornée à un pli. Coût mesuré : **+33 à +91 % de temps** selon la
profondeur sur `--bench` (−32 ± 16 Elo). SPRT `1+0.1` contre le lot ci-dessus :
**FAIL**, H0 accepté à 714 parties, **−34,7 ± 15,6 Elo** (LOS 0 %, score 0,450).
Comme la variante naïve historique (+49 % de temps), l'idée est **abandonnée** ;
le paramètre reste, désactivé. `--selftest` 145/145 ; `S_QChecks = 0` est
byte-identique (492 444 nœuds). Détail : `DEVELOPMENT.md` §81.

### Recherche : continuation history 2-ply (`S_Cont_History2_Weight`) — non retenu

Ajout d'une seconde table de continuation history (le *follow-up*), indexée sur
le coup deux plis plus haut, en plus de la 1-ply, à l'ordonnancement des coups
calmes. Coût structurel : `Search_Context` ~1,2 → ~2,3 Mio/thread et **KNpS
−5 à −7 %** (`--bench 11` : 2,19 → 2,04 Mnps). SPRT `1+0.1` contre le lot
ci-dessus (poids 4) : **INCONCLUSIVE**, **−9,0 ± 13,6 Elo** (LOS 9,7 %, score
0,487, LLR −1,19) ; poids 2 : même tendance. **Aucun gain** → implémentation
**retirée** (une table allouée/halvée même à poids 0 serait un coût à vide).
Détail : `DEVELOPMENT.md` §83.

### Recherche : flag « improving » (`S_Improving`) — non retenu

Comparaison de l'éval statique à celle de deux plis avant (même camp) pour
moduler razor, RFP, futility et LMP, derrière `S_Improving`. Trois variantes
testées : le schéma proposé est **neutre** (SPRT `1+0.1` : 0,501 sur 669 parties,
≈ 0 Elo, LLR −0,14) ; la version cohérente « relâcher quand improving » gonfle
l'arbre (**+53 %** en `--bench 11`) ; la version « élaguer plus quand
non-improving » n'est **pas inerte** flag off (682 515 ≠ 492 444 nœuds). Aucun
gain et pièges de signe/inertie → implémentation **retirée**. Détail :
`DEVELOPMENT.md` §84.

### Évaluation : imbalance matérielle (`P_Imb_KBNB`) — non retenu

Terme d'imbalance à la Kaufman, absent jusqu'ici : pour chaque camp,
`(fous − cavaliers) × P_Imb_KBNB × (8 − pions)`. Antisymétrique par
construction (fonction des seuls comptes du camp, soustraite entre camps) :
`scripts/sym_check.py` **0 écart sur 3000 positions**, `--selftest` 146/146.
SPRT `1+0.1` contre `main` (valeur 2) : **INCONCLUSIVE**, **−8,3 ± 13,5 Elo**
(LOS 11,3 %, score 0,488). Non retenu ; laissé **éteint** (défaut 0, inerte :
`--bench 9` = 492 444). Détail : `DEVELOPMENT.md` §85.

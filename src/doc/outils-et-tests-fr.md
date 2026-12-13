# Outils et tests : garder le moteur honnête

Un patch peut être rapide, élégant et faux. Ce document décrit les instruments
qui décident de son sort — `--selftest` (correction), perft (règles du jeu),
`--bench` (coût machine), SPRT (force réelle) —, l'ordre dans lequel ils
interviennent, et les règles qui empêchent de se raconter des histoires.

Rien ici ne mesure « l'élégance » : chaque instrument répond à une question
précise et ne dit rien des autres. Un perft parfait ne prouve pas que
l'évaluation est bonne ; une évaluation excellente ne rattrape pas un
générateur de coups faux.

## Le principe : corriger d'abord, décider ensuite

L'ordre d'évaluation est figé. Une modification ne saute jamais l'étape 1, et
aucune conclusion de force ne se prend sur un match court.

1. **Correction** : `--selftest` doit passer et les perft ne doivent **jamais**
   changer. Aucune exception.
2. **Coût** : `--bench` et le banc diagnostique vérifient que le patch n'échange
   pas une régression de force contre une hausse de nœuds.
3. **Force** : `scripts/sprt.sh` est le seul juge d'une amélioration de jeu.

```mermaid
flowchart TD
    Change["Modification movegen / recherche / éval"] --> Build["gprbuild -P babachess.gpr -XMode=release"]
    Build --> Self["./bin/babachess --selftest"]
    Self -->|échec| Revert["Revert du patch"]
    Self -->|"vert : perft inchangé, symétrie OK"| Bench["--bench 9 et diag_bench.py score"]
    Bench -->|régression objective nœuds / temps| Revert
    Bench -->|"neutre ou gain"| SPRT["scripts/sprt.sh 1+0.1 0 5 300 7 OLD NEW"]
    SPRT -->|PASS| Commit["Commit accepté"]
    SPRT -->|FAIL| Revert
    SPRT -->|INCONCLUSIVE| More["Plus de parties ou bornes élargies"] --> SPRT
```

La porte automatique existe aussi : `.github/workflows/ci.yml` exécute, à chaque
poussée, `check_docs.py` (parité FR/EN, liens), `check_style.py` (100 colonnes,
tabulations, espaces de fin de ligne), la construction `debug` avec
`-cargs:ada -gnatwe` (avertissement = échec), puis `release`, `portable` et
`checked` avec `--selftest` ; un second travail construit pour `aarch64` et
rejoue `--selftest` sous `qemu-aarch64-static`. `make check` reproduit en une
commande la partie locale de ces portes.

## `--selftest` : la suite interne

```bash
./bin/babachess --selftest    # sortie 0 si tout passe, non nulle sinon
```

Le mode retourne avant le chargement automatique des services orchestré par
`babachess.adb` : il n'ouvre ni livre par défaut ni tablebases (une option
`--book` / `--syzygy` explicite, lue plus tôt, ouvrirait en revanche le fichier
demandé). `BBChess.Self_Tests.Run` (`bbchess-self_tests.adb`) lance les paquets
enfants dans un ordre fixe, et **`BBChess.Test_Harness`** compte chaque
vérification.

```mermaid
flowchart TD
    Run["Self_Tests.Run"] --> Proto["Protocol.Self_Tests<br/>parsers go / setoption<br/>et dispatch capturé"]
    Run --> Board["Self_Tests.Board<br/>cohérence du plateau<br/>attaques, Between/Line"]
    Run --> Pos["Self_Tests.Position<br/>make/unmake, perft<br/>Zobrist, FEN, coups empaquetés"]
    Run --> Eval["Self_Tests.Eval<br/>Static = 0, miroir<br/>Breakdown, bornes"]
    Run --> Search["Self_Tests.Search<br/>Best_Move légal, MultiPV<br/>horloge, répétition"]
    Run --> Tables["Self_Tests.Tables<br/>SEE, Polyglot, TT, Syzygy"]
    Run --> Smp["Self_Tests.Smp<br/>recherche après Lazy SMP"]
    Run --> Text["Self_Tests.Text<br/>tampon de ligne, hexadécimal<br/>-TN / --threads"]
    Proto --> Harness["Test_Harness<br/>Passed / Failed"]
    Board --> Harness
    Pos --> Harness
    Eval --> Harness
    Search --> Harness
    Tables --> Harness
    Smp --> Harness
    Text --> Harness
    Harness --> Exit["332 checks passed, 0 failed<br/>exit 0, sinon exit 1"]
```

### Ce que couvre la suite

- **Primitives et plateau** : bit 0 = a1, bit 63 = h8, `Popcount`, tables de
  sauteurs (cavalier, roi, pions), `Between`/`Line`, comptes d'attaques des
  glissantes ; cohérence des 18 pièces après `Put_Piece`, `Remove_Piece` et
  `Move_Piece`, et rejet des préconditions fautives (case occupée, mauvaise
  pièce, cases identiques, case en passant hors bornes, `Lowest_Bit (0)`).
- **Position et movegen** : 20 coups légaux au départ ; aller-retour 1.e4 avec
  restauration de l'occupation, du trait et de la case en passant ; **perft 1 à 5**
  sur la position initiale (20, 400, 8 902, 197 281, 4 865 609) et perft 1 à 3 sur
  trois positions de référence (roque : 48/2 039/97 862 ; en passant :
  14/191/2 812 ; promotion : 44/1 486) ; droits de roque événementiels (un roi
  qui quitte e8 puis revient perd ses deux droits, une tour n'enlève que le sien).
- **Invariants incrémentaux** (test de propriété) : une marche aléatoire de
  coups légaux vérifie, à chaque nœud, que la clé Zobrist maintenue égale
  `Hash.Compute` et que le matériel + PST incrémental égale `Compute_Material`,
  puis que `Unmake_Move` restaure exactement l'état précédent.
- **Coups empaquetés** : `Unpack_Move (Pack_Move (M)) = M` sur tous les coups.
- **Échec par les coups** (test de propriété) : sur 400 parties aléatoires de 60
  plis, le prédicat rapide `Gives_Check` doit rendre le même verdict que l'oracle
  make/unmake + `King_In_Check`, sur **chaque** coup de chaque position visitée
  (≈ 730 000 coups à la dernière mesure). Un seul désaccord fait échouer le test.
- **Validation FEN** : un FEN laissant le camp sans le trait en échec, ou sans un
  roi par camp, est **rejeté** (`Constraint_Error`) ; un FEN valide fait
  l'aller-retour à l'identique, y compris une promotion et une case en passant
  valide (une case en passant sur la mauvaise rangée, avec une pièce incohérente
  ou sans pion à capturer est refusée).
- **Évaluation** : `Static` au départ vaut 0, le miroir d'une position donne
  `-Static`, `Breakdown` se recompose en `Static`, et les paramètres hors bornes
  ou inconnus sont traités sans bruit.
- **Recherche** : `Best_Move` à profondeur 3 rend un coup légal ; MultiPV rend une
  ligne légale ; avec une horloge (limites souple et dure) ou un plafond de
  nœuds, le coup rendu reste légal ; l'horloge des 50 coups (99) survit à
  `Unmake_Move` ; une position déjà vue deux fois donne un coup légal, puis
  `Reset_Search` vide l'historique ; une recherche monothread après un épisode
  Lazy SMP rend encore un coup légal.
- **SEE** : sept positions — prise d'une tour non défendue (+500), échange égal
  (0), cavalier contre pion (−220), défenseur épinglé ignoré (+900), prise en
  passant (+100), défense en rayons qui rend `Kxd5` illégal (+100), et la même
  position où `Kxd5` est légal (−800).
- **Tables** : clé Polyglot comparée à cinq FEN de référence (départ, roque, en
  passant capturable ou non, milieu de jeu) ; livre fichier durci (absent, vide,
  tronqué, taille invalide : rejeté avec un statut précis, sans plantage ni coup
  illégal) ; livre compilé non vide, trié par clé, vingt tirages légaux et
  **plus d'un coup distinct** (un générateur non réamorcé rejouerait toujours le
  même) ; aller-retour `Store`/`Probe` de la table de transposition ; un sondage
  DTZ qui échoue ne laisse pas de coup derrière lui.
- **Couche protocole** (`BBChess.Protocol.Self_Tests`) : parsers purs `go`,
  `setoption`, `level`, `time`, `-TN`/`--threads` (valeurs valides, malformées,
  absentes) et dispatch capturé (`uci` et ses 15 lignes d'options, `isready`,
  `position startpos|fen|moves`, FEN rejetée, `d`, ligne trop longue, ligne vide,
  coup nu, `quit`). Aucun ne démarre de recherche.

### Le compteur

Chaque vérification fausse est signalée (`FAILED: ...`) sans interrompre la
suite ; le bilan final affiche `N checks passed, M failed` et **un seul échec
positionne le code de sortie** à non-zéro, donc la CI échoue réellement. Sinon
la sortie se termine par `all self tests OK`.

| Build | Vérifications | Pourquoi |
|---|---|---|
| `release`, `portable` | 332 | les contrats sont compilés hors du binaire |
| `checked`, `debug` | 345 | assertions et préconditions actives : 13 vérifications de plus |

Le total est un **contrat** : ajouter une vérification oblige à mettre à jour
`README`, ce document et `AGENTS.md`. Les compter à la main ne sert à rien, il
suffit de lancer `--selftest` dans les deux modes.

## Perft : l'oracle de correction

### Ce que c'est

**Perft** (de *performance test*) répond à une seule question, mais elle
conditionne tout le reste :

> Depuis cette position, combien de **suites de coups légaux** existent-elles
> exactement, sur `d` demi-coups ?

C'est un simple comptage d'arbre : on développe toutes les positions légales
jusqu'à la profondeur `d`, sans élagage, sans évaluation, sans table de
transposition, et on compte les **feuilles**. Aucune intelligence là-dedans — et
c'est précisément ce qui en fait un oracle : la bonne réponse est un nombre
entier, indépendant du matériel, de la vitesse et du style de programmation.

`BBChess.Perft.Nodes` est la récursion complète : `Generate_Legal_Moves`,
`Make_Move`, appel récursif, `Unmake_Move`. Vingt lignes, aucune heuristique.

### Un exemple qu'on peut compter à la main

Position minimale, deux rois seuls, les Blancs au trait :

```text
8/8/8/8/8/8/8/K6k w - - 0 1
```

Le roi blanc en a1 a trois cases (a2, b1, b2) ; le roi noir en h1 n'est jamais à
portée. Donc `perft(1) = 3`. À chaque demi-coup, la même arithmétique :

```text
profondeur 0        a1                       1 nœud
profondeur 1        Ka2  Kb1  Kb2            3
profondeur 2        3 × 3 = 9 positions     9 feuilles
profondeur 3        3 × 9 = 27 positions   54 feuilles
profondeur 4        ...                    324 feuilles
```

Vérifié par le moteur : `--perft "8/8/8/8/8/8/8/K6k w - - 0 1" 4` rend `324`.
La récurrence est celle qu'on lit dans le code :

```text
perft (position, 0) = 1
perft (position, d) = somme sur chaque coup légal m de perft (position après m, d−1)
```

Sur la position initiale, la même récurrence donne la suite de référence
20 → 400 → 8 902 → 197 281 → 4 865 609 → 119 060 324. Le rapport entre deux
profondeurs consécutives — le **facteur de branchement effectif** — vaut ≈ 24,6
à la profondeur 5 : c'est le nombre qui explique pourquoi la recherche a besoin
d'élaguer.

### Ce qu'un perft cassé vous dit

Un perft qui change après un patch n'est **jamais** une amélioration : c'est une
régression de règles. La profondeur à laquelle le compte diverge désigne le coupable.

| Symptôme | Cause la plus probable |
|---|---|
| `d1` faux dès le départ | génération des coups, tableaux d'attaques, sens des bits |
| `d1` juste, `d2` faux | `Make_Move`/`Unmake_Move` : état incrémental, trait, case en passant |
| écart sur la position de roque | droits de roque, cases de sortie, tour qui repasse |
| écart sur la position « en passant » | prise en passant, échec à la découverte, épingles |
| écart sur la position de promotion | promotions, échec découvert après promotion |
| écart dès le chargement d'une FEN | lecture du plateau (`BBChess.Fen`), pas le movegen |

Pour localiser une divergence, la technique est le **divide** : on compare les
sous-totaux par coup à la racine (le premier coup dont le sous-arbre diffère
contient le bug), puis on descend dans ce sous-arbre en rejouant le coup. Le
moteur n'a pas de sortie `divide` : on la reconstitue avec `--perft` sur la FEN
de l'enfant (ou avec `go perft` d'un autre moteur), en descendant profondeur par
profondeur.

### La suite de référence

Six positions suffisent à couvrir les règles délicates. `scripts/perft_suite.sh`
compare le moteur à ces valeurs exactes, qui ne doivent **jamais** changer.

| Position | d1 | d2 | d3 | d4 | d5 | d6 |
|---|---|---|---|---|---|---|
| Départ | 20 | 400 | 8 902 | 197 281 | 4 865 609 | 119 060 324 |
| Kiwipete (roque) | 48 | 2 039 | 97 862 | 4 085 603 | 193 690 690 | 8 031 647 685 |
| n° 3 (finale, ep) | 14 | 191 | 2 812 | 43 238 | 674 624 | 11 030 083 |
| n° 4 (promotions noires) | 6 | 264 | 9 467 | 422 333 | 15 833 292 | — |
| n° 5 (promotions, découverte) | 44 | 1 486 | 62 379 | 2 103 487 | 89 941 194 | — |
| n° 6 (milieu de jeu calme) | 46 | 2 079 | 89 890 | 3 894 594 | 164 075 551 | — |

Les comptes sont sur **64 bits** (`Perft.Count_Type`) : la profondeur 6 de
Kiwipete (8,03 milliards) reste exacte, et coûte quelques minutes. Ordres de
grandeur mesurés ici, en `release` : Kiwipete `d5` (193,7 M nœuds) ≈ 4 s ; départ
`d6` (119 M) ≈ 2,5 s ; Kiwipete `d6` ≈ 3 min.

### Où le perft tourne

```bash
# un compte isolé, sans rien lancer d'autre
./bin/babachess --perft "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1" 4

# la suite complète contre les valeurs de référence
scripts/perft_suite.sh                 # jusqu'à d5
scripts/perft_suite.sh --deep          # jusqu'à d6 (Kiwipete : 8,03 G)

# et, à chaque --selftest, la version courte (départ 1-5, trois positions 1-3)
./bin/babachess --selftest
```

Trois niveaux donc : le `--selftest` de tous les jours (quelques secondes), la
suite de référence avant un commit touchant le movegen, et `--deep` quand on
doute sérieusement du générateur.

### La valeur historique du perft

Le moteur a été validé contre **deux** oracles, pas un : les valeurs connues du
Chess Programming Wiki, et le moteur **mailbox** d'AdaChess, retiré du dépôt au
fork. Comparer deux générateurs écrits indépendamment, sur des milliers de
positions tirées au hasard, attrape les erreurs que des constantes figées
laissent passer (un bug symétrique entre les deux camps, par exemple, peut
conserver le total tout en faussant le jeu).

### Ce que le perft ne voit pas

Le perft ne dit rien de l'évaluation, de l'ordonnancement, de la table de
transposition, de la gestion du temps, ni des trois règles qui ne sont pas des
coups : nulle par répétition, règle des 50 coups, matériel insuffisant. Il ne
voit pas non plus un moteur lent. Un `perft` vert est une **condition
nécessaire**, jamais une preuve de qualité — d'où les autres instruments.

## `--bench` : coût machine reproductible

```bash
./bin/babachess --bench       # profondeur 8 par défaut
./bin/babachess --bench 9     # 8 positions fixes, nœuds / temps / knps
```

`Run_Bench` (`babachess.adb`) charge huit FEN figés, les cherche à profondeur
fixe avec une TT réinitialisée (`Reset_Search`, `Reset_Nodes`) et rapporte
nœuds, temps et knps. La recherche est déterministe à profondeur fixe : deux
binaires se comparent exactement, et un arbre inchangé se reconnaît au nœud près.

Références de l'arbre courant, `release` : **467 051** nœuds à `--bench 9`,
**1 809 934** à `--bench 12`, **4 767 382** à `--bench 14`. Un refactor qui
déplace ces nombres n'est pas un refactor : il change le jeu.

Le build `portable` produit le **même arbre** (même suite de coups, mêmes
nœuds) environ 25 % plus lentement. Les deux modes partagent `obj/` : après un
changement de mode, `rm -rf obj` avant de comparer, sinon des objets périmés
peuvent sauter les vérifications modifiées.

## Modes d'évaluation : `--eval-fens`, `--params`, `--dump-params`

Ces trois modes servent au réglage et n'ouvrent pas de moteur de jeu :

- `--dump-params` affiche `Nom Valeur`, une ligne par paramètre scalaire (les
  `P_*` de l'évaluation et les `S_*` de la recherche).
- `--eval-fens <fichier>` lit un FEN par ligne (ou `FEN;résultat`) et imprime
  l'évaluation statique **blanche-positive**, un entier par ligne. Un FEN
  invalide imprime `0`.
- `--params <fichier>` charge un jeu de paramètres avant **tout** mode ; le
  fichier est lu par l'évaluation et par la recherche.

Ils sont la seule façon de modifier l'évaluation sans rebuild, ce que le
réglage exploite massivement.

## `--threads` : Lazy SMP

```bash
./bin/babachess --threads 4 --bench 9
```

`--threads N` fixe le nombre de tâches de recherche (1 à 16), réglable aussi par
UCI (`setoption name Threads value N`). La table de transposition est partagée,
killers, historique et compteurs sont par thread, le drapeau d'arrêt est
atomique. Pour mesurer, gardez le budget de temps identique : le SMP augmente
l'occupation CPU, pas le temps du coup. `--selftest` et `--bench` n'en dépendent
pas : ils cherchent en monothread.

## SPRT : l'outil de décision

Un A/B à taille fixe de 20 à 60 parties donne des écarts contradictoires
(±65-80 Elo) : il ne peut rien trancher. Le script remplace cela par un test
séquentiel (Wald) piloté par `cutechess-cli -sprt`.

```bash
scripts/sprt.sh [tc] [elo0] [elo1] [max_games] [seed] [old] [new]
# défauts :           1+0.1  0     5     2000        7     ~/bin/adachess_bb  bin/babachess
```

Hypothèses : **H0**, NEW ne dépasse pas OLD de `elo0` (→ FAIL) ; **H1**, NEW
dépasse OLD d'au moins `elo1` (→ PASS). Après chaque partie le LLR est comparé
aux bornes `ln((1-β)/α)` et `ln(β/(1-α))` ; avec α = β = 0,05 elles valent
±2,944. Verdicts et codes de sortie : `PASS` (H1 acceptée, code 0), `FAIL` (H0
acceptée, code 1), `INCONCLUSIVE` (plafond atteint, code 2).

Chaque ouverture de `openings/openings.epd` est jouée **deux fois, couleurs
inversées** (`-games 2 -rounds max_games/2 -repeat`) pour supprimer le biais de
couleur et décorréler les parties. Le script **neutralise `books/book.bin`**
pendant tout le match et le restaure via `trap ... EXIT`, car la recherche de
livre par défaut regarde à côté de l'exécutable et de son parent : un binaire
dans `bin/` trouverait le livre, un binaire dans `/tmp` non. Le mode
**nœuds fixes** (`NODES=20000`) remplace l'horloge par un budget de nœuds : il
mesure la qualité de la recherche indépendamment de la vitesse de la machine.

**Pour valider un patch, passez le binaire d'avant en OLD** :

```bash
scripts/sprt.sh 1+0.1 0 5 300 7 /tmp/opencode/previous_build bin/babachess
```

Comparer directement à la référence `bb-1.0` donne un PASS immédiat, l'écart
étant d'environ +300 Elo.

```mermaid
sequenceDiagram
    participant S as scripts/sprt.sh
    participant C as cutechess-cli
    participant O as OLD (binaire précédent)
    participant N as NEW (binaire patché)
    S->>S: neutralise books/book.bin
    S->>C: -engine OLD, -engine NEW, -sprt elo0=0 elo1=5
    loop plafond max_games, -repeat
        C->>O: ouverture, trait blanc
        O-->>C: coup et résultat
        C->>N: même ouverture, trait noir
        N-->>C: coup et résultat
        C->>C: met à jour le LLR
    end
    C-->>S: dernière ligne SPRT: llr lbound ubound
    S->>S: verdict LLR plus 2.944 PASS moins 2.944 FAIL sinon INCONCLUSIVE
    S->>S: restaure books/book.bin (trap EXIT)
    S-->>S: code de sortie 0 / 1 / 2
```

### La règle des ~300 parties

Un contrôle **HEAD vs HEAD** (binaires identiques) sur 40 parties a donné
41,2 %, soit un écart apparent de ±60 Elo : la barre d'erreur à 40 parties est
**±87 Elo**. À **300 parties** elle tombe à **±33-36 Elo**. Ne tranchez donc
**jamais** sous ~300 parties ; seuls les écarts objectifs de `--bench`
(nœuds/temps) peuvent écarter un candidat plus tôt. Un FAIL est une information
utile : un patch neutre (±2 Elo) est rejeté vite et pour un coût faible.

## `scripts/ab.sh` et `scripts/vs_gnuchess.sh` : le thermomètre, pas le juge

```bash
scripts/ab.sh 1+0.1 20 7           # référence bb-1.0 vs HEAD, tc, parties, graine
scripts/vs_gnuchess.sh 30+1 12 7   # vs GNU Chess (UCI), tc, parties, graine
```

`ab.sh` oppose `~/bin/adachess_bb` (référence figée) à `bin/babachess`, livre
neutralisé lui aussi. `vs_gnuchess.sh` affronte GNU Chess (~2400-2500 Elo) via le
wrapper `~/bin/gnuchess_uci.sh` (GNU Chess en mode XBoard y est enveloppé en UCI,
seul protocole que parle le moteur). Ces deux scripts sont **propres à la
machine** et leur score sur 20 à 60 parties vaut ±65-80 Elo de bruit : une
intuition, jamais une décision.

## `scripts/diag_bench.py` : le banc multi-positions

Optimiser une seule position (le blunder `f6g5` des §17-18) a conduit à des
impasses. Le banc diagnostique remplace la position unique par un
**thermomètre global** de 40 positions issues des parties perdues contre GNU,
chacune annotée du coup attendu de Stockfish.

```bash
python3 scripts/diag_bench.py build   [--pgn F ...] [--depth 12] [--max 40]
python3 scripts/diag_bench.py score --binary bin/babachess [--depth 14]
```

`build` retient les erreurs graduées (perte 1 à 6 pions, pour éviter un banc
saturé de mats) et écrit `bench/diag.tsv`. `score` rejoue chaque position avec un
**processus BB neuf** (TT isolé, `OwnBook=false`, donc reproductible) et rapporte
le taux de coups corrects et la perte moyenne vs Stockfish, bornée à ±10 pions.
Le banc dépend de `python-chess` et de Stockfish (`/usr/games/stockfish`).
Baseline documentée : **11/40 coups corrects (28 %), perte moyenne +0,33 pion**.
C'est un contrôle de non-régression en complément de `--selftest` : on ne cible
jamais une position isolée, on surveille la moyenne.

## Réglage : `scripts/texel_extract.py`, `scripts/texel.py`, `scripts/spsa.py`

Les paramètres de l'évaluation se règlent sans rebuild, par `--params`. Deux
familles d'outils coexistent : le tuner **Texel** (erreur statique) et **SPSA**
(résultat des parties).

```mermaid
flowchart LR
    SP["auto-jeu du moteur<br/>PGN"] -->|texel_extract.py| DS["dataset FEN;résultat<br/>positions calmes"]
    BIN["bin/babachess"] -->|--dump-params| PAR["paramètres par défaut"]
    DS -->|texel.py| TP["params Texel"]
    PAR -->|texel.py| TP
    BIN -->|"--eval-fens --params"| TP
    PAR -->|spsa.py| SP2["params SPSA"]
    BIN -->|"wrappers --params"| SP2
    TP --> SPRT2["SPRT ~300 parties vs HEAD"]
    SP2 --> SPRT2
    SPRT2 -->|PASS| ACC["Adoption"]
    SPRT2 -->|FAIL| REJ["Rejet, résultat consigné"]
    BIN -->|diag_bench.py score| DIAG["40 positions diag.tsv"]
```

**`texel_extract.py`** construit le jeu de données à partir de PGN d'**auto-jeu**
du moteur : quelques positions *calmes* par partie (hors ouverture, hors échec,
hors dernière adjudication), étiquetées du résultat du point de vue des Blancs.
**`texel.py`** fait une descente de coordonnées sur les `P_*`, les tables
pièce-case et les tables de pions passés : il minimise l'erreur sigmoïde
`sigmoid(K · Static / 400)` vs résultat, évalue chaque candidat avec le moteur
lui-même (`--eval-fens --params`), et garde un jeu de validation séparé (10 %)
comme garde anti-sur-apprentissage. Il demande `numpy`, et accepte `--only`
pour ne régler qu'un sous-ensemble.

```bash
python3 scripts/texel_extract.py /tmp/opencode/selfplay.txt pgn/*.pgn --per-game 20
python3 scripts/texel.py /tmp/opencode/selfplay.txt --rounds 6 \
    --out /tmp/opencode/tuned.txt
```

**`spsa.py`** optimise le **résultat réel des parties** au lieu de l'erreur
statique : il compare deux jeux de paramètres avec le **même binaire** via des
wrappers `--params`, perturbe simultanément 35 paramètres d'évaluation (matériel
exclu) et, en option, les 11 paramètres de recherche (`--search-only`), joue un
match A/B et met à jour le pas SPSA (`c_k = c0/(k+1)^0.101`,
`a_k = 6/(k+1+10)^0.602`). Le livre est neutralisé et restauré même sur signal,
avec un instantané à chaque itération :

```bash
python3 scripts/spsa.py --iterations 50 --games 200 --tc 1+0.1 \
    --binary bin/babachess --out /tmp/opencode/spsa
```

Résultat documenté, **négatif**, pour la voie Texel sur parties humaines
(`scripts/gen_dataset.py` + `scripts/tune.py`, conservés pour mémoire) : la MSE
baisse (train 0,2173 → 0,2141 sur 100 000 positions) mais le jeu obtenu perd
≈ 38 Elo en SPRT. La MSE reste déconnectée de la force. Les paramètres par
défaut actuels viennent, eux, du tuner auto-jeu (§72 de `DEVELOPMENT.md`).

Un run utile dure des heures. Quel que soit le tuner, le jeu final doit être
**re-validé par un SPRT de ~300 parties** à cadence réelle, jamais adopté sur la
seule MSE. Le tuner propose, le SPRT dispose. Le SPRT d'un jeu de `--params`
passe par un wrapper, comme en génère `spsa.py` :

```bash
printf '#!/bin/sh\nexec "$PWD/bin/babachess" --params /tmp/opencode/tuned.txt "$@"\n' \
    > /tmp/opencode/tuned_wrap.sh && chmod +x /tmp/opencode/tuned_wrap.sh
scripts/sprt.sh 1+0.1 0 5 300 7 "$PWD/bin/babachess" /tmp/opencode/tuned_wrap.sh
```

## Règles de décision, en résumé

1. `--selftest` vert et perft inchangé : **obligatoire** avant tout match.
2. Toute évaluation nouvelle reste **symétrique** (`Static` au départ = 0).
3. Ne rien trancher sous ~300 parties : à 40, la barre d'erreur est ±87 Elo.
4. `scripts/sprt.sh` est **l'outil de décision** ; `ab.sh` et
   `vs_gnuchess.sh` sont des thermomètres bruités.
5. `--bench` et `diag_bench.py` sont des contrôles de non-régression, pas des
   cibles d'optimisation. On ne cible jamais une position isolée.
6. Un tuner qui baisse la MSE ne suffit pas : le jeu obtenu repasse par un SPRT.

## Références

- Perft : <https://www.chessprogramming.org/Perft>
- SPSA : <https://www.chessprogramming.org/SPSA>
- Réglage automatique (dont Texel) : <https://www.chessprogramming.org/Automated_Tuning>
- Tests de moteurs : <https://www.chessprogramming.org/Testing>
- Forum TalkChess : <https://talkchess.com>
- Journal d'ingénierie, sections 7sexies, 8, 15, 19, 20, 21 et 72 : `DEVELOPMENT.md`
  à la racine du dépôt.

# BabaChess : documentation du moteur

BabaChess (BB) est né du fork du projet
[AdaChess](https://github.com/adachess/AdaChess), puis de la conversion de la
représentation **mailbox** de l'échiquier vers une représentation **bitboard**.
Après de nombreuses optimisations, il est devenu un projet à part entière. Il est
écrit en **Ada 2022**, vit dans `src/` et se construit par le projet
`babachess.gpr` vers l'exécutable `bin/babachess`. Le moteur **mailbox**
d'AdaChess (dit **MB**) a été **retiré** du dépôt au moment du fork : ses
valeurs de perft servent toujours de référence de validation. La journalisation
d'ingénierie fait foi dans `DEVELOPMENT.md` (racine, en français ; la partie
pré-fork §1-§47 est archivée dans `DEVELOPMENT_HISTORY.md`) ;
`CHANGELOG.md` couvre les versions du moteur.

> **Développement assisté par IA.** Toutes les modifications apportées au projet
> depuis le fork initial (moteur, scripts, tests et documentation
> incluse) ont été réalisées **avec l'aide d'agents IA** ; **aucun développement
> n'a été fait manuellement**. Modèle principal : **DeepSeek V4.1 Flash** ;
> corrections et compléments apportés par des **prompts générés avec Claude** et
> **Kimi K3**. Outils de travail de base : **opencode** (plugin
> **oh-my-openagent**) et des **interfaces web**.

BB parle **UCI** (le protocole s'ouvre par la commande `uci` ; le moteur ne parle
rien d'autre). Il gère une horloge `wtime`/`btime`/`winc`/`binc`, un livre
d'ouvertures **Polyglot**, des tablebases **Syzygy** (via Fathom vendorisé) et le
multi-thread **Lazy SMP**.

## Principes d'architecture

Le cœur du moteur est un **noyau fonctionnel sans état global** : les paquets
`BBChess.*` manipulent une valeur `Position_Type` passée en paramètre, jamais une
variable cachée. Seuls le contexte de recherche et les tables précalculées
portent de l'état, et celui-ci est explicitement réinitialisé (`Reset_Search`).

- **Représentation** : 12 bitboards (un par pièce) plus les occupations
  couleur/totale, maintenues de façon incrémentale par `Put_Piece` /
  `Remove_Piece`. Convention `BBChess.Board` : case = `rank * 8 + file`, a1 = bit 0,
  h8 = bit 63.
- **Attaques** : tableaux précalculés pour les sauteurs (cavalier, roi, pions) et
  recherche indexée par masque d'occupation pour les pièces glissantes
  (PEXT/BMI2, avec repli logiciel en mode `portable`). Les opérations de bits
  matérielles sont dans le shim C `bbchess-bits.c`.
- **Coups** : un `Move_Type` compact (départ, arrivée, pièce, promotion, drapeau)
  et un couple `Make_Move` / `Unmake_Move` en **snapshot + `Undo_Info`**, ce qui
  rend la position copiable et simplifie perft, recherche et FEN.
- **Movegen** : stratégie « correction d'abord » : génération pseudo-légale,
  puis filtre de légalité (masque d'épingles quand on n'est pas en échec). Le
  générateur tactique séparé alimente la quiescence.
- **Recherche** : itération progressive avec table de transposition, PVS,
  ordonnancement (coup de hash, MVV-LVA, killers, historique), LMR, null-move,
  futility inverse, extension d'échec et quiescence (SEE). La recherche temporisée
  est interruptible.
- **Évaluation** : matériel + PST interpolés par la phase, complétés par mobilité,
  paire de fous, structure de pions, tours et sécurité du roi. `Static` est
  symétrique ; `Evaluate` ajoute un bonus de tempo pour le trait.

### Architecture des paquets

```mermaid
flowchart TD
    Main["babachess.adb<br/>procedure BabaChess"]
    subgraph Noyau["Noyau position"]
        Pieces["BBChess.Pieces<br/>bbchess-pieces.ads"]
        Board["BBChess.Board<br/>bbchess-board.ads"]
        Moves["BBChess.Moves<br/>bbchess-moves.ads"]
        Hash["BBChess.Hash<br/>bbchess-hash.ads"]
        Attacks["BBChess.Attacks<br/>bbchess-attacks.ads"]
        Fen["BBChess.Fen<br/>bbchess-fen.ads"]
    end
    subgraph Jeu["Jeu et recherche"]
        Movegen["BBChess.Movegen"]
        Search["BBChess.Search"]
        Eval["BBChess.Eval"]
        See["BBChess.See"]
        Notation["BBChess.Notation"]
        Clocks["BBChess.Clocks<br/>temps souple / dur"]
        TT["Search.TT<br/>table de transposition"]
        PV["Search.PV"]
        Report["Search.Report"]
    end
    subgraph Services["Services externes"]
        Polyglot["BBChess.Polyglot"]
        Embedded["BBChess.Embedded_Book<br/>unité générée"]
        Syzygy["BBChess.Syzygy"]
        Fathom["Fathom (C)<br/>fathom/tbprobe.c"]
        Bits["bbchess-bits.c<br/>POPCNT / CTZ / PEXT"]
    end
    subgraph Protocole["Protocole (UCI)"]
        Proto["BBChess.Protocol"]
        ProtoUCI["Protocol.UCI<br/>parsers go/setoption"]
    end
    Text["BBChess.Text<br/>version, Image, hexadécimal"]
    Tests["BBChess.Self_Tests"]
    ProtoTests["Protocol.Self_Tests"]
    Harness["BBChess.Test_Harness"]
    Perft["BBChess.Perft"]

    Main --> Proto
    Main --> Search
    Main --> Tests
    Main --> Text
    Proto --> ProtoUCI
    Proto --> Search
    Proto --> Polyglot
    Proto --> Syzygy
    Proto --> Clocks
    Polyglot --> Embedded
    Search --> Movegen
    Search --> Eval
    Search --> See
    Search --> Syzygy
    Search --> Hash
    Search --> TT
    Search --> PV
    Search --> Report
    Movegen --> Attacks
    Movegen --> Moves
    See --> Attacks
    See --> Movegen
    Eval --> Attacks
    Fen --> Movegen
    Moves --> Hash
    Moves --> Eval
    Board --> Attacks
    Tests --> Perft
    Tests --> Search
    Tests --> Eval
    Tests --> ProtoTests
    ProtoTests --> Proto
    Tests --> Harness
    ProtoTests --> Harness
    Syzygy --> Fathom
    Attacks --> Bits
    Board --> Bits
```

Le schéma ne dessine que les paquets principaux : les paquets enfants de
`Self_Tests` (Board, Position, Eval, Search, Tables, Smp, Text) et les
sous-unités de `Search` (itération, racine, négamax, quiescence, sondes) sont
décrits dans [outils-et-tests-fr.md](outils-et-tests-fr.md) et
[recherche-fr.md](recherche-fr.md).

Le paquet **`BBChess.Protocol`** porte la session de jeu (position, historique
de répétition, horloge, livre) et le dispatch des commandes ; il ne touche
**jamais** `Ada.Text_IO` — chaque ligne sortie passe par un callback
(`Line_Writer`) fourni par `babachess.adb`, qui le branche sur le verrou console
de `BBChess.Search` (le même que la tâche de recherche UCI asynchrone). Ses
sous-paquet `.UCI` ne contient que des **parsers purs**, testés sans entrée
standard. La couche XBoard a été retirée en 1.6.0 : le moteur est UCI seulement.

### Flux de données

Le chargement d'une position passe toujours par une valeur `Position_Type`.
`BBChess.Fen` l'initialise, `BBChess.Movegen` la lit pour produire les coups,
`BBChess.Search` la fait évoluer par `Make_Move`/`Unmake_Move` et interroge
`BBChess.Eval`. La table de transposition, le livre Polyglot et les tablebases
Syzygy sont des **composants latéraux** consultés pendant la recherche, jamais
des propriétaires de la position.

```mermaid
flowchart LR
    FEN["FEN / setboard<br/>BBChess.Fen"] --> Board["Position_Type<br/>BBChess.Board"]
    Board --> Movegen["Génération légale<br/>BBChess.Movegen"]
    Movegen --> Search["Recherche alpha-bêta<br/>BBChess.Search"]
    Search <--> Eval["Évaluation statique<br/>BBChess.Eval"]
    Search <--> TT["Table de transposition<br/>BBChess.Hash"]
    Search -.->|"coups tactiques"| SEE["SEE<br/>BBChess.See"]
    Book["Livre Polyglot<br/>BBChess.Polyglot"] -.->|"coup direct"| Search
    TB["Syzygy WDL<br/>BBChess.Syzygy"] -.->|"sondage finale"| Search
    Search --> Notation["Notation coordonnée<br/>BBChess.Notation"]
    Notation --> Out["move / bestmove"]
```

## Interface en ligne de commande

| Mode | Effet |
|---|---|
| `--selftest` | Exécute la suite interne (`BBChess.Self_Tests`) : 332 vérifications en release/portable (345 avec assertions) — plateau, movegen, perft, Zobrist incrémental, coups empaquetés, FEN, évaluation, recherche, SEE, Polyglot, protocole. Sortie 0. |
| `--perft <FEN> <profondeur>` | Compte les suites de coups légaux d'une position jusqu'à cette profondeur (`BBChess.Perft`) et affiche le total. |
| `--version` | Affiche la bannière de version et sort. |
| `--bench [profondeur]` | Cherche 8 positions fixes à profondeur donnée (défaut 8) et rapporte nœuds, temps et knps. |
| `--threads N` | Nombre de threads de recherche Lazy SMP (1 à 16). La table de transposition est partagée, les heuristiques sont par thread. Formes équivalentes : `-TN` et `--thread=N`. |
| `--book <fichier>` | Ouvre un livre d'ouvertures Polyglot `.bin`. Sans option, BB tente des emplacements conventionnels (`books/book.bin`, dossier de l'exécutable, `~/.babachess/book.bin`). |
| `--syzygy <dossier>` | Initialise les tablebases Syzygy via `BBChess.Syzygy.Init`. Inerte sans fichiers `.rtbw`/`.rtbz`. |
| `--dump-params` | Affiche les paramètres scalaires de l'évaluation (`BBChess.Eval.Dump_Params`). |
| `--eval-fens <fichier>` | Lit un FEN par ligne (`FEN` ou `FEN;résultat`) et imprime l'évaluation statique blanche-positive, un entier par ligne. |
| `--params <fichier>` | Charge un fichier de paramètres d'évaluation ; s'applique à **tous** les modes. |

`--params` s'applique à tous les modes. `--threads` ne concerne que la recherche
temporisée des modes de jeu : `--selftest` et `--bench` l'ignorent. Les options
`--book` et `--syzygy` sont lues avant la sélection du mode, donc elles ouvrent
bien le fichier demandé ; en revanche `--selftest`, `--bench` et `--eval-fens`
retournent avant le chargement automatique du livre par défaut et ne sondent
jamais livre ni tablebases.

**Ordre des arguments** : les modes spéciaux (`--selftest`, `--bench`,
`--eval-fens`, `--dump-params`, `--perft`, `--version`) sont reconnus en
**premier argument** (`Argument (1)`). `--params`, `--book`, `--syzygy` et
`--threads` doivent donc être placés **après** le mode, p. ex.
`--bench 9 --params p.txt` et non `--params p.txt --bench 9` (sinon le mode n'est
pas reconnu et le moteur entre dans la boucle interactive). `--perft` consomme
deux arguments de plus : `--perft "<FEN>" <profondeur>`.

En mode UCI, les mêmes fonctions sont exposées par `setoption` (`Hash`, `Threads`,
`OwnBook`, `BookFile`, `SyzygyPath`, `MultiPV`, `UCI_LimitStrength`,
`UCI_Elo`) et par `go` (`wtime`, `btime`, `winc`, `binc`, `movetime`, `depth`,
`nodes`, `infinite`, `searchmoves`, `mate`). La recherche UCI est
**asynchrone** (Phase 5) : le `go` s'exécute dans une tâche, donc `isready`
répond `readyok` pendant la recherche, `stop` l'interrompt (le coup courant est
rendu immédiatement) et `quit` arrête la recherche puis sort. `go nodes N`
s'arrête au plafond de nœuds et `go infinite` ne s'arrête que sur `stop` (ou
`quit`). Il n'y a pas de second protocole : toute recherche passe par cette
tâche.

## Construction

```bash
gprbuild -P babachess.gpr -XMode=release    # -> bin/babachess (POPCNT/BMI2)
gprbuild -P babachess.gpr -XMode=checked    # -> bin/babachess (release + contrôles)
gprbuild -P babachess.gpr -XMode=portable   # -> bin/babachess (repli logiciel)
gprbuild -P babachess.gpr -XMode=debug      # -> bin/babachess (assertions)
```

`release` (défaut) compile avec `-mpopcnt -mbmi -mbmi2` et emploie `_pext_u64`
pour les attaques glissantes : il exige un processeur compatible BMI2. `portable`
retire ces commutateurs et utilise le repli logiciel de `bbchess-bits.c`
(environ 25 % plus lent, mais tourne sur tout x86-64). Les deux modes partagent
`obj/` : après une construction `portable`, ne comparez pas `--bench` avec un
binaire `release` sans `rm -rf obj`.

## Index de la documentation

- [bitboards-fr.md](bitboards-fr.md) : représentation du plateau, pièces, attaques,
  hachage Zobrist et lecture FEN (`BBChess.Board`, `BBChess.Pieces`,
  `BBChess.Attacks`, `BBChess.Hash`, `BBChess.Fen`).
- [evaluation-fr.md](evaluation-fr.md) : évaluation statique, phase, termes
  positionnels et paramètres ajustables (`BBChess.Eval`).
- [recherche-fr.md](recherche-fr.md) : génération de coups, make/unmake, SEE,
  alpha-bêta, table de transposition et Lazy SMP (`BBChess.Movegen`,
  `BBChess.Moves`, `BBChess.See`, `BBChess.Search`).
- [finales-fr.md](finales-fr.md) : tablebases Syzygy via Fathom, sondage WDL
  (`BBChess.Syzygy`, `src/fathom/`).
- [ouvertures-fr.md](ouvertures-fr.md) : livre d'ouvertures Polyglot, clé compatible
  et sondage pondéré (`BBChess.Polyglot`).
- [outils-et-tests-fr.md](outils-et-tests-fr.md) : `--selftest`, perft, `--bench`,
  `--eval-fens`, `--params`, scripts de mesure et SPRT.
- [build-and-cpu-fr.md](build-and-cpu-fr.md) : modes de construction (`release`,
  `checked`, `portable`, `debug`), commutateurs GNAT/C exacts, alias
  `-T#`/`--thread=#` et historique des optimisations CPU.
- `CHANGELOG_TECHNIQUE.md` (racine) : chantier solidité / propreté / performance
  (P0-P7) — nettoyage C, invariant `Squares`, avertissements, `Piece_Values`,
  SEE itérative, factorisation, `Cont_History` 16 bits.

## Références

- Chess Programming Wiki : <https://www.chessprogramming.org/Main_Page>
- Universal Chess Interface : <https://www.chessprogramming.org/Universal_Chess_Interface>
- Lazy SMP : <https://www.chessprogramming.org/Lazy_SMP>
- Forum TalkChess : <https://talkchess.com>

Le journal de développement détaillé (choix, mesures, résultats négatifs,
phase courante §48 et après) reste `DEVELOPMENT.md` à la racine du dépôt ; le
parcours pré-fork (§1-§47) est dans `DEVELOPMENT_HISTORY.md`.

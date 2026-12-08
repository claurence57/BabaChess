# BabaChess

> **Ligne de développement 2.x** (branche `babachess-2.x`) : ce README et le
> [guide](docs/README-fr.md) décrivent la 2.x. La ligne 1.x est figée sur `main`,
> marquée par le tag `v1.x-final`.

[![CI](https://github.com/claurence57/BabaChess/actions/workflows/ci.yml/badge.svg)](https://github.com/claurence57/BabaChess/actions/workflows/ci.yml)

**English: [README.md](README.md).** Guide bilingue *Construire un moteur d'échecs* : [docs/README-fr.md](docs/README-fr.md).

> **BabaChess est un fork d'[AdaChess](https://github.com/adachess/AdaChess).**
> Il est né du fork du projet AdaChess, puis de la conversion de la
> représentation de l'échiquier de **mailbox** en **bitboard**. Après de
> nombreuses optimisations, il est devenu un projet à part entière. BabaChess
> est désormais l'unique cible de développement ; le moteur **mailbox** d'origine
> d'AdaChess a été **supprimé** de ce dépôt.
>
> Voir `NOTICE.md` pour la provenance complète et les détails de licence.

BabaChess est un moteur d'échecs écrit en **Ada 2022**, utilisant une
représentation d'échiquier par **bitboards**. Il se compile avec `gprbuild` et
parle **UCI**.

> **Note sur le nom.** BabaChess n'a aucun lien avec les autres projets d'échecs
> au nom similaire : **BabChess** (un moteur UCI en C++) et **BabasChess** (le
> client graphique FICS). Ce projet est un moteur bitboard écrit en Ada, issu du
> fork d'AdaChess.

## Fonctionnalités

- Génération de coups par bitboards (attaques glissantes PEXT/BMI2, avec un
  repli logiciel PEXT portable pour les processeurs sans BMI2).
- Recherche à variation principale (PVS) avec fenêtres d'aspiration ; table de
  transposition ; ordonnancement des coups (hash, MVV-LVA, killers, history,
  contre-coup et historique de continuation sur 1 demi-coup) ; réductions de
  coups tardifs et élagage (null-move adaptatif, futility, razoring, LMP),
  extensions d'échec, élagage par distance de mat.
- Recherche de quiescence bornée avec évaluation statique des échanges (SEE) et
  élagage delta.
- Évaluation artisanale à interpolation (milieu de partie/finale).
- Multithreading **Lazy SMP** (table de transposition partagée, heuristiques par
  thread), jusqu'à 16 threads.
- Livre d'ouvertures **Polyglot** et tables de finales **Syzygy** (via une sonde
  Fathom intégrée).
- Gestion du temps souple/stricte avec prise en charge de `movestogo`.
- Suite d'autotests intégrale (331 vérifications, 344 avec assertions) ; le
  compteur réussite/échec produit un code de sortie non nul en cas d'échec :
  perft 1-5, Zobrist, coups empaquetés,
  validation FEN, recherche, répétition, SEE, clés Polyglot, durcissement du
  fichier de livre et analyse du protocole.

## Compilation

Nécessite **GNAT 13 ou plus récent** (Ada 2022) et **gprbuild**.

```bash
gprbuild -P babachess.gpr -XMode=release    # -> bin/babachess  (POPCNT/BMI2/PEXT)
gprbuild -P babachess.gpr -XMode=checked    # -> bin/babachess  (release + runtime checks)
gprbuild -P babachess.gpr -XMode=portable   # -> bin/babachess  (any x86-64)
gprbuild -P babachess.gpr -XMode=debug      # -> bin/babachess  (assertions + warnings)
```

- `release` compile avec `-mpopcnt -mbmi -mbmi2` et inline l'intrinsèque PEXT
  (`_pext_u64`) pour les attaques glissantes ; il **nécessite** un processeur
  avec BMI2/POPCNT.
- `checked` est aussi rapide que `release` (`-O3 -gnatN -flto`) mais **conserve
  les vérifications à l'exécution** (`-gnata`, pas de `-gnatp`) : les assertions,
  les contrôles d'indice et d'intervalle sont actifs. Il est environ 11 % plus
  lent, et c'est le mode à utiliser pour les **longues campagnes SPRT**
  (comportement défini plutôt que comportement indéfini silencieux).
- `portable` abandonne ces commutateurs et utilise le repli logiciel PEXT dans
  `bbchess-bits.c`, il tourne donc sur n'importe quel processeur x86-64 (~25 %
  plus lent).
- `debug` active les assertions Ada et tous les avertissements, et c'est le seul
  mode qui les porte.

`release` est le mode à distribuer ; `checked` est le mode avec lequel valider.

**ARM64 (AArch64) est pris en charge en natif et en croisé.** Sur un hôte
aarch64, `make` détecte la cible et passe `-XBABA_TARGET=aarch64`, ce qui retire
les commutateurs ISA x86 ; AArch64 n'a pas de PEXT, les attaques glissantes
passent donc par le repli logiciel (même chemin que `portable`, environ 25 % sous
le binaire x86-64 release). Depuis x86-64, `gprbuild --config=<cross>.cgpr -P
babachess.gpr -XMode=release -XBABA_TARGET=aarch64` produit un binaire aarch64 ;
voir `docs/10-build-arm64-fr.md` (anglais : `10-build-arm64-en.md`) pour les
paquets de la chaîne, l'étape `gprconfig` et la validation sous qemu.

**Branches.** `main` est la ligne publiée — depuis la 2.0.0 c'est le travail
2.x (Ada 2022, livre embarqué, support ARM64), et le tag `v2.0.0` y pointe.
`babachess-2.x` reste la branche de développement, fusionnée dans `main` à
chaque version. La ligne 1.x est retirée ; son dernier tag est `v1.6.1`.

Voir `src/doc/build-and-cpu-fr.md` pour les commutateurs de compilation exacts et
l'historique d'optimisation CPU.

## Tests

```bash
./bin/babachess --selftest    # 332 checks (345 with assertions): perft, Zobrist,
                              # SEE, Polyglot (+ book hardening, protocol)
./bin/babachess --bench 9     # 8 fixed positions at depth 9 -> nodes/time/knps
```

La **règle d'or** pour toute modification : `--selftest` doit rester vert (les
comptes de perft ne doivent pas changer) et l'évaluation doit rester symétrique.

## Téléchargements

Les archives de version sont nommées `babachess-<version>-<os>-x86_64-<build>`,
avec `os` = `linux` ou `windows` et `build` = `bmi2` (nécessite BMI2+POPCNT, soit
Intel Haswell 2013 / AMD Zen 2017 ou plus récent) ou `portable` (tout processeur
x86-64, PEXT logiciel, ~25 % plus lent). Choisir **une** :

| Votre processeur | Choisir |
|---|---|
| Intel/AMD moderne (BMI2 + POPCNT) | `…-bmi2` |
| x86-64 plus ancien, ou en cas de plantage pour instruction illégale | `…-portable` |
| AMD Zen 1 / Zen 2 (PEXT microcodé) | essayez les deux ; `portable` est souvent plus rapide |

Vérifiez l'intégrité par rapport au fichier `SHA256SUMS` publié. Chaque archive
contient le binaire, `LICENSE`, `NOTICE.md`, `src/fathom/LICENSE`, `README.md`,
`README-fr.md`, `RELEASE_NOTES_<version>.md` à la racine, et une copie du livre
d'ouverture à `books/book.bin`. Le livre est aussi publié seul sous le nom
`babachess-<version>-book.bin`, pour mettre à jour l'ouverture sans remplacer le
moteur — étant entendu que depuis la 2.0 le livre dont il a besoin est déjà
compilé dans le binaire.

> **Remarque.** Les étiquettes historiques `bb-1.0` / `bb-2.0` appartiennent à
> AdaChess-BB **avant** le fork et ne font pas partie de la numérotation de
> BabaChess ; BabaChess commence à `1.0.0`.

## Démarrage rapide avec une interface graphique

BabaChess est un moteur en ligne de commande UCI ; configurez-le comme moteur
externe dans une interface graphique compatible UCI.

- **Arena (Windows) :** `Engines → Install New Engine…`, choisir `babachess.exe`,
  puis **UCI**.
- **Cute Chess / cutechess-cli :** interface graphique : ajoutez un moteur
  (protocole UCI). Ligne de commande :
  `cutechess-cli -engine cmd=./babachess -engine cmd=<opponent> -each proto=uci tc=60+0.6 -games 2`
- **Lucas Chess (Windows) :** `Competition → Engines… → New engine`, protocole
  **UCI**.
- **WinBoard / XBoard :** XBoard sait piloter un moteur UCI (protocole **UCI**),
  par exemple `xboard -fcp ./babachess -fd . -scp ./babachess -sd . -tc 5 -inc 0.1 -fUCI`,
  mais le moteur ne parle plus le protocole XBoard natif.

Le moteur **trouve `books/book.bin` tout seul** (à côté de l'exécutable, un
répertoire au-dessus, `./books/`, `~/.babachess/book.bin`) ; remplacez-le par
`--book <file>` ou l'option UCI `BookFile`.

Vérification de bon fonctionnement :

```bash
printf 'uci\nquit\n' | ./babachess    # -> id name BabaChess <version> ... uciok
./bin/babachess --version             # -> BabaChess <version>
./bin/babachess --selftest            # -> 332 checks passed (345 in debug/checked)
```

## Utilisation du moteur

Configurez-le dans n'importe quelle interface graphique prenant en charge le
protocole UCI. Les options en ligne de commande incluent
`--threads N` (aussi `-TN` / `--thread=N`), `--book <file>`,
`--syzygy <dir>`, `--params <file>`, `--dump-params`, `--eval-fens <file>`,
`--bench [depth]`, `--perft <FEN> <depth>`, `--selftest` et `--version`.

Options UCI : `Hash` (taille de la table en MiB, 1 à 1024, allouée à
l'exécution et arrondie à la puissance de deux inférieure ; 64 par défaut),
`Clear Hash`, `Threads`, `Move Overhead` (millisecondes réservées à chaque coup
pour la latence GUI/OS, 10 par défaut), `OwnBook`, `BookFile`, `SyzygyPath`,
`Syzygy50MoveRule` (true : la règle des 50 coups est honorée par les sondes ;
false : ignorée, un cursed win redevient un gain — analyse/correspondance),
`Contempt` (valeur de la nulle, -100 à 100, 0 par défaut : 0 = nulle
objective), `MultiPV` (1 à 8 : les K meilleurs coups à la racine, chacun avec
son score exact et sa PV), `UCI_LimitStrength` et `UCI_Elo` (1200 à 2800 :
plafond de **nœuds** par coup, indépendant de la cadence — courbe monotone
mais **non calibrée**, c'est un réglage de force, pas une promesse de
classement).
`go ponder` est pris en charge : le moteur cherche la position prédite et
retient son `bestmove` jusqu'à `ponderhit` ou `stop`.

Au-delà du protocole de base, `go` accepte `searchmoves <coups...>` (restreint
la liste de coups à la racine ; un coup inconnu est signalé par
`info string`), `mate <n>` (arrêt dès qu'un mat en n coups est prouvé) et
`perft <n>` (comptes de feuilles par coup racine puis total, sans `bestmove`).
La commande non standard `d` affiche la position courante (échiquier, FEN,
droits de roque, clé de Zobrist) et `eval` décompose le score statique par
terme (matériau, mobilité, structure de pions, sûreté du roi, phase, ...). La
ligne `info` porte `depth`, `seldepth`, `multipv`, `score`, `nodes`, `nps`,
`hashfull`, `tbhits` et la `pv` ; `currmove`/`currmovenumber` apparaissent à
partir de la profondeur 8.

## Limitations connues

- **Le DTZ à la racine est optionnel.** Par défaut, la sonde Syzygy est WDL
  uniquement, le moteur sait donc qu'une position est gagnée mais pas la
  distance jusqu'à zéro ; dans la zone des 50 coups, il peut prendre un chemin
  plus long et manquer des gains qu'un moteur conscient du DTZ convertirait.
  Depuis 1.2.0, une sonde DTZ à la racine existe derrière `S_SYZYGY_ROOT 1`
  (`--params`), désactivée par défaut (voir `DEVELOPMENT.md` §78).
- **Les compilations ARM64 passent par le repli logiciel de PEXT** (~25 % plus
  lent que le binaire x86-64 release) ; la validation n'a eu lieu que sous
  `qemu-user` — lancez `--selftest` et une campagne SMP sur du matériel ARM64
  réel avant de distribuer des binaires ARM64. (La TT lock-free est portable :
  le couple `Data`/`Key_Xor` s'auto-vérifie, voir
  `docs/10-build-arm64-fr.md` §10.4.)
- **La compilation `release` nécessite BMI2/POPCNT** ; utilisez `portable` sinon.
  PEXT est microcodé et lent sur **AMD Zen 1/Zen 2**, où `portable` est souvent
  plus rapide.
- **Le passage à l'échelle de Lazy SMP plafonne autour de 8 threads** ; des
  auxiliaires supplémentaires au-delà n'apportent que peu de force.
- **Évaluation artisanale, pas de NNUE.** La sécurité du roi est un **point
  faible connu** (les tentatives d'amélioration se sont révélées négatives,
  `DEVELOPMENT.md` §17).
- **Le limiteur de force n'est pas calibré** (`UCI_LimitStrength`/`UCI_Elo`,
  1200 à 2800). Il plafonne les **nœuds par coup** (indépendamment de la
  cadence, comme dit plus haut) : le réglage est monotone entre ses bornes mais
  ne correspond pas à un Elo mesuré — la même valeur joue plus fort sur une
  machine rapide, et plus faible dès que l'horloge coupe la recherche avant le
  plafond. Pour un adversaire classé, ajoutez un handicap de temps ou moins de
  `Threads`.

## Licence

**GPL-3.0-or-later** (voir `LICENSE`), hérité d'AdaChess.

Exception : les composants **C** réutilisés de Fathom (`src/fathom/`, la sonde de
tables de finales Syzygy et son `stdendian.h` intégré) sont sous licence **MIT**,
voir `src/fathom/LICENSE`. Détails dans `NOTICE.md`.

Le **livre d'ouverture embarqué est un travail du projet** — c'est le moteur qui
le produit, il ne contient donc aucune donnée tierce — et il est distribué sous
la même **GPL-3.0-or-later** : pas de conditions séparées, aucune attribution
au-delà de `NOTICE.md`, rien de plus à respecter pour un redistributeur.

## Crédits

- BabaChess est un fork d'**AdaChess** par le projet AdaChess
  (https://github.com/adachess/AdaChess).
- La sonde de tables de finales Syzygy utilise la bibliothèque **Fathom**
  intégrée (MIT).
- Le développement a été assisté par IA ; voir `DEVELOPMENT.md` et
  `CHANGELOG.md`.

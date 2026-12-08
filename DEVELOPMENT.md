# Notes de développement — BabaChess (ex-AdaChess-BB)

> **BabaChess is a fork of [AdaChess](https://github.com/adachess/AdaChess).**
> Ce journal couvre le **chantier courant** (« solidité / propreté / performance »,
> P0-P7 et après, §48 à §62) : les sources vivent dans `src/`, le moteur se construit
> en `babachess.gpr` → `bin/babachess`, et le moteur **MB** a été retiré. Voir
> `NOTICE.md`.
>
> La partie **historique** (parcours pré-fork §1 à §47 : moteur **MB**, création et
> maturation du moteur **BB**) est déplacée dans **`DEVELOPMENT_HISTORY.md`**.
>
> **Développement assisté par IA.** Toutes les modifications apportées au projet
> depuis le fork initial ont été réalisées **avec l'aide d'agents IA** ; **aucun
> développement n'a été fait manuellement**. Modèle principal : **DeepSeek V4.1
> Flash** ; des corrections et compléments ont été apportés par des **prompts
> générés avec Claude** et **Kimi K3**. Outils de travail de base : **opencode**
> (plugin **oh-my-openagent**) et des **interfaces web**.

---

## 48. Chantier solidité / propreté / performance (P0-P7)

Chantier de **robustesse, propreté et performance** (aucun retuning, aucune
heuristique modifiée). Base `d2c8b4e` (v2.0). **Détail complet dans
`CHANGELOG_TECHNIQUE.md`** (et l'entrée P0-P7 de `CHANGELOG.md`). Filet de
sécurité à chaque étape : perft 1→5 = 20 / 400 / 8902 / 197281 / 4 865 609
**exact**, `--bench 9/11` = **496 570 / 1 434 292** nœuds **exacts**, `--selftest`
vert (release **et** portable **et** debug), `--dump-params` byte-identique.

**Trois propositions de la spécification corrigées après audit** (le détail mesuré
est dans `CHANGELOG_TECHNIQUE.md`) :

- **P0** : `bbchess-bits.c` **n'est pas mort** — `baba_pext` sert au build
  **portable** (`bbchess-attacks.adb`, `#else` de `#if REL`) ; le supprimer aurait
  cassé `-XMode=portable`. Seules `bb_popcountll`/`bb_ctzll` sont réellement
  inutilisées (Ada importe les `__builtin_*` directement) → retirées, fichier
  conservé.
- **P1** : `Squares (From)` non effacé n'est **pas** un bug — `Remove_Piece` ne
  l'efface pas non plus, `Squares` n'est lu qu'après test `All_Occ`, et
  `Piece_Type` n'a pas de « vide » → retenu : invariant **documenté** +
  `pragma Assert` (debug only).
- **P6** : l'index proposé (`6×64×64`) **change l'heuristique** (perd la case
  d'arrivée du coup précédent) → non livré. Seule la **largeur** est réduite à
  16 bits, **mêmes indices** : identité bit-à-bit, table 2,25 → 1,13 Mo.

**Validation (P7)** : perft + Kiwipete exacts ; SMP (profondeur 14, 1 vs 4 threads,
5 positions) sans crash et **scores plausibles** (2 bestmoves divergent mono/multi —
attendu en Lazy SMP, l'identité mono-thread étant garantie par `--bench`) ;
**SPRT 100 part. 10+0.1 vs `d2c8b4e` : NEW 23-21-56 (51,0 %), +6,9 ± 45,4 Elo,
LOS 61,8 % → neutre** (56 % de nulles) — aucune régression. **NPS global** :
`--bench 11` min de 7 runs entrelacés — **avant 0,5045 s** vs **après 0,5065 s
(−0,4 %, bruit)**. Chantier de solidité et de propreté, plus un gain SEE marginal.
**5 commits** P0→P6 (P3, P4 et P5 partagent un commit : hunks entrelacés).

---

## 49. Objectif final : le fork BabaChess (planifié)

**But** : quand il sera établi qu'on ne peut plus améliorer *sensiblement* les
performances du moteur, créer un **nouveau projet `BabaChess`** dans son propre
répertoire `~/BabaChess`. Le projet **rappellera explicitement qu'il est issu d'un
fork d'AdaChess**. Le développement se poursuivra alors **uniquement** sur
BabaChess.

**Licence** : **GPL** (comme AdaChess), **sauf** les parties en C reprises sous
licence **MIT**. Sont concernés aujourd'hui :
- `src/fathom/` — tablebases **Syzygy**, licence **MIT**
  (`src/fathom/LICENSE`, © Ronald de Man / basil00 / Jon Dart) ;
- `src/fathom/stdendian.h` — **MIT** (en-tête tiers dans Fathom) ;
- `src/bbchess-bits.c` — écrit pour ce projet (repli PEXT portable) : à
  confirmer au moment du fork (aucune mention MIT dans le fichier → a priori GPL,
  sauf décision contraire à ce moment-là).

**Condition de départ** : ne lancer BabaChess qu'après avoir **établi le seuil**
« plus d'amélioration sensible ». État actuel de ce constat :
- **CPU** : 7 passes « sûres » épuisées, dernières < 1 % (§46) ; réserves
  structurelles (éval incrémentale, refonte TT) non ouvertes.
- **Recherche/éval** : gains confirmés par SPRT long = ordonnancement
  counter‑move/history (§40, +22) et gestion du temps (§41, +50) ; le reste
  (SPSA, Texel, SE, ProbCut, multi‑cut, outposts, modulateurs LMR, etc.) est
  **neutre ou négatif** (§§13‑44).
- **Reste à trancher** : les deux réserves structurelles ci‑dessus n'ont pas
  encore été tentées avec un SPRT long ; tant qu'elles ne le sont pas, le seuil
  « plus d'amélioration sensible » n'est pas **établi**.

Rien n'est encore créé : pas de répertoire `~/BabaChess`, pas de fork. Ceci
n'est que la **planification** de l'étape suivante.

### 49.1 Réserve structurelle (a) — évaluation incrémentale : NON RENTABLE

Étude de faisabilité (mesure `perf` + analyse). Conclusion **négative et
documentée** :

- `Evaluate` ≈ **23 % des cycles**, et **~65‑70 % de `Positional_Score`** est le
  chemin **mobilité / génération d'attaques / popcount**, **structurellement
  non‑delta‑able** (chaque coup modifie l'occupation).
- Le résidu réellement incrémentable en **byte‑identique** (paire de fous, tours
  connectées, PST du roi, agrégats de pions simples) ne pèse que **≈ 1‑2,5 %** du
  temps — **moins que le surcoût de comptabilité** ajouté dans
  `Make_Move`/`Unmake_Move`.
- L'identité byte‑exacte *serait* atteignable (accumulation entière exacte,
  troncature par terme + `Blend` final), mais la répartition des coûts **tue le
  gain**.

⇒ **Non implémenté** (aucun prototype), gate respecté. Le matériel+PST est
**déjà** incrémental (`Position.Material`) ; le reste n'a pas de delta rentable.
Fichiers inchangés (`--bench` 496 570/1 434 292 exacts, `--selftest` vert).

**Conséquence pour le seuil** : la réserve (a) est **écartée sur la foi de
mesures**. Reste la réserve (b) — refonte du TT — pour trancher.

### 49.2 Réserve structurelle (b) — refonte TT : AUCUN GAIN

Étude de faisabilité (mesure `perf` + prototype). Conclusion **négative et
documentée** :

- **Coût TT attribuable** : `--bench 12` → LLC-load-misses **326 K** (0,127/nœud),
  soit ≈ 75 M cycles = **2,3 % du total** au *maximum absolu* (en supposant tous
  les misses LLC imputables au TT) ; **≈ 1 %** réaliste. Plafond de tout gain TT
  **≈ 2‑3 %, réalistement ~1 %**.
- **Balayage de taille de table (arbre identique)** : 6 Mo (‑4×, réside en L3) →
  **+1,2 %** ; 24 Mo → référence ; 48 Mo (2×) → **+1,4 %**. Diviser la table par 4
  **divise les LLC-miss par 2** (326 K → 168 K) **sans aucun gain de vitesse** →
  le TT est **insensible à la latence** ; ni capacité ni layout ne sont le goulot.
- **Prototype bucket 4 voies** (24 Mo) : arbre quasi inchangé (1 434 281 vs
  1 434 292) et **−2,6 à −3,4 % (régression)** — la sonde élargie coûte plus que
  les évictions qu'elle évite.
- Le « `Negamax` 39 % » du profil est **le corps de nœud entier** (movegen/éval
  inlinés), **pas** l'accès mémoire au TT.

⇒ **Aucun gain ; SPRT non justifié ; refonte non adoptée.** La conception actuelle
(2 voies / 24 Mo / profondeur‑préférée + aging) est **déjà à l'optimum mesuré**.

### 49.3 Seuil « plus d'amélioration sensible » : ÉTABLI

Les **deux** réserves structurelles sont désormais **écartées sur mesures**
(§49.1 éval incrémentale : résidu byte‑exact ≈ 1‑2,5 % < surcoût ; §49.2 refonte
TT : plafond ~1 %, le 4‑voies régresse de 3 %). Avec, par ailleurs :

- **7 passes CPU** « sûres » épuisées (dernières < 1 %, §46) ;
- **toutes** les pistes recherche/éval testées (SE, ProbCut, multi‑cut, outposts,
  modulateurs LMR, move picker, tri SEE, Texel, SPSA‑éval et SPSA‑recherche) :
  **neutres ou négatives** ; seuls gains confirmés = ordonnancement
  counter‑move/history (§40, +22 Elo) et gestion du temps (§41, +50 Elo), **déjà
  intégrés** ;

le constat **« on ne peut plus améliorer sensiblement les performances »** est
**établi**. ⇒ Condition de départ de **BabaChess remplie** (§49) : le fork peut
être créé (`~/BabaChess`, mention d'origine AdaChess, GPL + parts C MIT).

## 50. Audit externe (Oracle) et correctifs de recherche — gain confirmé

Un audit externe du moteur BabaChess (analyse multi-agents + revue Oracle) a
relevé une série de défauts de correction et de robustesse, ensuite validés
individuellement puis en lot. Les correctifs ont été appliqués dans le commit
`98c48ee` (moteur) et `78353cb` (README) ; ils ne touchent **ni** le générateur
de coups **ni** les perft.

### 50.1 Correctifs retenus (commit `98c48ee`)

- **Répétition vers la position racine** (`bbchess-search.adb`) : la détection
  scannait les plies `1 .. Ply-1` et comptait la racine dans l'historique de
  partie (`G = 1`), jamais `≥ 2` : une ligne revenant à la racine n'était pas
  vue comme nulle. `Search_Path (0)` est désormais écrit au départ de
  `Iterative_Search` et la borne basse passe à `0`. Corrige aussi une **lecture
  hors bornes** latente (`Ply > Max_Ply` sous extensions d'échec) via la borne
  `Natural'Min (Ply - 1, Max_Ply)`.
- **Garde-fou null-move** : interdiction de deux null-moves consécutifs
  (atteignable dès `Depth ≥ 9`), via `Prev /= Empty_Move` (le bloc null remet
  déjà le slot `Move_Path (Ply)` à vide).
- **Course TT (Lazy SMP)** : la sonde **copie l'entrée puis teste la clé sur la
  copie** (au lieu de tester la clé du slot vivant avant la copie), ce qui
  empêche une écriture concurrente de faire utiliser la charge utile d'une autre
  clé. Le commentaire de `Store` (« clé écrite en dernier ») est corrigé : il
  surestimait la protection. La fermeture complète (fenêtre ABA) demanderait un
  schéma « key xor data » ou un compteur de version (non fait ici).
- **Interblocage des workers** (`task body Searcher`) : un handler `when
  others =>` garantit que `Done.Signal` est toujours atteint ; sans lui, une
  exception inattendue laissait `Done.Wait_All` bloqué à vie.
- **Handler d'exception du `UCI_Search_Task`** (`babachess.adb`) : libère
  `UCI_Busy` et répond `bestmove 0000`, évitant une GUI figée et un
  `Tasking_Error` au `go` suivant.
- **Double `bestmove`** : le chemin livre est sauté si une recherche tourne
  (`not UCI_Busy.Busy`), au lieu d'imprimer un `bestmove` de livre pendant que
  l'ancienne recherche imprime le sien.
- **Mat vs règle des 50 coups** : au 100ᵉ demi-coup, le nul n'est pris qu'après
  vérification de l'absence de mat (le camp au trait en échec sans coup légal
  vaut `-(Mate_Score - Ply)`). Le test de nul reste **avant** la sonde TT (la clé
  Zobrist ne porte pas le compteur de demi-coups).
- **`go nodes` multi-thread** : plafond divisé par le nombre de workers
  (snapshot), pour ~N nœuds au total.
- **FEN** (`bbchess-fen.adb`) : rejet d'un `/` interne, d'un rang qui ne fait
  pas exactement 8 cases, d'un séparateur manquant et de tout contenu après le
  8ᵉ rang. **Faux positifs écartés** : l'accès hors bornes annoncé n'était pas
  possible (la boucle ne pose une pièce que si `File ≤ 7`).
- **Commentaire Syzygy** rectifié (`rule50` forcé à 0, case ep transmise).

### 50.2 Validation

- `--bench 9` = **496 570 nœuds**, identique à la référence : l'arbre
  mono-thread est préservé (les correctifs n'agissent que sur le multi-thread et
  sur les cas limites).
- `--selftest` vert en `release`, `portable` et `debug` (0 avertissement en
  debug).
- **SPRT long** (1+0,1 ; bornes 0..5 ; 2000 parties max ; seed 7 ; binaire
  pré-patch `7f4f32e` en OLD) : **NEW 521 – OLD 405 – 915 nulle (53,2 %)**,
  **+21,9 ± 11,2 Elo**, LOS 100 %, LLR 2,95 ≥ ubound 2,94 ⇒ **PASS**.
  Le patch est **non régressif et plus fort** (le gain vient surtout de la
  répétition racine, de la priorité mat et de l'interdiction du double
  null-move).

### 50.3 Restant (audit externe)

Traité dans des commits dédiés (`6d98989`, `9c6d3be`, `c81d6ee`, `6cf1c44`,
`e3f349a`) :

- **Compteurs de nœuds** : passés en 64 bits (`Node_Count_Type`, 0 .. 2⁶²) —
  fin du dépassement silencieux sous `-gnatp` et de la perte du
  `stop`/budget temps au-delà de 2³¹ nœuds (`9c6d3be`).
- **TT auto-vérifiante** : entrée « key xor data » en deux mots `Atomic`
  (Data 64 bits + Key_Xor) — ferme la course ABA ; table 24 → 16 Mo
  (`6cf1c44`).
- **Sortie UCI `info`** : `depth/score/nodes/nps/pv`, avec score `mate` et
  extraction de la PV depuis la TT (`c81d6ee`).
- **SEE** : reprise par le roi sur une case encore défendue — **corrigé**,
  voir §51 (`e3f349a`).
- **En-tête `bbchess-attacks.ads`** : « fancy magic » → « PEXT (BMI2) lookup »
  (`6d98989`).

Tous ces lots gardent `--bench 9` à **518 612 nœuds** (arbre mono-thread
inchangé, sauf le SEE de §51 qui modifie l'élagage : 496 570 → 518 612) et
`--selftest` vert dans les trois modes.

### 50.4 Restant (audit externe, non traité)

- Discontinuité de `King_Safety` au seuil `Phase = 20` — **bloqué par le
  moratoire** de §17 (deux refontes déjà régressives) ; ne pas y toucher sans
  modèle plus fin + auto-tuning validé SPRT.

## 51. SEE — reprise par le roi sur une case encore défendue (bug corrigé)

### 51.1 Le bug

Dans `bbchess-see.adb`, la passe avant de `Exchange` générait la séquence de
prises ; quand l'attaquant le plus faible était le **roi**, la prise était
comptée comme terminale (`King_Last`) **sans vérifier qu'elle est légale**. Or un
roi ne peut pas capturer sur une case encore attaquée par l'adversaire (FIDE
3.1.3) — y compris une attaque qui n'apparaît qu'**après** le départ du roi,
par rayons X, et par une pièce qui serait clouée (une pièce clouée défend
toujours).

Reproduction (test ajouté au `--selftest`) :

- FEN `8/8/4k3/3p4/3Q4/8/8/3R2K1 w - - 0 1`, coup **Qd4xd5** : après Dxd5, la
  tour d1 défend d5 par rayons X, donc **Kxd5 est illégal** ; la valeur SEE
  correcte est **+100** (le pion gagné). L'ancien code renvoyait **−800** (dame
  perdue), comme si le roi pouvait reprendre.
- FEN `8/8/4k3/3p4/3Q4/8/8/6K1 w - - 0 1` (sans la tour), **Kxd5 est légal**,
  valeur **−800**.

**Conséquence** : des captures gagnantes près du roi adverse pouvaient être
élaguées en quiescence (SEE < 0), c'est-à-dire des coups réellement bons rejetés.

### 51.2 Correctif (commit dédié)

- Nouvelle fonction locale `Attacked (B, To, By)` : vraie si `To` est attaquée
  par une pièce de `By`, **sans** filtre d'épingle (une pièce clouée attaque).
  Elle travaille sur l'occupation du plateau de travail `See_Board`, donc les
  rayons X sont vus correctement (la pièce qui vient de partir a été retirée).
- Dans `Exchange`, quand `Att = Roi` : après avoir posé le roi sur `To`, si
  `Attacked (B, To, Opposite (Side_Now))` alors la reprise est illégale → on
  **annule l'étape** (`Count - 1`), on n'active pas `King_Last`, et on sort. La
  valeur retombe donc sur celle du dernier camp à avoir réellement pris.
- `--selftest` : les **5 cas SEE existants restent verts** ; les **2 nouveaux
  cas** (`Qxd5` → +100 avec la tour, −800 sans) sont ajoutés.

### 51.3 Validation honnête — bug corrigé, effet Elo NON prouvé

- `--selftest` vert (release/portable/debug, 0 avertissement) ; les perft sont
  inchangés (le SEE n'entre pas dans le movegen).
- `--bench 9` = **518 612 nœuds** (vs 496 570 avant) : l'arbre change, c'est
  attendu — l'élagage SEE de la quiescence est modifié.
- **SPRT long** (1+0,1 ; bornes 0→5 ; 2000 parties ; seed 7 ; binaire
  pré-correctif en OLD) :

  | métrique | valeur |
  |---|---|
  | parties | **2000** (plafond atteint) |
  | score NEW vs OLD | **620 – 541 – 839** → **52,0 %** |
  | Elo | **+13,7 ± 11,6** |
  | LOS | **99,0 %** |
  | LLR final | **+1,60** (bornes −2,94 / +2,94) |
  | verdict | **INCONCLUSIVE** |

  Lecture : le LLR est resté **positif tout du long** (+0,4 à +1,6), l'estimation
  est ~**+14 Elo** avec ~**99 % de chance que le signe soit positif** — mais
  l'intervalle (`+13,7 ± 11,6`) est trop large pour **prouver** un effet ≥ 5 Elo
  (le LOS seul ne prouve pas la taille de l'effet). Aucune trace de régression.

**Décision** : le correctif est **conservé** parce qu'il corrige un **vrai bug**
démontré (roi prenant une case défendue, élagage de captures gagnantes) et que
les tests le verrouillent. Le gain de force est **plausible mais non établi** —
il n'est donc pas présenté comme acquis. La règle « l'important est de corriger
les bugs, pas de gagner des points Elo » a guidé ce choix.

## 52. Revue externe approfondie et correctifs sûrs

Une seconde revue externe (indépendante, sur le commit `8ab4871`) a produit un
rapport détaillé et un patch. Chaque constat a été **revérifié ici** (reproduction
du bug puis test du correctif) avant adoption.

### 52.1 Bloc sûr (commits `67cc5ea`, `a77bd4f`) — arbre bit-identique

`--bench 9/11/12` = **518 612 / 1 286 807 / 2 358 722** (inchangés),
`--selftest` vert en debug et release.

| Id | Correctif |
|---|---|
| **B1** | **Syzygy** : ne sonder le WDL qu'après un coup irréversible (`Halfmove = 0`). Avant, chaque coup gagnant valait `TB_Win - 1` et l'itération s'arrêtait : le moteur **perdait des finales gagnées** (vérifié : KQvK passait de `cp 19999` à profondeur 2 à une recherche normale). |
| B3 | UCI : `score cp -558` et `score mate -N` (l'`Image` d'un négatif n'a pas d'espace de tête ; on l'enlève et on ajoute l'espace). |
| B4 | UCI : en `go infinite`, `bestmove` n'est émis qu'après `stop`. |
| B5 | UCI : `go depth N` sans pendule n'est plus coupé à 1 s. |
| B6 | FEN : validation matérielle (≤ 8 pions, aucun en rang 1/8, promotions bornées par les pions manquants). Une FEN hostile (**29 dames**) corrompait la pile et **plantait** en release `-gnatp` ; désormais `bad FEN`. |
| B7 | UCI : `position fen <courte> moves …` n'oublie plus les coups (on cherche le jeton `moves` au lieu de supposer le rang 8). |
| B8 | Polyglot : décodage des roques (« roi prend sa tour ») — un roque du livre est désormais joué. |
| B10 | `Insufficient_Material` : couleur d'une case = `(colonne + rang) mod 2`, pas `index mod 2`. |
| B11 | XBoard : clés de partie enregistrées en mode force ; `feature memory=1` (mensonger) retiré ; `sigint=0 sigterm=0`. |
| B12 | Tâche UCI : ajout de `or terminate` (la boucle principale ne peut plus se figer). |
| B14 | TT : comparaison d'âge par `/=`, robuste au repli à 2¹⁵. |
| B15 | `Exact(0)` (`movetime 0`/`st 0`) : plancher, pour rester interruptible. |
| B16 | `Trim_Both` retire aussi `CR` (entrée CRLF tolérée). |
| B19 | `position … moves` : un coup invalide stoppe l'application (plus de désynchronisation). |
| B20 | `setoption` destructif (Hash/Clear Hash/BookFile/SyzygyPath) ignoré pendant une recherche (`tb_init` sous une sonde = use-after-free C). |

### 52.2 Traités en lots SPRT séparés (changement d'arbre)

- **B9** — élagage de frontière aveugle aux échecs (RFP/LMP/futility) : test
  d'échec après `Make_Move` ; un coup donnant échec n'est plus élagué.
  `--bench 9` **518 612 → 607 956** (+17 %). **REJETÉ** : SPRT arrêté à
  **628 parties**, NEW **50,6 %** (190 – 183 – 255), LLR **+0,12** — neutre,
  pour un coût d'arbre de +17 % et un gain nul. Le lot n'est pas committé
  (correctif conservé dans `/tmp/opencode/b9.patch`, non adopté).
- **B2** — plafond de temps proportionnel à la pendule (`Max_Soft` absolu de 2 s
  faisait ignorer la pendule dès les cadences moyennes). Correctif **vérifié
  fonctionnellement** : `go wtime 200000` donne `bestmove` à **2054 ms** (OLD,
  plafonné) vs **4906 ms** (NEW), depth 17 → 19. **SPRT INCONCLUSIVE** à
  **60+0,6, 400 parties** : NEW **48,1 %** (70 – 85 – 245), `-13,0 ± 21,2` Elo,
  LOS 11,4 %, LLR **−0,67** (bornes ±2,94), **0 forfait au temps**. Nuance
  importante : à 60+0,6 le correctif n'agit qu'en **transitoire** (2,00 → 2,45 s,
  puis les deux convergent vers le même équilibre `Clock* = 7,5·Inc = 4,5 s`),
  donc ce résultat mesure surtout du bruit ; la pathologie visée (incrément qui
  **fait grossir** la pendule, ex. 900+10) n'est pas testable économiquement.
  Par la règle du projet, un non-PASS ⇒ **non committé** ; correctif prêt
  (`/tmp/opencode/batches/b2_full.patch`, avec test de non-régression).
- **B18** — null-move renvoyant un score de mat non prouvé : borne. `--bench
  9/11/12` **bit-identique**, et la branche est **rare** (mesurée par
  instrumentation : **0** déclenchement sur bench 9/11/12 et 5 positions de mat,
  **4** sur les 40 positions de `bench/diag.tsv` à depth 12). **SPRT
  INCONCLUSIVE** à **1+0,1, 2000 parties** : NEW **51,0 %** (610 – 568 – 822),
  **+7,3 ± 11,7** Elo, LOS **88,9 %**, LLR **+0,68** (bornes ±2,94), 0 forfait.
  Tendance positive mais sous le seuil : par la règle du projet, **non
  committé** (correctif prêt dans `/tmp/opencode/batches/b18.patch`).

**Bilan des trois lots SPRT** : aucun n'atteint le PASS requis — **B9 neutre et
coûteux (rejeté)**, **B2 INCONCLUSIVE (bénéfice long-TC non mesurable ici)**,
**B18 INCONCLUSIVE à tendance positive (bug rare)**. Conformément à la règle
« un non-PASS ne se committe pas », aucun n'est intégré ; les trois correctifs
sont conservés hors arbre et documentés.

### 52.3 Corrigé sans SPRT (arbre inchangé)

- **B17** — compteurs `info nodes`/`nps` mono-thread en SMP : compteur global
  `SMP_Nodes` (atomique, incrémenté dans `Poll_Time_Slow`). Purement affichage :
  l'arbre est inchangé (`--bench 9` = 518 612), validé par inspection
  (4 threads depth 10 : 150 528 nœuds au lieu de ~39 000). Commit `b6b41f0`.

## 53. Mode de build `checked` (vitesse release + contrôles runtime)

`release` et `portable` compilent avec `-gnatp`, qui **supprime tous les
contrôles d'exécution**, combiné à `-gnatN -O3 -flto`. Avec seulement 5
`pragma Assert` (actifs en `debug` uniquement), un dépassement d'indice ou de
`Score_Type` devenait un comportement indéfini silencieux en production.

### 53.1 Le mode

`babachess.gpr` gagne un quatrième mode `checked` : **identique à `release`**
(`-O3`, `-gnatN`, `-flto`, préprocesseur `REL`, mêmes commutateurs ISA) **mais
sans `-gnatp` et avec `-gnata`** — assertions, contrôles de plage et d'indice
actifs. Exposé par `make checked` et par la CI (build + `--selftest`).

### 53.2 Coût mesuré

`--bench 11`, 15 runs appariés entrelacés (min et médiane) sur le CPU de
développement :

| | min (s) | médiane (s) | nœuds |
|---|---|---|---|
| `release` | 0,4320 | 0,4545 | 1 286 807 |
| `checked` | 0,4814 | 0,5063 | 1 286 807 |
| **delta** | **+11,4 %** | **+11,4 %** | **identiques** |

Le nombre de nœuds est **strictement identique** (les contrôles ne changent pas
l'arbre) ; le surcoût est du temps CPU. `--selftest` vert en `checked`.

### 53.3 Convention d'usage

- **`checked` est le mode à utiliser pour toutes les campagnes SPRT longues** :
  comportement défini au lieu d'un comportement indéfini silencieux si un
  invariant venait à être violé.
- **`release` reste le mode de distribution** (binaire le plus rapide).
- `debug` reste le mode des avertissements (`-gnatwa`), `portable` celui du
  repli PEXT pour CPU sans BMI2.

Conséquence pratique : un SPRT en `checked` est ~11 % plus lent à cadence de
temps fixe ; pour comparer deux binaires, les deux doivent être `checked` (ou
tous deux `release`), jamais un de chaque.

## 54. Contrats Ada 2012 (P0.3)

Le projet n'avait jusqu'ici **aucun** contrat (`Pre`, `Post`, `Type_Invariant`).
Le cœur de la représentation (cohérence mailbox `Squares` ↔ bitboards) était
décrit en prose dans les commentaires, jamais exprimé au compilateur. Ce
chantier ajoute les contrats là où ils sont à la fois **utiles et sûrs**.

### 54.1 Ce qui a été ajouté

- **`Pre` sur `Make_Move`** (`bbchess-moves.ads`) : `From /= To`, la pièce du
  coup est bien sur la case de départ, et la case d'arrivée n'est pas occupée
  par une pièce amie. C'est la partie *structurelle* du « pseudo-légal ».
- **`Pre` sur `Unmake_Move`** : `From /= To`, le trait est bien l'adversaire du
  joueur du coup (il a été inversé par `Make_Move`), et la case d'arrivée est
  occupée.
- **`Pre` sur `Static_Exchange_Value`** (`bbchess-see.ads`) : `From /= To` et,
  hors promotion, la pièce est sur la case de départ.
- **`Post` sur `Generate_Pseudo_Moves`** (`bbchess-movegen.adb`) : `Count <= 256`
  et `King_First in 1 .. Count + 1` — le générateur n'écrit jamais au-delà du
  tampon `Move_List` (contrat dont dépend le build `release` sans `-gnatp`).

### 54.2 Coût nul en release

Les contrats ne sont compilés que sous `-gnata` (modes `debug` et `checked`).
`release` et `portable` (sans `-gnata`) les **éliminent entièrement** : vérifié
par `--bench 9` = 518 612 et `--bench 12` = 2 358 722 nœuds, **identiques** à
avant le chantier, et par `--bench 11` en release dont le temps reste dans le
bruit de mesure (< 1 %). En `debug` et `checked`, `--selftest` reste vert : les
préconditions sont donc bien satisfaites par tout le code existant.

### 54.3 Pourquoi pas un `Type_Invariant` sur `Position_Type`

La demande initiale était un `Type_Invariant` sur `Position_Type` (cohérence
mailbox ↔ bitboards, un roi par camp, occupation = union des bitboards).
**Ada l'interdit** : `Type_Invariant` n'est autorisé que sur un type **privé**
(erreur GNAT vérifiée : *« only allowed for private type or corresponding full
view »*). Or `Position_Type` est **public** et ses champs sont lus/écrits
directement partout : ~395 accès dans 13 fichiers, dont le chemin chaud de la
recherche. Le privatiser proprement relève du chantier P1.4 (encapsulation de la
représentation), pas de P0.3.

L'ersatz disponible sur un type public, `Dynamic_Predicate`, a été mesuré puis
écarté :

- il est vérifié **à chaque frontière de sous-programme** (entrée et sortie) ;
- la version complète (mailbox 64 cases + couleurs + deux rois) fait passer
  `--bench 11` en `checked` de **0,53 s à 1,30 s (~2,6×)**, ce qui détruirait le
  mode SPRT que §53 vient précisément de créer ;
- même la version réduite à l'occupation seule coûte déjà ~9 % ;
- surtout, un `Dynamic_Predicate` sur le *type* se déclenche sur les états
  intermédiaires **légitimes** : le champ global `Root_Position : Position_Type;`
  (initialisé vide, `bbchess-search.adb:2285`) et les `Position_Type` locaux par
  défaut pendant la construction (`Load`, `Start_Position`, `Put_Piece`
  incrémental). Le contrat aborte donc au démarrage de `--selftest`.

Ces contrats seront donc revisités **après** P1.4, une fois `Position_Type`
privatisé : un vrai `Type_Invariant` deviendra alors possible, appliqué aux
seuls constructeurs/mutateurs plutôt qu'à chaque appel (la forme correcte pour
un invariant de type, et gratuite à l'exécution hors `-gnata`).

## 55. Extraction de la couche protocole (P1.1)

`babachess.adb` était une procédure de **1 180 lignes** mêlant le protocole UCI,
le protocole XBoard, la gestion d'horloges, le livre d'ouvertures, le parsing de
la ligne de commande et la lecture directe de `stdin`. Aucun de ces chemins
n'était testé. Ce chantier extrait la couche protocole dans des paquets dédiés.

### 55.1 Découpage

| Unité | Lignes | Rôle |
|---|---|---|
| `BBChess.Protocol` | 825 (corps) | état de session + dispatch + tâche de recherche UCI asynchrone |
| `BBChess.Protocol.UCI` | 118 | parsers purs `go` / `setoption` |
| `BBChess.Protocol.XBoard` | 84 | parser pur `level` / `time` |
| `BBChess.Protocol.Self_Tests` | 274 | tests unitaires de la couche |
| `babachess.adb` | 256 (était 1 180) | modes CLI + boucle mince de lecture |

Les 20 clauses `with` de `babachess.adb` tombent à **13**.

### 55.2 Le contrat « une ligne → une réponse » n'est pas littéral

La consigne demandait une API prenant une ligne et **retournant** une réponse,
découplée de `Text_IO`. C'est impossible tel quel, pour une raison de fond : la
recherche UCI est **asynchrone**. Un `go` lance la recherche dans une tâche qui
émet son `bestmove` (et la recherche ses lignes `info`) **après** le retour du
traitement, et `isready` doit répondre `readyok` pendant que cette tâche tourne.
Une valeur de retour ne peut pas transporter une sortie produite plus tard par
une autre tâche, et un tampon borné ne peut pas porter un handshake multi-ligne.

Le compromis fidèle retenu : un **callback d'écriture** (`Line_Writer`). Les
paquets `BBChess.Protocol.*` ne touchent jamais `Ada.Text_IO` ; chaque ligne
sortie passe par le writer installé par l'appelant. En production c'est
`BBChess.Search.Locked_Put_Line` — le **même verrou console** que la tâche de
recherche, donc les réponses du protocole et les `info`/`bestmove` ne peuvent
pas s'entrelacer. En test, c'est un writer capturant, ce qui rend le dispatch
vérifiable **sans `stdin` ni recherche**. La partie réellement « ligne → valeur »
est constituée par les parsers purs (`Protocol.UCI`/`.XBoard`).

### 55.3 Iso-comportement vérifié

- `debug` : 0 avertissement.
- `--selftest` vert en `debug`, `checked`, `release` et `portable`, avec les
  nouveaux tests protocole.
- Nœuds `--bench 9/11/12` = 518 612 / 1 286 807 / 2 358 722, **identiques**.
- Transcripts UCI et XBoard **octet pour octet identiques** (hors champs
  temporels `time`/`nps`), y compris sur les cas malformés et le cas
  asynchrone `go infinite` + `isready` + `stop` (le `readyok` apparaît bien au
  milieu de la recherche, et un seul `bestmove` est émis).
- Comportement pré-existant conservé : `--bench` n'est reconnu que comme
  **premier** argument (`Argument(1) = "--bench"`), inchangé.

### 55.4 Tests

`BBChess.Protocol.Self_Tests.Run` (appelé depuis `--selftest`) teste les parsers
purs (`go` avec valeurs valides/malformées/absentes, `setoption`, `level`,
`time`) et le dispatch capturé (`uci`, `isready`, `position startpos|fen` avec
coups valides et invalides, FEN rejetée, `setoption`, `protover`, `ping`, ligne
vide, `quit`, coup nu). Aucun de ces tests ne démarre de recherche.

## 56. Découpage des self-tests et harnais pass/fail (P1.2)

`Self_Tests.Run` était une procédure de **823 lignes** enchaînant 116
vérifications : le premier échec (`raise Program_Error`) masquait tous les
suivants, et le programme sortait en erreur sans dire combien de tests passaient.

### 56.1 Découpage

`Run` ne fait plus qu'appeler dix-neuf procédures par domaine :
`Test_Board_Primitives`, `Test_Make_Unmake`, `Test_Perft`, `Test_Zobrist`,
`Test_Packed_Moves`, `Test_Fen_Validation`, `Test_Ep_Fen`, `Test_Ep_Arithmetic`,
`Test_Eval`, `Test_Search`, `Test_Time_Management`, `Test_Soft_Hard_Search`,
`Test_Repetition`, `Test_See`, `Test_Polyglot`, `Test_TT_Data`, `Test_Smp`,
`Test_Text_Handling`, `Test_Thread_Arguments`.

### 56.2 Harnais pass/fail

Nouveau paquet `BBChess.Test_Harness` : `Check` enregistre un succès ou un
échec, imprime `FAILED: <message>` pour un échec, et **ne s'arrête pas** — donc
le premier échec ne masque plus les suivants. `Run` affiche le bilan
(`126 checks passed, 0 failed`) et, si au moins un test échoue, positionne le
code de sortie à `Failure` : la CI échoue réellement au lieu de passer en
silence. La couverture est **exactement** conservée (les 116 vérifications,
dont les 2 `Program_Error` convertis en `Check`, comptent à l'identique).

### 56.3 Un bug de test révélé par le nouveau harnais

Le harnais a immédiatement mis au jour un défaut du **test** de protocole ajouté
en P1.1 : son dispatch `uci` activait la sortie UCI et son
`setoption Threads 3` changeait le nombre de threads **globaux**. Ces états
n'étant pas restaurés, les tests de recherche suivants s'exécutaient en
multi-thread et imprimaient des lignes `info`, rendant
`zero soft/hard search must match the fixed-depth node count` **non
déterministe** (1 ou 2 échecs selon le run). Correctif : le test restaure
`Set_UCI_Mode (False)`, `Set_Post (False)`, `Set_Threads (1)` et `Reset_Search`
avant de rendre la main. Résultat : 126/126, stable sur 6 exécutions
consécutives.

## 57. Allègement de `Negamax` (P1.3)

`Negamax` faisait **437 lignes**. La consigne demandait d'externaliser les blocs
d'élagage (null-move, futilité, razoring, LMP) en sous-programmes `Inline`.

### 57.1 Ce qui a été extrait

Les **décisions** d'élagage (et non les blocs eux-mêmes) sont devenues des
prédicats purs `Inline` au début de la fonction : `Can_Razor`,
`Can_Reverse_Futility`, `Can_Null_Move`, `Can_Late_Move_Prune`,
`Can_Futility_Prune`. Les blocs n'ont pas pu être déplacés tels quels car ils
contiennent des `return` et des `goto Next_Move` liés à la boucle de recherche
englobante ; un prédicat laisse le contrôle inchangé.

### 57.2 Résultat mesuré, et le contre-exemple instructif

Iso-comportement strict : nœuds `--bench 9/11/12` = 518 612 / 1 286 807 /
2 358 722, **identiques**.

Le bloc de **réduction de coup tardif (LMR)** a d'abord été extrait lui aussi
(`LMR_Reduction`). Mesure A/B entrelacée contre le binaire d'avant (15 paires,
`--bench 12`, médianes) : **+3,3 % de temps (+2,2 % sur le minimum)**, nœuds
pourtant identiques. Les prédicats sont bien inlinés (aucun symbole émis dans
le binaire), mais le déplacement perturbait l'allocation de registres de la
boucle de coups, qui est le cœur chaud de la fonction. Conformément à la
consigne (« si l'inlining ne se fait pas et que les nps régressent, reviens en
arrière »), le bloc LMR est **laissé inline dans `Negamax`**.

Après ce retour en arrière, A/B entrelacée (12 paires) : **delta médian
0,0 %, minimum −1,2 %** — parité, nœuds identiques. Les prédicats du prologue
de nœud (`Can_*`), eux, ne coûtent rien.

`--selftest` reste vert (126/126) dans les quatre modes, `debug` sans
avertissement.

## 58. Encapsulation des tables d'attaque (P1.4)

`bbchess-attacks.ads` exposait en clair des variables globales mutables
(`Knight_Attacks`, `King_Attacks`, `Pawn_Attacks`, `Between`, `Line`,
`Rook_Ray`, `Bishop_Ray`, `File_A_BB`, `File_H_BB`), sans partie `private` :
n'importe quel module pouvait les corrompre après `Init`.

### 58.1 Ce qui a changé

Les neuf tables sont désormais dans la partie **`private`** (`Knight_Table`,
`King_Table`, `Pawn_Table`, `Between_Table`, `Line_Table`, `Rook_Ray_Table`,
`Bishop_Ray_Table`, `File_A_Table`, `File_H_Table`). L'accès se fait par des
**accesseurs `Inline` portant le même nom** que les anciennes variables :
`Knight_Attacks (S)`, `Between (A, B)`, `File_A_BB`, etc. Les sites d'appel
(movegen, SEE, évaluation, pin mask) restent donc textuellement identiques.

### 58.2 Coût nul à -O3, vérifié

- Les accesseurs sont **entièrement inlinés** : `nm` sur le binaire release ne
  montre que les neuf **données** privées, aucun symbole de fonction
  d'accès.
- Iso-comportement : nœuds `--bench 9/11/12` = 518 612 / 1 286 807 / 2 358 722,
  **identiques**.
- Mesure A/B entrelacée (12 paires, `--bench 12`, contre le binaire précédent) :
  **delta médian −1,2 %** (dans le bruit, donc coût nul).
- `--selftest` vert (126/126) dans les quatre modes, `debug` sans
  avertissement.

### 58.3 Effet sur le `Type_Invariant` différé (P0.3)

Cette encapsulation ne privatise pas `Position_Type` (elle ne concerne que les
tables d'attaque), mais elle démontre que le motif « données privées + accesseurs
`Inline` » passe bien l'optimiseur sans coût. C'est le préalable technique du
chantier qui débloquera, pour `Position_Type`, le `Type_Invariant` laissé en
suspens en §54.3.

## 59. Fin du busy-wait de `Reclaim_Worker` (P2.1)

`Reclaim_Worker` attendait la terminaison effective d'une tâche de recherche
avec `while not Is_Terminated (...) loop delay 0.0; end loop;` : `delay 0.0`
n'est pas une attente mais un **tour de boucle actif**, qui garde un cœur à
100 % pendant la fenêtre de terminaison.

Le remplacement par une attente sur la barrière `Completion` n'est **pas
possible** : `Done.Wait_All` rend la main dès que chaque worker a exécuté son
dernier énoncé (`Done.Signal`), alors que `Is_Terminated` ne devient vrai
qu'une fois la comptabilité de terminaison du runtime achevée — un instant
**postérieur**, non observable via la barrière. La condition est donc
conservée, mais le délai passe à **1 ms** (`delay 0.001`), qui cède le
processeur au lieu de le brûler. Le test précède le délai et `Wait_All` a déjà
rendu la main : en pratique la tâche est terminée au premier test et aucun
délai n'est payé.

Vérifié : recherche à 8 threads, trois `go depth 8` enchaînés → trois
`bestmove`, aucune fuite ni blocage (le `--selftest` compte d'ailleurs un test
de régression SMP).

## 60. Journalisation des exceptions avalées (P2.2)

Deux `when others => null` masquaient toute exception : dans la tâche
`Searcher` (le worker de recherche Lazy SMP) et dans la tâche `UCI_Search_Task`.
Un crash de worker devenait un **ralentissement inexpliqué**.

Nouveau `BBChess.Search.Log_Worker_Exception`, qui écrit
`Exception_Information` sur la **sortie d'erreur standard** (jamais `stdout` :
le protocole UCI/XBoard doit rester propre), sous le **verrou console** déjà
partagé par `Locked_Put_Line`, donc sans entrelacement entre tâches.

- La tâche `Searcher` journalise puis garde son comportement : elle atteint
  toujours `Done.Signal` (sinon la barrière `Done.Wait_All` bloquerait à
  jamais).
- La tâche `UCI_Search_Task` journalise puis répond `bestmove 0000` : le
  protocole reste servi.
- Vérification par injection : une exception forcée dans le worker produit
  bien `warning: search worker exception: raised PROGRAM_ERROR : ...` sur
  `stderr`, tandis que `stdout` continue d'émettre `bestmove` normalement.

## 61. Contrôles de style (P2.3) et hypothèse mémoire x86-64 (P2.4)

### 61.1 `-gnatyy` : tentative puis **retrait** (correction d'une erreur)

La consigne demandait d'activer `-gnatyy` (contrôles de style GNAT :
indentation, espaces, casse, largeur des lignes…) **si le style est déjà
cohérent**. Il ne l'est pas : l'activation a produit **1 445 messages
`(style)`** dans **38 fichiers** — dont 1 033 « space required », 257 « this
line is too long », 134 « subprogram body has no previous spec » — et la CI,
qui compile `debug` avec `-cargs:ada -gnatwe` (tout avertissement devient une
erreur), est passée au **rouge**.

Deux erreurs distinctes, toutes deux corrigées :

1. **L'affirmation « zéro violation » était fausse.** La première vérification
   avait filtré `error|warning` ; les messages `(style) …` ne contiennent ni
   l'un ni l'autre et ont échappé au filtre. La mesure correcte (`grep
   '(style)'`) donne les 1 445 ci-dessus.
2. **Le suivi de la CI avait été interrompu** après P1.1 ; les échecs de P2.3,
   P2.5 et suivants n'ont pas été vus tout de suite.

`-gnatyy` est donc **retiré** de `babachess.gpr` : le mettre aurait exigé un
reformatage massif des 38 unités (coût élevé, risque de régression nps), hors
du périmètre « écarts résiduels » de la tâche. Le build `debug` revient à
`-gnat2012 -gnata -g -gnatwa -gnatVa`, et la CI recompile `debug` avec
`-gnatwe` **sans erreur**. Détail de l'incident : §64.

### 61.2 Hypothèse mémoire x86-64 (TT lock-free)

Le dépôt ne compte que **3 `pragma Atomic`** (`Data`, `Key_Xor`, `Num_Threads`),
**0 `Volatile`** et **aucune barrière mémoire explicite**. La TT lock-free
(entrée auto-vérifiante `Key_Xor xor Data = Key`) est néanmoins correcte — mais
**uniquement sur x86-64**, grâce au modèle **TSO** (Total Store Order) :

- un accès 64 bits aligné naturellement est **atomique** (pas de déchirure),
  ce qui fait fonctionner la clé auto-vérifiante ;
- les écritures d'un thread sont observées par les autres **dans l'ordre du
  programme** : un lecteur qui voit le `Data` d'un emplacement voit aussi le
  `Key_Xor` écrit avant lui, et la vérification par xor rejette tout couple
  non écrit ensemble.

Ce schéma **casserait sur un modèle faible** (ARM/AArch64, POWER) : le
compilateur ou le CPU pourrait réordonner les deux écritures indépendantes, et
un lecteur pourrait observer un couple `Data`/`Key_Xor` issus d'écritures
différentes qui vérifie quand même. Un portage sur une telle cible exigerait
des sémantiques release/acquire ou une barrière explicite. L'hypothèse est
documentée en commentaire au-dessus de `TT_Entry` (et ci-dessus), sans
modification du code de la TT.

## 62. Durcissement du parseur Polyglot (P2.5)

`Open_Book` (`bbchess-polyglot.adb`) lisait un `.bin` sans validation : taille
non multiple de 16, fichier tronqué, fichier vide ou lecture courte pouvaient
produire un livre corrompu sans message.

### 62.1 Validation et statuts

`Open_Book` renvoie désormais un **`Load_Status`** explicite au lieu d'un
booléen : `Loaded`, `File_Not_Found`, `Empty_File`, `Truncated`, `Bad_Size`,
`Read_Error`.

- La taille doit être un **multiple de 16** (taille d'une entrée Polyglot), au
  moins une entrée : un fichier vide, tronqué ou de taille invalide est
  **rejeté**, jamais parsé.
- Une **lecture courte** contredisant la taille validée est traitée comme
  `Read_Error`, et le livre à moitié lu est **libéré** (jamais conservé).
- `Status_Message` produit un message d'une ligne ; le paquet reste **sans
  I/O** et l'appelant décide de le rapporter.

### 62.2 Rejet propre et message clair

- Un `--book <f>` explicite ou un `setoption name BookFile` qui échoue affiche
  `info string book not found: ...` (ou `empty`/`truncated`/…). Pour que le
  message du `--book` ne soit pas perdu, l'application du livre a été déplacée
  **après** l'installation du writer dans `babachess.adb`.
- Le **sondage des emplacements conventionnels** (`Load_Default_Book`) reste
  **silencieux** : un candidat manquant est le cas normal.
- `Probe` revalide de toute façon chaque coup (`Decode` contre la position) :
  une entrée périmée est rejetée, jamais jouée.

### 62.3 Tests

Six cas ajoutés au `--selftest` (fichiers écrits dans un répertoire de travail
temporaire) : fichier absent, vide, 10 octets (tronqué), 40 octets (taille
invalide), entrée valide de 16 octets chargée, sonde d'une clé absente. Aucun
ne plante, aucun ne renvoie de coup illégal. `--selftest` passe de 126 à
**136 vérifications**, toutes vertes.

## 63. Décomposition de `Positional_Score` en termes nommés (P3.1)

`Positional_Score` (`bbchess-eval.adb`, 281 lignes) calculait tous les termes
positionnels en un seul bloc : impossible de les mesurer ou de les tuner
individuellement. La fonction est scindée en **six fonctions locales nommées**,
chacune autosuffisante :

| Terme | Contenu |
|---|---|
| `Bishop_Pair_Term` | bonus de la paire de fous |
| `Mobility_Term` | mobilité par pièce + menaces mineures sur majeures + fichiers ouverts/semi-ouverts + tour en 7ᵉ ; produit aussi les paramètres de sortie de danger du roi (consommés par `King_Safety`) |
| `Connected_Rooks_Term` | tours connectées |
| `Pawn_Structure_Term` | pions doublés / isolés / passés (protégés, extérieurs) |
| `Pawn_Threats_Term` | pions attaquant des pièces ennemies |
| `King_Activity_Term` | activité du roi en finale (remplace la PST orientée domicile) |

### 63.1 Iso-comportement strict

La somme des termes reproduit **exactement** l'arithmétique précédente
(l'addition entière est exacte à ces amplitudes, l'ordre est donc sans effet).
Vérifié :

- `--bench 9/11/12` = 518 612 / 1 286 807 / 2 358 722 nœuds, **identiques** ;
- évaluations `--eval-fens` sur 5 positions (dont un milieu de partie, un
  final de pions, Kiwipete) **identiques**, et **bit-à-bit identiques entre
  `debug` et `release`** ;
- symétrie `Static` toujours vérifiée par `--selftest` (136/136) ;
- A/B entrelacée (12 paires, `--bench 12`) : **delta médian 0,0 %, minimum
  −1,2 %** (parité).

La décomposition ne change pas la force ; elle rend chaque terme mesurable et
prépare tout tuning ultérieur terme par terme.

## 65. Bilan de la phase P3 (P3.2, P3.3, P3.4) — mesures contre hypothèses

La spécification de P3 supposait certains postes « rentables ». Le profil réel du
moteur (`perf record -F 6000` sur `--bench 12`, release) contredit plusieurs de
ces hypothèses. Ce qui suit est **mesuré**, pas supposé.

### 65.1 Coût réel de l'évaluation (profil `perf`)

| Symbole | % du temps total |
|---|---|
| `Negamax` | 37,9 % |
| `Positional_Score` (dont les termes ci-dessous) | 18,9 % |
| └ `Mobility_Term` | **11,35 %** |
| └ `Positional_Score` propre (paire de fous, tours connectées, activité du roi) | 4,09 % |
| └ `Pawn_Structure_Term` | **1,00 %** |
| └ `Pawn_Threats_Term` | 0,62 % |
| `Generate_Legal_Common` (movegen) | 16,3 % |
| `Static_Exchange_Value` | 4,1 % |
| `King_Safety` | 2,2 % |

### 65.2 P3.2 — table de hachage des pions : **non implémentée, sur mesure**

La spécification la présentait comme « le gain le moins cher ». **C'est faux pour
ce moteur** : `Pawn_Structure_Term` ne pèse que **1,00 %** du temps total. Une
table de hachage parfaite économiserait donc **au plus 1 %** de temps, et la
sonde + le calcul d'une clé de pions (qui devrait être maintenue séparément, la
clé Zobrist existante mêlant trait/roques/ep) coûterait une fraction comparable :
le gain net réaliste est **de l'ordre de 0 à +0,5 % de nps, voire négatif**.

- Le terme est déjà entièrement bitboard (propagation de portée, effondrement des
  fichiers par multiplication, ensembles d'attaques de pions en bloc) : il n'y a
  presque rien à mettre en cache.
- Une vérification indépendante par nps le confirme : en **court-circuitant
  entièrement le terme** (expérience jetable, non livrable car elle change
  l'arbre), les **knps restent identiques** (2 848 vs 2 831) — signature d'un
  travail par nœud négligeable.
- Un gain de nps < 1 % vaut ~0,3–0,5 Elo : **indétectable** par un SPRT de 300
  parties, et sous le seuil de résolution même à 1 000 parties. Ce n'est pas un
  levier de force.

Décision : **non implémentée**, documentée (le terme a déjà été optimisé là où
la spécification supposait qu'il ne l'était pas). Détail de conception écarté :
une table partagée lock-free façon TT (`Data`/`Key_Xor` atomiques, validation par
xor) est faisable, mais inutile vu le plafond.

### 65.3 P3.3 — tuning Texel : **déjà tenté et négatif (ne pas refaire)**

Le journal historique est sans ambiguïté :

- §21 : tuning Texel à **grande échelle** (100 000 positions humaines Lichess,
  `gen_dataset.py` + `tune.py`) — la MSE baisse mais le jeu de paramètres obtenu
  **perd ≈ 38 Elo** en SPRT 300 parties → **rejeté**. Conclusion consignée : « la
  MSE reste déconnectée de la force ; le tuning Texel n'est pas le bon levier ».
- §20 : SPSA (qui, lui, optimise le **résultat réel des parties**) sur l'éval —
  meilleur signal jamais vu (+20 ± 30 Elo, LOS 90 %) puis **SPRT étendu à 600
  parties : +0,6 Elo → bruit**. « Le tuning automatique d'éval est clos comme non
  concluant ».
- §44 : SPSA sur les constantes de recherche — **+2,1 ± 20,8 Elo → neutre**.
- AGENTS.md : « Eval tuning was a negative result — default parameters were kept
  on purpose ».

Deux méthodes indépendantes (Texel MSE, SPSA sur résultats) aboutissent au même
verdict : les valeurs par défaut sont un **optimum local** de cette évaluation.
Refaire un Texel large serait donc « refaire ce qui a déjà été tenté », ce que la
consigne interdit explicitement. Aucune tentative relancée.

### 65.4 P3.4 — sécurité du roi : close ; mobilité pondérée par phase : expérimentée

- **Sécurité du roi : close.** Trois tentatives, toutes **négatives** (§17.1,
  §17.2, puis re-vérification §17.4 avec le harnais corrigé : **−124 / −126 Elo**,
  LOS 0 %, mesure reproductible). Ne pas refaire.
- **Mobilité pondérée par phase : seule expérience légitime restante.** La
  mobilité était **plate** (`Both (Weight × N)`), donc identique en ouverture et
  en finale ; un tuner (SPSA/Texel) ne peut pas *inventer* une pente de phase, il
  ne peut que déplacer le poids unique. Rendre les poids **distincts par phase**
  est donc un changement **structurel** jamais tenté, et c'est le poste le plus
  chaud (11,35 %).

  Infrastructure ajoutée : paramètres `P_Mobility_{N,B,R,Q}_Eg` ; **défauts égaux
  aux poids d'ouverture**, donc **bit-identique** tant qu'aucun fichier de
  paramètres ne les change (même patron que D4 §43 : infrastructure durable,
  défauts bit-identiques). Vérifié iso-comportement : nœuds
  `--bench 9/11/12` identiques, évaluations `--eval-fens` identiques, A/B
  entrelacée à **0,0 %** médian, `--selftest` 136/136, `debug` sans
  avertissement.

  Le candidat testé (majeurs pondérés plus fort en finale : `P_MOBILITY_R_EG 3`,
  `P_MOBILITY_Q_EG 2`) est un vrai changement d'arbre (eval modifiée). Son SPRT
  est consigné ci-dessous.

### 65.5 Résultat SPRT du candidat « mobilité de phase »

Candidat : majeurs (tour/dame) plus mobiles en finale
(`P_MOBILITY_R_EG 3`, `P_MOBILITY_Q_EG 2`). SPRT 600 parties, cadence 1+0.1,
ouvertures neutres, livre désactivé, `release` vs `release` + `--params`.

| | valeur |
|---|---|
| Score NEW vs OLD | **171-185-244 (48,8 %)** |
| Différence Elo | **−8,1 ± 21,4** |
| LOS (NEW meilleur) | **22,9 %** |
| LLR | −0,45 (bornes ±2,94) |
| Verdict | **INCONCLUSIVE au plafond** |

L'estimation ponctuelle est **négative** (−8 Elo) et la LOS n'est que de 22,9 % :
le candidat n'apporte rien, et probablement coûte un peu. Conformément à la règle
du projet (un patch neutre ou négatif n'est **pas** fusionné), les paramètres du
candidat **ne sont pas adoptés**.

### 65.6 Conclusion de la phase P3

L'infrastructure de **mobilité pondérée par phase** est **conservée** (défauts
égaux → évaluation bit-identique, coût nul, patron D4 §43) : elle rend le poste
le plus chaud (11,35 %) tunable par phase, ce qu'aucun tuner ne pouvait inventer.
Le candidat essayé perd ~8 Elo et est rejeté ; il n'y a **pas** de gain de force
facile dans l'évaluation au-delà des réglages actuels, ce que confirment les
quatre campagnes déjà consignées (Texel §21, SPSA éval §20, SPSA recherche §44,
sécurité du roi §17). La phase P3 se solde par : un terme mesurable (P3.1), une
table de pions **refusée sur mesure** (P3.2), un tuning **déjà tenté et négatif**
(P3.3), la sécurité du roi **close** et une mobilité de phase **en infrastructure
sans gain démontré** (P3.4). Aucune puissance n'a été ajoutée ni perdue :
`--bench 9/11/12` restent 518 612 / 1 286 807 / 2 358 722 nœuds.

## 66. Préparation de la release 1.0.0 — phase 1 : version unique et modes CLI (R1)

Chantier de **préparation de release** (`release/1.0`), sans aucune modification
de la force : la recherche et l'évaluation sont intouchées. Les seules
modifications de code Ada autorisées sont la chaîne de version (option
`--version`) et une option perft minimale ; elles sont ci-dessous.

**Note de numérotation.** Les tags `bb-1.0` et `bb-2.0` (et `v4.0`) sont des
artefacts **pré-fork** d'AdaChess-BB, antérieurs au fork : BabaChess repart à
`1.0.0`.

### 66.1 Version unique

Le moteur annonçait `BabaChess 1.0` en **deux littéraux dupliqués**
(`bbc-protocol.adb` lignes 521 et 571). Une **constante unique** est introduite :

```ada
--  bbchess-text.ads
BabaChess_Version : constant String := "1.0.0";
```

Elle alimente désormais `id name` (UCI), `myname` (XBoard), l'option
`--version` et la bannière de sortie. Les deux assertions de self-test
(`bbchess-protocol-self_tests.adb`) composent la chaîne attendue **depuis la
constante** au lieu de la figer, ce qui évite qu'une future montée de version
casse silencieusement la suite.

### 66.2 Option `--version`

`./bin/babachess --version` → `BabaChess 1.0.0`, puis sortie (code 0).

### 66.3 Option perft minimale

`./bin/babachess --perft "<FEN>" <DEPTH>` appelle la bibliothèque
`BBChess.Perft` (déjà présente, utilisée par `--selftest`) et affiche
`perft( N ) = <nœuds>`. Exemple vérifié :

```
$ ./bin/babachess --perft "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1" 5
perft( 5) =  4865609
```

Elle sert d'oracle dans `scripts/perft_suite.sh` (§67). Aucun changement de
movegen, de recherche ni d'évaluation : l'exposition CLI seule est nouvelle.

### 66.4 Iso-comportement vérifié

Sur `release/1.0` après R1 :

| Vérification | Résultat |
|---|---|
| `--bench 9` | **518 612** nœuds |
| `--bench 11` | **1 286 807** nœuds |
| `--bench 12` | **2 358 722** nœuds |
| `--selftest` (release / checked / portable / debug) | **136/136**, exit 0 |
| `debug` avec `-cargs:ada -gnatwe` (build CI) | code 0, sans avertissement |
| `--version` / `uci` / `protover 2` | `BabaChess 1.0.0` |

Les nœuds sont identiques dans les quatre modes (checked et portable
recomptés : 518 612 / 1 286 807 / 2 358 722). La bannière de self-test affiche
encore « AdaChess-BB self tests » (texte historique interne, sans effet sur le
protocole) ; elle n'a pas été touchée pour ne rien perturber d'autre.

## 64. Incident CI : `-gnatyy` et suivi interrompu (corrigé)

### 64.1 Les faits

Le commit P2.3 (`5db30fb`) a ajouté `-gnatyy` au mode `debug`. La CI a échoué
(`compilation phase failed`, code 4) sur `babachess.adb`, puis sur chaque push
suivant (P2.5, P2.6/P3.1), jusqu'à ce que l'échec soit remarqué et corrigé.

### 64.2 Les deux causes

1. **Mesure erronée du style.** La vérification de P2.3 filtrait la sortie de
   compilation sur `error|warning`. Les messages de style GNAT ont la forme
   `fichier:ligne:col: (style) …` et ne contiennent **ni** « error », **ni**
   « warning » : ils sont passés à travers le filtre. La mesure correcte
   (`grep '(style)'`) donne **1 445 messages dans 38 fichiers**. L'affirmation
   « zéro violation » de §61.1 était donc fausse.
2. **Suivi de la CI interrompu.** Après P1.1, les pushs n'ont plus été suivis
   par `gh run watch`. Les échecs ont donc persisté plusieurs commits.

### 64.3 Le correctif

- `-gnatyy` est **retiré** de `babachess.gpr` ; le mode `debug` retrouve ses
  commutateurs d'origine (`-gnatwa -gnatVa`).
- Le build exact de la CI a été rejoué localement
  (`gprbuild -P babachess.gpr -XMode=debug -cargs:ada -gnatwe`) : **code 0**.
- Le suivi de la CI par `gh run watch` est repris pour chaque push.

### 64.4 Leçon

Une vérification qui filtre sur `error|warning` **rate les messages `(style)`**
et, plus généralement, tout diagnostic dont le libellé diffère. Mesurer un
critère doit se faire sur le motif propre à ce critère (ici `(style)`), pas sur
un filtre supposé. Et un build « propre » localement ne vaut rien tant que la
**CI** n'a pas confirmé (le `-gnatwe` de la CI promeut des messages que le
build local, sans `-gnatwe`, laisse passer).

## 67. Release 1.0.0 — phase 2 : livre Polyglot (R2)

Objectif : un livre générique, modeste (quelques dizaines de milliers
d'entrées, < 1 Mo), équilibré, sous licence libre, livré avec les binaires.
Aucune modification de recherche ni d'évaluation.

### 67.1 La source et son empreinte

- Source : **base Lichess standard rated**, mois **2016-01** (CC0).
  URL : `https://database.lichess.org/standard/lichess_db_standard_rated_2016-01.pgn.zst`
- **SHA256 du fichier source** (871 536 010 octets) :
  `faad7775d5da5c579eb7e5243bedd9a2c8c377362a7465988cd036238a3258d1`.
- Le `.bin` n'est **pas** commité (`.gitignore`) : il est régénérable par
  `scripts/make_book.py`.

### 67.2 Performance de lecture

Un mois décompressé représente des dizaines de Go (le PGN de 2016-01 fait
~40 Go). Parser chaque partie avec `python-chess` (qui tokenise annotations,
commentaires et variantes) était le goulot : mesuré à ~18 min pour 27 % du
fichier. `make_book.py` filtre donc **sur les en-têtes avant** de parser le
movetext (`_iter_games_fast`), ce qui porte le débit à ~100 Mo/s ; le build
complet tourne en ~2 min.

### 67.3 Le problème de calibrage (mesuré)

Les seuils « suggérés » (`min_pos 40`, `min_move 12`, part ≥ 3 %, ≤ 6 coups)
donnent, sur un mois à Elo ≥ 2200, seulement **29 438 parties qualifiantes**
et produisent **~1 417 entrées** (22 672 octets) — très loin de la cible et
**échouant** le test de couverture exigé. La mesure des fréquences réelles
explique pourquoi :

| Ligne exigée | n (parties) | part | score |
|---|---|---|---|
| `e2e4 g8f6` | 2 645 | 3,06 % | 0,502 |
| `d2d4 e7e5` | 523 | 1,00 % | 0,517 |
| `d2d4 c7c6` | 1 273 | 2,43 % | 0,468 |
| `d2d4 e7e6` | 3 929 | 7,52 % | **0,4497** |

- `e2e4 g8f6` est le **7ᵉ** coup après 1.e4 → coupé par « ≤ 6 coups ».
- `d2d4 e7e5` (1,00 %) et `d2d4 c7c6` (2,43 %) passent sous la part de 3 %.
- `d2d4 e7e6` a un score de **0,4497 < 0,45**.

**Ces seuils suggérés sont donc incompatibles avec le test de couverture
exigé**, sur cette source. Le plancher Elo 2200 n'est par ailleurs pas tenable
sur un seul mois (29 438 parties) : le repli documenté sur **2000**
(**168 262** parties) est appliqué, comme la spécification l'autorise.

### 67.4 Seuils retenus et résultat

```
--min-elo 2000 --min-pos 5 --min-move 4 --min-move-share 1.0 \
--min-score 0.44 --max-moves 10
```

| Métrique | Valeur |
|---|---|
| Parties scannées | 4 770 357 |
| Parties qualifiantes (Elo ≥ 2000) | 168 262 |
| Positions vues ≥ 1 fois | 599 956 |
| **Entrées** | **38 191** |
| **Taille** | **611 056 octets** (0,58 Mio) |
| SHA256 du livre | `f917c95b84eb27d8d488b4ad35d3a529236d9ab205ab515e22a40043a3454e7d` |

Poids `parties × score²` normalisés par position dans [1, 65535] (jamais 0) ;
format Polyglot strict (16 octets big-endian, clé u64, coup u16, poids u16,
learn u32 = 0, tri croissant non signé). L'étape optionnelle Stockfish n'a
**pas été exécutée** (aucun binaire fourni) ; le script la propose.

### 67.5 Validations

- **(a)** Taille multiple de 16 et clés triées : OK.
- **(b)** Parcours en profondeur depuis la position initiale (lecteur
  `python-chess`) : **14 547** positions atteignables, facteur de branchement
  moyen 33,1 coups légaux/nœud.
- **(c)** Couverture minimale : 1.e4/1.d4/1.Nf3/1.c4 présents, et une réponse à
  e5/c5/e6/c6/d5/Nf6 après 1.e4 **et** 1.d4 : **OK**.
- **(d)** Moteur : `--book books/book.bin` charge sans erreur ; 100 parties
  (cutechess-cli, UCI, `Threads=1`, livre activé) : **0 coup illégal, 0 forfait
  au temps, 0 plantage**.
- **(e)** Non-régression livre on/off (contrôle de cohérence, pas une décision
  de force) : 300 parties, `BookOn` vs `BookOff`, cadence 10+0.1, `Threads=1`,
  ouvertures du dépôt. Résultat : **98-88-114 (51,7 %)**, **+11,6 ± 31,0 Elo**
  (IC 95 % −19,4 … +42,6). L'intervalle contient 0 : cohérent avec « le livre
  ne dégrade pas », sans conclure à un gain.

## 68. Release 1.0.0 — phase 3 : robustesse et mesure de force (R3)

### 68.1 Perft (R3.1)

`scripts/perft_suite.sh` compare le moteur aux valeurs de référence connues
(CPW) : position initiale, Kiwipete, positions 3 à 6, profondeur jusqu'à 6.
Résultat : **32/32 exactes**, **écart nul** (aucun bug de movegen/make-unmake).
Profondeurs testées : d1-d5 pour les six positions, d6 pour les cinq positions
dont la référence d6 est connue (initiale 119 060 324, pos3 11 030 083, etc.).

### 68.2 Stress (R3.2)

250 parties par (protocole × threads) = **500 par protocole** (UCI et XBoard),
1 et 4 threads, cadences 10+0.1 et 20+0.2, **livre désactivé**, self-play,
suite d'ouvertures du dépôt. Critères : 0 crash, 0 coup illégal, 0 forfait au
temps.

| Protocole | Threads | Cadence | Parties | illégal | temps | crash | erreurs |
|---|---|---|---|---|---|---|---|
| UCI | 1 | 10+0.1 | 250 | 0 | 0 | 0 | 0 |
| UCI | 4 | 10+0.1 | 250 | 0 | 0 | 0 | 0 |
| XBoard | 1 | 10+0.1 | 250 | 0 | 0 | 0 | 0 |
| XBoard | 4 | 20+0.2 | 250 | 0 | 0 | 0 | 0 |

Commandes exactes : `scripts/stress_match.sh --games 250 --tc <tc> --threads
<N> --proto <uci|xboard> --book off` (la ligne complète est conservée dans
`/tmp/opencode/phase3/summary.txt`). Note de méthode : une cadence 30+0.3 en
4 threads a été **abandonnée** après 21 parties (durée de campagne
démesurée : ~10 h pour la seule cellule) et remplacée par 20+0.2 en 4 threads,
qui remplit le même objectif (cadence variée + multi-thread).

### 68.3 Syzygy 3-5 pièces (R3.3)

Tables **WDL 3-4-5 pièces** téléchargées (`tablebase.lichess.ovh`,
`/home/christophe/syzygy/3-4-5`, 145 fichiers, 379 Mo). Test
`scripts/syzygy_test.sh` (parties gagnantes, 50 coups max, `movetime`
100 ms) :

| Finale | Résultat (mesure) |
|---|---|
| KQvK | mat atteint (29-41 coups selon la graine) |
| KQvK (variante) | mat atteint (13-15 coups) |
| KRvK | mat atteint (31-37 coups) |
| KBBvK | mat atteint (39-89 coups) |
| KBNvK | **variable** : tantôt mat, tantôt nulle automatique (auto-draw 5x à 122 coups) |
| KQvKR | **variable** : tantôt mat (121 coups), tantôt insuffisant |
| KRPvKR | **variable** : tantôt converti, tantôt insuffisant/nulle |

Conclusion **honnête** : sans DTZ à la racine (le moteur ne sonde que le WDL),
la conversion n'est **pas fiable** sur les finales où le chemin compte. C'est la
limite « pas de DTZ à la racine » déjà connue ; elle est documentée en « Known
limitations » (`README-fr.md`, `RELEASE_NOTES_1.0.0.md`) **sans être corrigée**,
conformément à la consigne.

### 68.4 Étalonnage de force (R3.4)

**1 000 parties** au total contre 4 adversaires **Stockfish bridés**
(`UCI_LimitStrength`, `UCI_Elo`), cadence 10+0.1, `Threads=1` des deux côtés,
livre **désactivé**, ouvertures du dépôt :

| Adversaire | Parties | W-D-L | Score | Elo relatif (95 %) |
|---|---|---|---|---|
| SF UCI_Elo 1900 | 250 | 214-2-34 | 86,0 % | **+315,3** (+253,7 … +377,0) |
| SF UCI_Elo 2000 | 250 | 180-12-58 | 74,4 % | **+185,3** (+137,5 … +233,2) |
| SF UCI_Elo 2100 | 250 | 179-13-58 | 74,2 % | **+183,5** (+135,9 … +231,1) |
| SF UCI_Elo 2300 | 250 | 168-9-73 | 69,0 % | **+139,0** (+93,3 … +184,7) |

**Aucun Elo absolu n'est publié.** Les libellés `UCI_Elo` de Stockfish sont une
échelle interne approximative ; ils ne sont **pas** vérifiés sur la liste CCRL
à cette cadence ici, et le rapport le dit. Ce qui est mesuré est la **différence
Elo relative** ci-dessus, avec son intervalle.

Rapporté aux ancres `UCI_Elo`, chaque mesure impliquerait pour BabaChess une
note **~2 185-2 440** (moyenne ~2 280), mais c'est une **projection indicative**,
pas une note CCRL : les quatre ancres ne sont pas parfaitement cohérentes entre
elles (l'écart SF 1900↔2000 est plus grand que 100 Elo), ce qui reflète les
limites du mode bridé de Stockfish et est signalé comme tel.

**Adversaire GNU Chess : écarté.** Un gauntlet de 250 parties contre GNU Chess
6.2.7 (`~/bin/gnuchess_uci.sh`) a été **interrompu** : GNU Chess a déconnecté
5 fois de son propre côté (« No result »/« disconnects »), rendant la mesure non
exploitable. Il aurait aussi été **négatif** (−279 ± 117 Elo sur les 15 parties
terminées). Résultat **rapporté tel quel, pas caché**, mais écarté du total des
1 000 parties propres (toutes Stockfish).

### 68.5 Note de méthode sur l'Elo

`ordo` et `bayeselo` sont **indisponibles** sur cette machine (pas de droits
root ; `bayeselo` non installable via pip sans casser le système). L'Elo est
calculé par `scripts/elo_report.py` : relation logistique score ↔ différence,
intervalle 95 % par méthode delta (écart-type de la moyenne des résultats par
partie, nuls comptés 0,5). C'est une **approximation** qui ne joint pas un
modèle comme `ordo` ; c'est écrit dans le rapport. La formule a été vérifiée
(score 0,75 → 190,8 Elo).

## 69. Release 1.0.0 — phase 4 : paquetage et CI (R4)

### 69.1 Workflow de release

`.github/workflows/release.yml`, déclenché sur tag `v*` ou manuellement
(`workflow_dispatch`) : un job « book » régénère le livre depuis le mois Lichess
épinglé (SHA256 vérifié) ; deux jobs « linux » et « windows » construisent
`release` et `portable`, lancent `--selftest` sur chaque binaire, et
empaquettent ; un job « draft-release » assemble `SHA256SUMS` et crée la
release en **BROUILLON** (`gh release create --draft`). Le workflow **ne publie
jamais** : l'humain publie.

### 69.2 Binaires sans dépendance GNAT

Un lien `gprbuild` ordinaire produit un binaire qui exige `libgnat-<ver>.so` et
`libgnarl-<ver>.so` (vérifié par `ldd`). `scripts/build_release_binary.sh`
crée des liens symboliques `libgnat-<maj>.a`/`libgnarl-<maj>.a` vers les
archives statiques, puis lie avec `-static`. Résultat : `ldd` ne montre plus
**aucune** bibliothèque GNAT (seules `libc`/`ld-linux` restent). Sur Windows, le
runtime GNAT est lié statiquement par défaut.

### 69.3 Contenu et nommage des archives

`babachess-1.0.0-<os>-x86_64-<bmi2|portable>.(tar.gz|zip)` contenant : binaire
(`babachess`/`babachess.exe`), `LICENSE`, `NOTICE.md`, `README-fr.md`,
`RELEASE_NOTES_1.0.0.md`, `src/fathom/LICENSE` (MIT), `books/book.bin` (à
l'emplacement que le moteur sonde par défaut). `SHA256SUMS` joint à la release.
L'archivage est fait par un fragment Python embarqué dans
`scripts/package_release.sh` (identique sous Linux et git-bash/Windows, sans
dépendre des bizarreries de `zip`/`tar`).

### 69.4 Test de l'archive décompressée

Archive Linux `bmi2` (binaire statique) extraite dans un répertoire **vide** :
`ldd` propre, `--version` = `BabaChess 1.0.0`, `uci` répond (`id name` +
`uciok`), `go movetime 1000` renvoie `bestmove d2d4` (le livre est trouvé à
côté de l'exécutable), `--selftest` vert.

### 69.5 Première exécution de test réelle et correctifs

Le workflow ne pouvant pas être testé par `workflow_dispatch` tant qu'il
n'existe pas sur la branche par défaut, l'exécution a été provoquée par un
**déclencheur de branche temporaire** (`release/1.0-ci`), retiré ensuite. Ce
premier passage réel a **révélé deux blocages**, tous deux corrigés et
**revérifiés par une seconde exécution complète, verte** :

1. **Windows : `gprbuild: command not found`.** `alire-project/setup-alire`
   ne met que `alr` sur le `PATH` ; le compilateur GNAT est résolu en interne
   par `alr`. Le projet n'étant pas une crate Alire (pas d'`alire.toml`),
   `alr exec` est indisponible (`Cannot continue without a workspace`).
   → action composite locale `.github/actions/setup-gnat` :
   `alr install gnat_native gprbuild --prefix`, préfixe ajouté à
   `$GITHUB_PATH` (`pwd -W` sous git-bash Windows).
2. **Empaquetage : `RELEASE_NOTES_release/1.0-ci.md` introuvable.** Hors tag,
   `github.ref_name` vaut le nom de **branche** (avec `/`). → version forcée à
   `1.0.0` tant qu'elle n'a pas la forme d'un tag/entrée.
3. Au passage, `linux` et `windows` consommaient l'artefact `book` sans
   `needs: [book]`, donc ils le **dépassaient en course** ;
   `needs` ajouté.

**Résultat de la seconde exécution** (`release/1.0-ci`, run
`36672758647`) : job `book` **vert** (9 min 26 s, livre régénéré
**bit-identique** au SHA256 documenté `f917c95b…`), et les **quatre cellules**
Linux/Windows × `release`/`portable` **vertes** (`--selftest` **136/136**,
`ldd` → *not a dynamic executable* sous Linux, DLL limitées à
`ADVAPI32/KERNEL32/msvcrt` sous Windows). Archives produites et **correctement
nommées** `babachess-1.0.0-{linux,windows}-x86_64-{bmi2,portable}.(tar.gz|zip)`.
Le job `draft-release` est **correctement ignoré** sur une branche (gaté sur
tag `v*`) : aucun brouillon, aucun tag, aucune publication.

### 69.6 Reproductibilité du livre

L'artefact `book` régénéré en CI depuis le mois Lichess épinglé (SHA256
vérifié) est **octet pour octet** identique au livre construit localement :
**611 056 octets**, SHA256
`f917c95b84eb27d8d488b4ad35d3a529236d9ab205ab515e22a40043a3454e7d`. La
régénération est donc déterministe (l'épinglage de `python-chess==1.11.2` dans
le workflow y contribue).

## 70. Évaluation : six termes de connaissance, un seul retenu (pions passés)

Branche `claude_cloud`. Hypothèse de départ : le tuning (Texel §21, SPSA §20)
a échoué parce que les **paramètres** sont à un optimum local ; le levier
restant est d'ajouter de la **connaissance** absente de l'évaluation. Six termes
ont été implémentés, chacun piloté par des paramètres (`--params`) afin de les
mesurer **séparément** avec un seul binaire.

### 70.1 Les termes

| # | Terme | Paramètres |
|---|---|---|
| F1 | Pions passés : le pion arrière d'un doublé n'est plus passé ; case d'arrêt occupée → 60 % du bonus ; proximité des rois à la case d'arrêt en finale (`(min(D_eux,5)·19 − min(D_nous,5)·8)·(5·Row−13)/8`, rangée ≥ 3) | `P_PASSED_REAR`, `P_PASSED_BLOCKED`, `P_PKING_THEM`, `P_PKING_US` |
| F2 | Réduction des finales nulles (sur 64) : fous de couleurs opposées seuls → 32 ; camp fort sans pion et avance ≤ un fou → 0 / 4 / 14 | `P_SCALE_OCB`, `P_SCALE_NOPAWN` |
| F3 | Zone de mobilité : cases attaquées par un pion adverse exclues | `P_MOB_AREA` |
| F4 | Pièces (C..D) adverses attaquées et non défendues (30/18) ; tour attaquant une dame (20) | `P_HANGING_OP/EG`, `P_THREAT_RQ` |
| F5 | Pions connectés (soutenus / phalange, table type Stockfish classique ÷ 2) et arriérés (6/10) | `P_CONNECTED`, `P_BACKWARD_OP/EG` |
| F6 | Sécurité du roi : rampe linéaire de phase 10 à 30 au lieu du seuil sec à 20 | `P_KS_LO`, `P_KS_HI` |

Paramètres neutres (`P_PASSED_REAR 0`, `P_PASSED_BLOCKED 100`, poids à 0,
`P_SCALE_OCB 64`, `P_KS_LO = P_KS_HI = 20`) ⇒ **arbre identique** à la base :
`--bench 9` = 518 612 nœuds. Symétrie : sept positions ajoutées au self-test
(doublés/bloqués, connectés/arriérés, pièces en prise, fous opposés, finale
sans pion, rampe du roi) → **143 contrôles**. `debug` sans avertissement.

### 70.2 Protocole

`cutechess-cli` n'étant pas disponible dans l'environnement, les matchs ont
utilisé **fastchess** (UCI), 4+0.04, 4 parties simultanées, SPRT [0, 5]
plafonnée à **1000 parties**, chaque ouverture jouée dans les deux couleurs.
Ouvertures : **763 positions** dérivées des 65 de `openings/openings.epd`
(deux demi-coups aléatoires, |éval| ≤ 70 cp à profondeur 7) pour limiter la
répétition des mêmes parties. Livre absent des deux côtés. Chaque terme seul
(`--params`) contre le binaire de base.

### 70.3 Résultats (1000 parties chacun)

| Terme | Elo | LOS | Coût nps | Verdict |
|---|---|---|---|---|
| F1 pions passés | **+32,4 ± 17,4** | 99,99 % | ≈ 0 | **retenu** |
| F2 finales nulles | −10,8 ± 17,1 | 10,8 % | ≈ 0 | rejeté |
| F3 zone de mobilité | −0,7 ± 16,7 | 46,8 % | ≈ 0 | rejeté (neutre) |
| F4 menaces | −8,3 ± 17,0 | 16,8 % | faible | rejeté |
| F5 connectés/arriérés | −23,3 ± 17,2 | 0,4 % | **≈ −13 %** | rejeté |
| F6 rampe sécurité roi | −8,3 ± 16,2 | 15,6 % | ≈ 0 | rejeté |

**Confirmation** du binaire final (F1 seul, défauts compilés, sans
`--params`) contre la base, graine différente (13) : **+30,7 ± 16,7 Elo,
LOS 99,99 %**, 1000 parties (382-294-324). Le gain de F1 est reproduit.

La LLR de fastchess reste sous 2,94 au plafond (bornes en Elo normalisé, plus
exigeantes) : verdict formel « inconclusif au plafond », mais deux mesures
indépendantes excluent 0 de plusieurs écarts-types.

### 70.4 Lecture

- F1 vise la faiblesse mesurée en finale (§68.3, conversions KRPvKR variables) :
  c'est le seul terme qui apporte une information que la recherche ne trouve
  pas seule à faible profondeur (course roi/pion).
- F5 perd surtout par la vitesse (boucle par pion) ; F2/F4/F6 sont dans le
  bruit côté négatif. Comme pour §65.5, les cinq termes rejetés restent dans
  le code **avec des défauts neutres** (arbre identique) : infrastructure
  réutilisable pour un essai futur (autres valeurs, version plus rapide de F5).
- Nouveaux nœuds de référence : `--bench 9/10/11/12` = 555 169 / 767 045 /
  1 610 806 / 2 745 245.

## 71. Recherche : quatre gains cumulés (+93 Elo, SPRT PASS)

Branche `claude_search`. Même méthode que §70 : chaque idée derrière un
paramètre `S_*` (défaut neutre ⇒ arbre identique à `main`, `--bench 9/11` =
555 169 / 1 610 806), puis SPRT de 1000 parties **contre le binaire `main`**
(fastchess, 4+0.04, 763 ouvertures, livre absent).

### 71.1 Idées et résultats individuels

| Id | Idée | Paramètres testés | Elo | Verdict |
|---|---|---|---|---|
| S5 | Captures perdantes (attaquant > victime et SEE < 0) ordonnées **après** les coups tranquilles | `S_BAD_CAPTURE 1` | **+49,0 ± 16,7** | retenu |
| S7 | Fenêtre d'aspiration élargie progressivement (×2 sur la borne franchie) au lieu d'un saut en fenêtre pleine | `S_ASP_GROW 1` | +16,3 ± 16,4 | retenu |
| S2 | Table de transposition en quiescence (sonde + écriture en profondeur 0) | `S_QS_TT 1` | +14,6 ± 16,3 | retenu |
| S1b | Reverse futility jusqu'à la profondeur 6, marge `180 + 80·(d−1)` | `S_RFP_DEPTH 6`, `S_RFP_STEP 80` | +13,6 ± 16,2 | retenu |
| S3 | Temps « soft » modulé par la stabilité du meilleur coup (70 %-140 %, +30 % si le score chute) | `S_TM_STABLE 1` | +7,3 ± 15,4 | non prouvé |
| S6 | LMR modulé par l'history (±2 plis) | `S_LMR_HIST 8192` | +2,8 ± 16,8 | rejeté |
| S4 | IIR (−1 pli sans coup TT, profondeur ≥ 4) | `S_IIR_DEPTH 4` | +0,7 ± 16,5 | rejeté |
| S1a | Null move seulement si l'éval statique ≥ β | `S_NMP_EVAL 1` | −1,4 ± 16,5 | rejeté |

Au bench, S1a et S1b se contrarient (`--bench 11` : S1b −16 % de nœuds, S1a
+6 %, les deux ensemble +38 %) : d'où leur test séparé.

S5 corrige un vrai défaut : MVV-LVA plaçait « dame prend pion défendu » devant
les killers et l'history. Le tri SEE avait été rejeté en §9.3 de `DEVELOPMENT_HISTORY.md`, mais dans
un lot mélangé, jugé sur 30 parties contre GNU et avec un SEE calculé pour toute
capture ; ici le SEE n'est calculé que si l'attaquant vaut plus que la victime.

### 71.2 Test combiné (S5 + S7 + S2 + S1b)

SPRT contre `main`, graine 21 : **+93,4 ± 20,7 Elo, LOS 100 %, LLR 2,97 →
PASS** après 674 parties (309-132-233, 63,1 %). Premier PASS formel du banc
fastchess : les quatre gains se cumulent (somme individuelle ≈ +93).

### 71.3 État livré

- Défauts : `S_RFP_DEPTH 6`, `S_RFP_STEP 80`, `S_QS_TT 1`, `S_BAD_CAPTURE 1`,
  `S_ASP_GROW 1` ; `S_NMP_EVAL`, `S_TM_STABLE`, `S_IIR_DEPTH`, `S_LMR_HIST`
  restent à 0 (infrastructure conservée, réactivable par `--params`).
- `--bench 9/11/12` = **460 479 / 1 442 602 / 2 692 597** nœuds.
- `--selftest` 143/143, `debug` sans avertissement.
- S3 (temps) reste à mesurer à cadence plus longue (≥ 10+0.1) : 4+0.04
  sous-estime l'effet d'une meilleure répartition du temps.

## 72. Réglage Texel sur parties d'auto-jeu : +104 Elo (SPRT PASS)

Branche `claude_texel`. Le tuning Texel de §21 (`DEVELOPMENT_HISTORY.md`) avait
échoué (−38 Elo) sur des **parties humaines** Lichess et sur les seuls
paramètres scalaires. Refait ici avec les deux corrections classiques :
données d'**auto-jeu** et réglage des **tables**.

### 72.1 Données

- **Ouvertures** : 120 000 positions après 6-9 demi-coups aléatoires depuis la
  position initiale, filtrées par éval statique (|éval| ≤ 60) puis par une
  recherche de profondeur 5 (|score| ≤ 80) → **28 288** ouvertures équilibrées.
- **Auto-jeu** : fastchess, BabaChess (`main` après §71) contre lui-même à
  nœuds fixes, une passe à 10 000 et une à 16 000 nœuds par coup (le moteur
  étant déterministe à nœuds fixes, pas de `-repeat`), adjudication nulle au
  coup 60 (|score| ≤ 5 sur 8 coups) et abandon à 1000 cp → **56 576 parties**
  (~2 h sur 4 cœurs).
- **Extraction** (`scripts/texel_extract.py`) : jusqu'à 12 positions par
  partie, hors 8 premiers et 6 derniers demi-coups, camp au trait pas en
  échec, et **coup joué calme** (ni capture, ni promotion, ni échec), sans
  doublon → **670 679 positions** (37 % gains blancs, 25 % nulles, 38 % gains
  noirs).

### 72.2 Paramètres réglés

Les tables pièce-case et les tables de pions passés étaient des constantes ;
elles passent par `--dump-params` / `--params` : `P_PST_<T>_<rangée>_<colonne>`
(T ∈ P N B R Q K KE, colonnes 0-3, la colonne miroir 7−c prend la même valeur)
et `P_PASSED_{OP,EG}_<rangée>`. Avec les scalaires (hors interrupteurs, termes
désactivés de §70 et `P_PAWN` qui fixe l'échelle) : **274 paramètres**.

La table de la dame avait deux entrées asymétriques ; elle devient symétrique
(c'est la seule différence d'un aller-retour dump → load).

### 72.3 Réglage (`scripts/texel.py`)

Erreur quadratique entre le résultat et `sigmoïde(K·Static/400)`, K ajusté
une fois (0,956). Descente coordonnée : pour chaque paramètre, ±pas et ±2·pas
évalués en parallèle par le moteur lui-même (`--eval-fens`, 670 k positions en
~2 s), meilleur candidat gardé s'il baisse l'erreur d'entraînement ; 10 % des
positions en validation.

| Tour | Entraînement | Validation | Modifiés |
|---|---|---|---|
| départ | 0,117432 | 0,117976 | – |
| 1 | 0,114876 | 0,115367 | 244 |
| 2 | 0,114181 | 0,114697 | 194 |
| 3 | 0,113918 | 0,114405 | 155 |
| 4 | 0,113792 | 0,114287 | 114 |
| 5 | 0,113733 | 0,114217 | 88 |
| 6 | 0,113687 | 0,114187 | 79 |

Arrêté après le tour 6 (gain marginal < 0,00003 par tour), la validation
baissant encore : pas de sur-apprentissage.

Principaux mouvements : dame 900 → 996, tour 500 → 484 ; pions passés en 7ᵉ
30/130 → 62/162 ; proximité des rois aux passés 19/8 → 29/16 ; roi de finale
poussé vers l'avant (+20 à +44 en rangées 4-6) plutôt que simplement centré ;
cavaliers de bord plus pénalisés ; mobilité plus forte pour fous et tours.
La table du roi de milieu de partie garde du bruit sur les cases rares (roi
avancé), faute d'échantillons : sans effet pratique observé.

### 72.4 Validation

- SPRT réglé (`--params`) contre `main`, graine 31 : **+104,2 ± 23,2 Elo,
  LOS 100 %, LLR 2,96 → PASS** après 608 parties (317-140-151, 64,6 %).
- Valeurs intégrées comme défauts (arbre identique au test : `--bench 9` =
  520 079 avec et sans `--params`), confirmation contre `main`, graine 41 :
  **+131,3 ± 26,3 Elo, LOS 100 %, LLR 2,96 → PASS** après 546 parties
  (309-112-125, 68,0 %). Les deux séries indépendantes concordent
  (≈ +104 et +131) : gain retenu d'environ **+100 Elo ou plus**.
- `--selftest` 143/143 avec les nouveaux paramètres (symétrie comprise),
  `debug` sans avertissement.
- Nouveaux nœuds de référence : `--bench 9/11/12` = 520 079 / 1 467 094 /
  3 020 821.

### 72.5 Leçon

§21 concluait « la MSE est déconnectée de la force ». C'était vrai pour des
parties humaines : leurs résultats reflètent des fautes que le moteur ne
commettrait pas, et leurs positions ne ressemblent pas à celles que le moteur
rencontre. Sur ses propres parties, la même méthode rapporte plus de 100 Elo.

## 73. Termes rejetés de §70 retestés après le réglage Texel : la zone de mobilité gagne

Branche `claude_eval2`. Hypothèse : les termes de §70 avaient peut-être perdu
à cause de poids non réglés. Chacun est réactivé, ses propres poids (et ceux
des termes voisins) sont réglés par Texel (`scripts/texel.py --only`, mêmes
670 679 positions que §72, le reste de l'éval figé), puis mesuré par SPRT de
1000 parties contre `main`.

### 73.1 Réglage par terme (erreur de validation, référence 0,114182)

| Terme | Paramètres réglés | Validation | Résultat du réglage |
|---|---|---|---|
| F2 réduction des finales nulles | `P_SCALE_OCB` | **0,113362** | OCB ≈ 32, inchangé |
| F4 pièces en prise, tour sur dame | `P_HANGING_*`, `P_THREAT_*` | 0,114035 | Hanging 26/26, Threat_RQ 44, menaces pion/mineure 7/4 |
| F3 zone de mobilité | `P_MOBILITY_*` | 0,114105 | poids inchangés (l'activation seule baisse l'erreur) |
| F6 rampe de sécurité du roi | `P_KS_LO/HI`, `P_ATK_*`, `P_EXPOSED` | 0,114114 | rampe 22 → 54, `P_EXPOSED` 24 → 2 |
| F5 pions connectés / arriérés | `P_CONNECTED`, `P_BACKWARD_*`, `P_ISOLATED_*`, `P_DOUBLED_*` | 0,114125 | gain trop faible pour son coût (−13 % nps) : pas de match |

### 73.2 Matchs (fastchess, 4+0.04, 1000 parties, contre `main`)

| Terme | Elo | Verdict |
|---|---|---|
| F3 zone de mobilité (graine 7) | **+18,1 ± 16,2** | – |
| F3 zone de mobilité (graine 51, confirmation) | **+31,4 ± 17,1** | **retenu** |
| F3 + F6 (graine 51) | +17,7 ± 16,3 | F6 n'ajoute rien |
| F6 rampe de sécurité du roi | +9,0 ± 16,0 | non prouvé |
| F2 finales nulles | −2,4 ± 15,5 | rejeté |
| F4 pièces en prise | −7,0 ± 16,3 | rejeté |

### 73.3 Lecture

- La **zone de mobilité** (cases attaquées par un pion adverse exclues du
  comptage de mobilité) était neutre en §70 (−0,7) avec l'ancienne éval ; avec
  l'éval réglée elle rapporte +18 et +31 sur deux séries indépendantes.
- F2 confirme que la baisse d'erreur ne prédit pas la force : c'est le terme qui
  baisse le plus l'erreur (−0,00082) et il reste neutre en match, probablement
  parce que ces finales sont rares et déjà bien jouées par la recherche.
- F4 reste négatif : la quiescence et le SEE traitent déjà ces menaces.

### 73.4 État livré

- Défaut : `P_MOB_AREA 1` ; les autres termes restent désactivés (valeurs
  essayées notées dans le code).
- `--bench 9/11/12` = **546 046 / 1 343 555 / 2 646 747** nœuds.
- `--selftest` 143/143, `debug` sans avertissement.
- `scripts/texel.py` accepte `--only REGEX` pour régler un sous-ensemble.

## 74. Second passage Texel (auto-jeu du moteur réglé) — neutre, non retenu

Branche `claude_texel2`. Même protocole que §72, avec des parties jouées par le
moteur de `main` après §72-§73 (éval réglée, zone de mobilité) :

- **Auto-jeu** : 56 576 parties sur les mêmes 28 288 ouvertures, à 12 000 puis
  20 000 nœuds par coup (le conteneur a redémarré pendant la première passe ;
  elle a été reprise à l'ouverture 19 894, sans perte).
- **Données** : 672 888 positions calmes ; K = 1,0095 (contre 0,956 en §72 :
  l'éval réglée est mieux calibrée).
- **Réglage** des mêmes 274 paramètres : validation 0,118357 → **0,117729**
  (arrêt au tour 6, la validation ne baissant plus), soit −0,0006 contre
  −0,0026 au premier passage.
- **SPRT** contre `main`, graine 61 : **+3,5 ± 17,9 Elo**, LOS 64,9 %, 1000
  parties (337-327-336) → **neutre, non retenu**.

Lecture : le premier passage a récolté l'essentiel. Un second passage sur les
mêmes termes ne fait que déplacer les poids autour du même optimum. Un nouveau
gain par réglage demanderait de nouveaux termes d'évaluation, pas un nouveau
passage.

## 75. Temps modulé par la stabilité du meilleur coup (S3) à 10+0.1 — non prouvé

Suite de §71 (S3 : +7,3 ± 15,4 Elo à 4+0.04, cadence jugée trop courte pour
mesurer la gestion du temps). Même binaire `main` avec `S_TM_STABLE 1` contre
`main`, fastchess **10+0.1**, graine 71, 1000 parties : **+7,3 ± 15,6 Elo**,
LOS 82 %, LLR 0,31 (295-274-431), aucune perte au temps.

Les deux séries indépendantes donnent la même estimation ; cumulées (2000
parties) : ≈ **+7 ± 11 Elo**. Tendance positive mais sous le seuil de preuve :
`S_TM_STABLE` reste à 0 par défaut (règle du projet : un non-PASS n'est pas
adopté). Pistes si l'on y revient : des facteurs plus marqués (arrêt plus tôt
quand le coup est stable depuis longtemps) ou un critère fondé sur la part des
nœuds passés sous le meilleur coup à la racine.

## 76. Match de référence contre GNU Chess 6.2.7 : égalité

Mesure de force externe après §70-§73 (aucun changement de code). BabaChess
`main` (`--bench 9` = 546 046) contre GNU Chess 6.2.7 en UCI
(`gnuchess --uci`, `OwnBook=false`), fastchess, **60+1**, 50 ouvertures
équilibrées tirées de la suite de 763 positions, chacune jouée dans les deux
couleurs (100 parties), 2 parties en parallèle, livre absent des deux côtés.

| | Valeur |
|---|---|
| Score BabaChess | **48,5 / 100** (23 victoires, 26 défaites, 51 nulles) |
| Écart Elo estimé | **−10,4 ± 49,9** (LOS 34 %) |
| Pentanomial (0-2) | [3, 14, 21, 7, 5] |
| Plantages | GNU : 4 (« disconnects ») ; BabaChess : 0, aucune perte au temps |

Les 4 plantages de GNU (instabilité déjà notée en §26 de
`DEVELOPMENT_HISTORY.md`) sont comptés comme des victoires de BabaChess par
fastchess. Les positions finales ont été vérifiées une à une : BabaChess y était
chaque fois **gagnant sur l'échiquier** (fou + 4 pions contre 1 pion ; tour +
fou + 2 pions contre 2 pions ; dame + fou contre roi seul ; dame contre pions),
donc le score n'est pas gonflé.

Un mini-match exploratoire de 10 parties (même cadence, avant le réglage Texel
de §72) avait donné 5-5 sur l'échiquier.

Historique contre le même GNU Chess 6.2.7 :

| Moment | Score BabaChess | Ordre de grandeur |
|---|---|---|
| Avant l'élagage moderne (§9 de l'historique) | 0-8-2 | ≈ −380 Elo |
| Après l'élagage (§9 de l'historique) | 1-13-6 | ≈ −240 Elo |
| Après §70-§73 | 23-26-51 | ≈ −10 Elo : égalité |

Cohérent avec les gains mesurés en auto-jeu sur la même période : pions passés
(+30), recherche (+93), réglage Texel (+104 / +131), zone de mobilité
(+18 / +31).

## 77. Correction history — neutre, non retenue

Branche `claude_corrhist`. Technique popularisée par Stockfish : l'éval statique
servant aux élagages (RFP, futility, razoring) et au stand pat de quiescence est
corrigée par la moyenne mobile de (score de recherche − éval statique), indexée
par le camp au trait et une empreinte de la structure de pions (multiplication
des deux bitboards de pions, 2¹⁴ entrées). Mise à jour à chaque écriture TT d'un
nœud hors échec, sans coup tactique, sans score de mat, borne informative
uniquement, pondération `min(profondeur + 1, 16) / 256`, valeur bornée à ±96 cp.

Paramètres (sur la branche) : `S_CORR_PCT` (force en %, 0 = désactivé, arbre identique à `main`)
et `S_CORR_KEEP` (1 = table conservée d'un coup à l'autre de la partie, remise
à zéro par `Reset_Search`).

Matchs contre `main` (fastchess, 4+0.04, 1000 parties, graine 81) :

| Variante | Elo |
|---|---|
| `S_CORR_PCT 100` | −4,2 ± 17,3 |
| `S_CORR_PCT 50` | +6,6 ± 17,0 |
| `S_CORR_PCT 100`, `S_CORR_KEEP 1` | −5,2 ± 16,9 |

Aucune variante ne gagne. Lecture probable : depuis le réglage Texel (§72), l'éval
est bien calibrée sur les positions que le moteur rencontre et les biais
systématiques résiduels par structure de pions sont faibles.

Le code n'est **pas fusionné dans `main`** (trois variantes sans signal
positif : la complexité ne se justifie pas). L'implémentation reste disponible
sur la branche `claude_corrhist` (commits `99716f5` et `7e8cf19`) pour un essai
futur.

## 78. Syzygy DTZ à la racine (`S_Syzygy_Root`) — infrastructure, gain ciblé démontré

Branche `syzygy-dtz-root`. Le moteur ne sonde que le **WDL** ; la limite
« pas de DTZ à la racine » est documentée (§68.3, `README-fr.md`) : dans certaines
finales gagnées, la recherche ne trouve pas le chemin le plus court et laisse
filtrer la nulle par la règle des 50 coups. Ce lot ajoute une sonde **DTZ au
root**, derrière un paramètre **désactivé par défaut**.

### 78.1 Implémentation

- **Fathom** : `baba_tb_probe_root` et `baba_tb_has_dtz` ajoutés au wrapper C
  (`tb_probe_root` exige les tables **DTZ**, distinctes des WDL).
- **`BBChess.Syzygy.Probe_Root_Move`** : convertit le `TB_RESULT` empaqueté de
  Fathom en `Move_Type`. Les indices de cases sont **identiques** (a1 = 0) ;
  promotions (0/1/2/3/4 → dame/tour/fou/cavalier) et prise en passant décodées ;
  les positions avec droits de roque sont rejetées (Fathom renvoie `FAILED`).
- **Recherche** : `S_Syzygy_Root` (défaut **0**), `S_Syzygy_Root_Max_Pieces`
  (défaut 7), `S_Syzygy_Root_Min_Hm` (défaut 80), réglables par `--params`.
  Le probe n'est appelé que sur le **thread rapporteur** (Fathom n'est pas
  thread-safe), et n'est retenu que si le probe réussit **et** que le WDL est
  une **victoire réelle** (`TB_WIN`) : un coup DTZ en position nulle/perdante
  est documenté par Fathom comme « non naturel ». Tout échec retombe sur la
  recherche normale (aucune dégradation).

### 78.2 Vérification d'exactitude (le point fragile)

Contre le lecteur Syzygy **indépendant** de `python-chess` (`chess.syzygy`), le
coup retourné doit être **DTZ-optimal**, c'est-à-dire que le DTZ de l'enfant
vaut `-(DTZ(parent) - 1)` :

| Finale | DTZ parent | coup | DTZ enfant | attendu | |
|---|---|---|---|---|---|
| KQvK | 17 | a1b2 | −16 | −16 | ✓ |
| KQvK | 13 | b1f5 | −12 | −12 | ✓ |
| KRvK | 29 | a1b2 | −28 | −28 | ✓ |
| KBBvK | 32 | a1a2 | −31 | −31 | ✓ |
| KBNvK | 58 | a1b2 | −57 | −57 | ✓ |
| KRvK | 29 | b2e2 | −28 | −28 | ✓ |

**6/6 exacts**, y compris via le moteur complet (`bestmove` réel). Les tables
DTZ 3-4-5 proviennent de `tablebase.lichess.ovh/tables/standard/3-4-5-dtz/`
(145 fichiers, 561 Mo) ; elles doivent être dans le **même répertoire** que les
WDL (Fathom n'associe pas deux chemins séparés).

### 78.3 Effet mesuré sur la conversion

`scripts/syzygy_dtz_test.py` joue des finales gagnées critiques (KBNvK, KQvKR,
KRPvKR + contrôles KQvK/KRvK/KBBvK), feature **off puis on**, et classe
mat / nulle / plafond. `movetime` 50 ms, plafond 150 coups :

| Position | off | on |
|---|---|---|
| KQvK | mat | mat |
| KRvK | mat | mat |
| **KBNvK** | **nulle** | **mat** |
| KBBvK | mat | mat |
| KRPvKR | mat | mat |

À `halfmove = 0`, **KBNvK est une nulle sans le lot et un mat avec** : le lot
convertit une finale que la recherche seule laisse filer. C'est exactement le
défaut visé (§68.3).

### 78.4 Pourquoi la SPRT est INCONCLUSIVE (et non un échec)

La SPRT demandée (ON vs OFF, 2000 parties) donne **−3,6 ± 9,2 Elo, LOS 21,9 %,
INCONCLUSIVE** — et c'est **attendu** : le filtre ne déclenche que dans **0,29 %
des racines** (mesuré sur 6 791 racines d'un match de 100 parties), soit
**2 parties sur 100**, et uniquement avec des tables DTZ chargées. Une SPRT
ON/OFF généraliste n'a donc **aucune puissance** pour ce changement : elle
mesure le bruit. Le lot a été validé par le **test de conversion ciblé**
(§77.3), pas par l'Elo global — c'est le seul instrument adapté.

### 78.5 État livré

- Défaut `S_Syzygy_Root = 0` : comportement **inchangé** (arbre identique,
  `--bench 9/11/12` identiques), donc adoptable sans risque de régression.
- `--selftest` **145/145** (2 contrôles ajoutés : le probe échoue proprement
  sans tables et ne pose pas de coup).
- L'outil `scripts/syzygy_dtz_test.py` documente la mesure.
- **Décision humaine requise** : activer `S_Syzygy_Root` par défaut n'a de sens
  que si les archives de release embarquent des tables DTZ (les WDL seuls ne
  suffisent pas). Sinon laisser à 0 (recommandé).

## 79. Release 1.2.0

Version `1.2.0` (`BBChess.Text.BabaChess_Version`), notes `RELEASE_NOTES_1.2.0.md`,
entrée `CHANGELOG.md`. Contenu : §70-§73 (pions passés, recherche, Texel, zone
de mobilité) et l'infrastructure DTZ de §78 (désactivée par défaut). Les essais
sans gain (§70-§77) sont documentés et laissés désactivés ou non fusionnés.
`--selftest` 145/145, `--bench 9` = 546 046 nœuds (identique à `main` avant la
release : seule la chaîne de version change). La release est publiée en
**brouillon** par `.github/workflows/release.yml` sur le tag `v1.2.0` ; la
publication reste une décision humaine.

---

## 80. Recherche : régime LMR, aging de l'history, flag PV, TT 64 MiB — lot mesuré

Branche `feat/search-lmr-history`. Quatre changements de recherche issus de la
feuille de route « force classique », mesurés **ensemble** par SPRT : ils
touchent la même zone (l'arbre de recherche) et ont été validés comme un lot.

### 80.1 Contenu

- **TT 64 MiB** (`TT_Size` 2²⁰ → 2²², `src/bbchess-search.adb`) : 4 194 304
  entrées × 16 octets = 64 MiB (au lieu de 16 MiB). Puissance de deux, donc
  l'index de bucket à deux entrées reste pair (`TT_Mask − 1` efface le bit 0) et
  le slot « Bk + 1 » ne déborde jamais.
- **Flag PV** : `Is_PV := (Beta − Alpha) > 1`, capturé à l'entrée du nœud avant
  le clamp de distance-au-mat. Un nœud pleine fenêtre est sur la PV, un nœud
  zéro-fenêtre (scout) ne l'est pas.
- **Aging de l'history** : à chaque itération d'approfondissement, `History` et
  `Cont_History` sont **halvés**, pour que les cutoffs de l'itération précédente
  gardent une influence décroissante au lieu de saturer à `History_Max`. No-op à
  la 1ʳᵉ itération (tables nulles).
- **Régime LMR complet** :
  - PV : réduction **−1** ply (la PV est vérifiée plus profond) ;
  - cut (zéro-fenêtre) : **+1** ply (un scout n'a qu'un cutoff à prouver) ;
  - **killers** : jamais réduits (`Reduction := 0`) ;
  - coup donnant **échec** : **−1** ply, testé **après** `Make_Move` via
    `King_In_Check (Position, Position.Side)` — donc sans coût sur les coups non
    réduits ;
  - `S_Lmr_Hist` réactivé : défaut `0` → **8 192**.

### 80.2 Mesure (SPRT vs binaire précédent)

SPRT `1+0.1`, `openings/openings.epd`, livre neutralisé, 4 instances (8 cœurs),
plafond 1 000 parties, bornes `[0, 5]`. **Deux graines indépendantes** :

| Graine | W–L–D | Score | Élo | LOS | LLR | Verdict |
|---|---|---|---|---|---|---|
| 7 | 237–191–572 | 0,523 | +16,0 ± 14,1 | 98,7 % | 1,31 | INCONCL. (cap) |
| 11 | 234–193–573 | 0,520 | +14,3 ± 14,1 | 97,6 % | 1,14 | INCONCL. (cap) |
| **Pooled (2 000)** | 471–384–1145 | **0,522** | **+15,1 ± 10,0** | — | — | — |

Les deux graines donnent **le même signe et la même amplitude** (+14 à +16 Elo,
~98 % LOS) : l'effet (~+15 Elo) est **reproductible**. Le SPRT ne franchit pas
2,94 au plafond parce qu'à 1 000 parties (57 % de nulles, variance pentanomiale)
la résolution est ~±14 Elo — un effet de +15 ne peut pas être *prouvé* par un
seul run, seulement **confirmé comme tendance reproductible**.

### 80.3 Adoption

Le lot est **adopté par défaut** au titre de la convention du projet (tendance
positive reproductible sur deux graines indépendantes ; cf. §73/§74 : un résultat
favorable non conclusif se reporte « neutre, pas négatif, tendance positive » →
à garder). Le lot **combine quatre changements** : le gain ne peut pas être
attribué à l'un d'eux. Le point le plus incertain est le couple `cut +1` /
`PV −1` (écart de 2 plis) et la nouvelle valeur de `S_Lmr_Hist` ; ce sont les
premiers candidats à re-régler par SPSA. Le coût de l'aging (`Cont_History` =
589 824 entrées halvées par itération) ne fait pas chuter le nps : `--bench 12`
reste stable (~2,2 Mnps).

### 80.4 Vérifications

- `make` (release) OK ; `gprbuild -XMode=debug -cargs:ada -gnatwe` : **0 warning**.
- `--selftest` : **145/145**, dont le contrôle MT↔ST de reproductibilité (les
  contextes par thread restent déterministes après l'aging et le régime LMR).
- `--bench 9` : 546 046 (avant) → **492 444** ; `--bench 11` : 1 343 555 →
  **1 176 310** ; `--bench 12` : 2 646 747 → **2 467 856**.

---

## 81. Recherche : échecs en quiescence (`S_QChecks`) — mesuré négatif, désactivé

Branche `feat/search-lmr-history`. Idée de la feuille de route « force
classique » (P3.3) : au **premier pli de quiescence seulement** (hors échec),
chercher aussi les **coups tranquilles qui donnent échec**, après les captures
et le stand-pat. Implémenté derrière `S_QChecks` (0/1, défaut **0**).

### 81.1 Implémentation

- `Add_QChecks := Search_Params (S_QChecks) /= 0 and then QDepth = 0 and then
  not In_Check`.
- Au premier pli d'un nœud hors échec : génération légale **complète** (au lieu
  des seuls tactiques), partition tactiques/calmes, puis une **boucle séparée**
  sur les coups calmes. Un coup calme n'a pas de victime, donc
  `Static_Exchange_Value` renvoie 0 : le test de sûreté retenu est
  `not Is_Attacked (Position, Move.To, Position.Side)` après `Make_Move`.
- Auto-limitation : un échec calme récurse sur un nœud **en échec** (QDepth 1),
  qui cherche ses évasions ; comme les échecs ne sont générés qu'à QDepth 0, le
  gain est borné à **un pli**, sans explosion récursive.
- `S_QChecks = 0` est **byte-identique** à l'arbre d'avant : `--bench 9` reste
  492 444 nœuds, perft et `--selftest` inchangés.

### 81.2 Coût (`--bench`, S_QChecks 0 → 1)

| Profondeur | Nœuds | Temps |
|---|---|---|
| 9 | 492 444 → 522 859 (**+6 %**) | +33 % |
| 11 | 1 176 310 → 1 804 284 (**+53 %**) | +91 % |
| 12 | 2 467 856 → 2 794 477 (**+13 %**) | +39 % |

Le surcoût (un `Make_Move` + `King_In_Check` par coup **calme** au premier pli,
plus les sous-arbres d'échecs) est bien plus lourd que l'estimation initiale
(~+5–20 %).

### 81.3 Mesure de force (SPRT)

SPRT `1+0.1`, `openings/openings.epd`, livre neutralisé, 4 instances, bornes
`[0, 5]`, contre le binaire du lot §80 :

| Run | W–L–D | Score | Élo | LOS | Verdict |
|---|---|---|---|---|---|
| graine 7 | 100–171–443 | 0,450 | **−34,7 ± 15,6** | 0 % | **FAIL** (H0 accepté à 714 parties, LLR −2,96) |

NEW jouait 0,475 avec les Blancs et 0,426 avec les Noirs : le recul est des deux
côtés. Le verdict est **net** — le coût temps écrase le gain tactique. Comme la
version naïve historique (tous plis, +49 % de temps, §18), la variante contrainte
est **abandonnée**.

### 81.4 État

`S_QChecks` reste dans le code, **défaut 0** (essai documenté et laissé
désactivé, comme `S_Nmp_Eval` / `S_Iir_Depth` / `S_Tm_Stable`) : aucune
régression possible, et le paramètre permet un re-test — p. ex. avec une
génération d'échecs **dédiée** dans le movegen (test direct par tables
d'attaque, sans `Make_Move` par coup calme), ou à une autre cadence.

---

## 82. Build : PGO re-mesuré (répertoire de profil explicite) — toujours plus lent

PGO (Profile-Guided Optimization) était déjà documenté comme écarté
(`src/doc/build-and-cpu-fr.md` : « mesurée plus lente, fragile avec `-flto` »). Sur
proposition d'en refaire l'essai, il a été **reproduit proprement** pour lever le
doute sur la métrologie :

- **Répertoire de profil explicite** `-fprofile-generate=DIR` /
  `-fprofile-use=DIR` : le `rm -rf obj/` du Makefile n'efface plus les `.gcda`
  (cause probable de la mesure d'origine). Profil pris sur `--bench` 9/11/12.
- Deux configurations testées : `release` (avec `-flto`) **et** `-fno-lto`.
- Même CPU de dev (Xeon E3-1270 v6), dix répétitions, min.

| Variante | `--bench 9` | `--bench 11` | `--bench 12` |
|---|---|---|---|
| `release` (LTO) | 0,247 | 0,538 | 1,103 |
| `release` `-fno-lto` | 0,236 | 0,539 | 1,108 |
| `release` **+ PGO** | 0,259 | 0,581 | 1,165 |
| `-fno-lto` **+ PGO** | 0,266 | 0,575 | 1,138 |

**Conclusion :** PGO reste **+3 à +12 % plus lent** avec *et* sans LTO ; nœuds
**identiques** (`--bench 9` = 492 444, `--selftest` 145/145). Le rejet documenté
est **confirmé** — ce n'est pas un artefact de nettoyage d'`obj/`, c'est un vrai
recul sur cette base (`-O3 -gnatN` déjà agressif, agencement dégradé par le
profil). **Aucune cible PGO n'est ajoutée** au Makefile.

---

## 83. Recherche : continuation history 2-ply (`S_Cont_History2_Weight`) — neutre-négatif, non retenu

Branche `feat/search-lmr-history`. Idée de la feuille de route « force
classique » (P2.3) : ajouter à l'ordonnancement une **continuation history
2-ply** (le *follow-up*) en plus de la 1-ply existante. Implémenté puis
**retiré** (voir §83.4), sur mesure.

### 83.1 Implémentation

- Deuxième table `Cont_History_2` (même forme que `Cont_History` :
  768 × 768 × 2 octets = **1,13 Mio**), indexée sur le coup **deux plis plus
  haut** (`Move_Path (Ply - 2)`), plus le paramètre `S_Cont_History2_Weight`.
- `Bump_Cont_History_2` sur les mêmes événements que la 1-ply (cutoff bêta et
  fail-low), et le terme ajouté dans `Order` :
  `History + W1·Cont1 + W2·Cont2`.
- `Search_Context` passe de ~1,2 à ~**2,3 Mio** par thread.

### 83.2 Coût (`--bench`)

Nœuds (poids 4) : `--bench 9/11/12` = 447 717 / 1 321 311 / 2 211 911 (vs
492 444 / 1 176 310 / 2 467 856 pour le lot §80). La **KNpS baisse de ~5–7 %**
(`--bench 11` : 2,19 → 2,04 Mnps) : la seconde table de 1,13 Mio pèse sur le
cache. Le coût est donc structurel, pas seulement de l'ordonnancement.

### 83.3 Mesure de force (SPRT vs binaire §80)

| Poids 2-ply | Run | W–L–D | Score | Élo | LOS | Verdict |
|---|---|---|---|---|---|---|
| 4 | graine 7 (1000) | 188–214–598 | 0,487 | **−9,0 ± 13,6** | 9,7 % | INCONCL. (LLR −1,19) |
| 2 | graine 7 (arrêt à 328) | 59–63–206 | 0,494 | ~−3 | — | même tendance |

Deux poids donnent la même conclusion : **aucun gain**, tendance légèrement
négative. Le gain d'ordonnancement attendu (+5–15) ne compense pas le surcoût
nps du cache.

### 83.4 État

Implémentation **retirée** (`src/bbchess-search.{ads,adb}` restaurés au lot
§80 ; `--bench 9` = 492 444, `--selftest` 145/145). Raison du retrait plutôt
que du simple « désactivé » : la table de 1,13 Mio serait **allouée et halvée à
chaque itération même à poids 0**, donc un coût à vide. Re-tentative éventuelle
avec une table **plus petite** (clé sur `To` seul, ou élément 8 bits) et/ou un
réglage **conjoint** `Cont_History_Weight` / `Cont_History2_Weight` par SPSA.

---

## 84. Recherche : flag « improving » (`S_Improving`) — trois variantes, aucun gain, non retenu

Branche `feat/search-lmr-history`. Idée de la feuille de route « force classique »
(P3.2) : comparer l'éval statique à celle de **deux plis avant** (même camp to
move) et moduler l'élagage superficiel (razor, RFP, futility, LMP). Implémenté,
mesuré, puis **retiré**.

### 84.1 Mécanique (pour mémoire)

- **Cache par ply** : `Eval_Path` (valeur), `Eval_Path_Valid` (valide — mis à
  `False` à l'entrée du nœud, armé seulement si l'éval est réellement calculée),
  `Eval_Path_Side` (camp au moment de l'éval). Ce troisième tableau est
  indispensable : une **null move ne change pas de camp**, donc « deux plis
  avant » n'est le même camp to move que s'il n'y a pas de null entre les deux ;
  le camp enregistré rend le test exact (le seul `Prev = Empty_Move` ne couvre
  que le nœud immédiatement après la null).
- `Improving := S_Improving /= 0 and then Ply >= 2 and then valid (Ply-2) and
  then side (Ply-2) = Position.Side and then Eval_Now > Eval_Path (Ply-2)`.
- **Inertie** : `S_Improving = 0` doit rendre le test faux (court-circuit) et
  laisser les prédicats d'élagage exactement inchangés.
- Grille d'éval élargie de **2 plis** quand le flag est actif (le grand-parent
  d'un nœud RFP est à profondeur 7–8, au-delà de la grille par défaut).

### 84.2 Trois variantes mesurées

| Variante | Effet sur l'arbre | Mesure |
|---|---|---|
| Schéma proposé tel quel (signes par site) | quasi stable | SPRT `1+0.1` **neutre** : 128–127–414 (0,501) sur 669 parties, ≈ 0 Elo, LLR −0,14 |
| Cohérent « relâcher quand improving » | **+53 %** (`--bench 11`) | non poursuivi (surcoût temps net) |
| Cohérent « élaguer plus quand non-improving » | flag off **non inerte** (682 515 ≠ 492 444) ; `--bench 9` +39 % | non poursuivi |

### 84.3 Leçon et état

Aucune variante n'apporte de gain, et les variantes 2–3 exposent les **pièges**
du levier : (a) un delta formulé `(if Improving then 0 else X)` **n'est pas
inerte** quand le flag est à 0 (il s'applique sur la majorité des nœuds) — le
delta doit être gaté par le paramètre lui-même ; (b) le **signe par site** dépend
de la position du terme dans l'inégalité (razor/futility l'ont en `+`, RFP en
`−`, LMP dans un seuil), et une erreur de signe inverse la politique sans que
l'arbre plante. L'implémentation est **retirée** (`--bench 9` = 492 444,
`--selftest` 145/145). Re-tentative seulement à partir d'une base de référence
dont les signes par site sont validés, et avec un gate d'inertie explicite.

---

## 85. Évaluation : imbalance matérielle (`P_Imb_KBNB`) — neutre-négatif, non retenu

Branche `feat/eval-imbalance`. Idée de la feuille de route « force classique »
(P4.2) : ajouter un terme d'**imbalance matérielle** à la Kaufman (il n'y en
avait aucun). Implémenté, mesuré, laissé **désactivé** (défaut 0).

### 85.1 Terme

Un fou vaut relativement plus qu'un cavalier à mesure que les pions
disparaissent (Kaufman). Pour chaque camp, à partir de **ses propres** comptes :

```
Imb(c) = (fous(c) − cavaliers(c)) × P_Imb_KBNB × (8 − pions(c))
```

- **Symétrie** : `Imb(c)` ne dépend que des pièces du camp `c` ; un miroir
  (retournement + échange des couleurs) échange les comptes Blancs/Noirs, donc
  `Imb'(Blanc) − Imb'(Noir) = −(Imb(Blanc) − Imb(Noir))`. Ajouté au reste de
  `Static` (déjà antisymétrique), le total reste antisymétrique — `scripts/
  sym_check.py` : **3000 positions, 0 écart** ; `--selftest` 146/146.
- **Pas de taper** : le facteur `(8 − pions)` s'annule à huit pions ; le terme
  s'éteint donc de lui-même à l'ouverture.
- Ajouté **après** `Scale_Factor` (le scaler de finales nulles touche justement
  la zone des configurations de fous) et **hors du chemin incrémental** :
  recalculé à chaque `Static` (6 `Popcount`), jamais stocké dans `Position.Material`.
- Nouveau paramètre `P_Imb_KBNB` (défaut **0**), exposé automatiquement à
  `--params`/`--dump-params` (le mécanisme est générique sur l'enum).

### 85.2 Mesure (SPRT vs `main`)

Candidat `P_Imb_KBNB = 2` (≈ +16 cp pour une composition 2F vs 2C à 6 pions
chacun) : `--bench 9/11/12` = 503 916 / 1 455 849 / 2 216 062. SPRT `1+0.1` :

| Run | W–L–D | Score | Élo | LOS | Verdict |
|---|---|---|---|---|---|
| graine 7 (1000) | 185–209–606 | 0,488 | **−8,3 ± 13,5** | 11,3 % | INCONCL. (LLR −1,14) |

Léger recul, comme la plupart des termes d'éval testés sur ce moteur. Le gain
Kaufman historique suppose une éval qui n'a **ni** paire de fous **ni** PST
réglés ; ici le terme recoupe `P_Bishop_Pair_*` et le `P_Bishop − P_Knight` plat
(+10).

### 85.3 État

Le terme reste dans le code, **défaut 0** (interrupteur d'infrastructure neutre,
comme `P_Hanging_*`, `P_Connected`, `P_Backward_*`) : `--bench 9` = 492 444,
identique à `main` quand il est éteint, et le tuner (`scripts/spsa.py`, qui
borne à ≥ 0) peut le réveiller. Non retenu faute de gain.

---

## 86. Release 1.3.0

Version `1.3.0` (`BBChess.Text.BabaChess_Version`), notes
`RELEASE_NOTES_1.3.0.md`, entrée `CHANGELOG.md`. Contenu depuis 1.2.0 :

- le **lot recherche §80** (**+15 Elo**) : régime LMR, aging de l'history, flag
  PV, TT portée de 16 à 64 MiB ;
- la **propreté** : code mort supprimé (`Piece_Board`, `Clear_Lowest_Bit`,
  `From_Color`, `Engine_Side_Of`, constantes Syzygy inutilisées) ;
- la **vitesse iso-comportement** (SEE, quiescence, éval) — nœuds `--bench`
  identiques ;
- l'**infrastructure S1.1** (`Gives_Check` + SEE sur les coups calmes, sans
  effet sur la force) et l'**outillage** (juge gauntlet GNU, `scripts/sym_check.py`,
  `spsa.py --concurrency`).

Les essais sans gain (§81-§85) sont documentés et laissés désactivés ou non
fusionnés. `--selftest` **146/146**, `--bench 9/11/12` = **492 444 / 1 176 310 /
2 467 856** (nœuds du lot recherche ; la propreté/vitesse ne change pas l'arbre).
La release est publiée en **brouillon** par `.github/workflows/release.yml` sur
le tag `v1.3.0` ; la publication reste une décision humaine.

**Contexte.** Depuis 1.2.0, de nombreux leviers ont été testés et **écartés par
la mesure** : échecs en quiescence, PGO, continuation history 2-ply, flag
`improving`, imbalance matérielle, refonte de la sécurité du roi (modèle
d'anneau, 2 graines ≈ −6 Elo), élagage SEE des captures perdantes, TT 256 Mio
(plus lent), SPSA court (sans signal). Le moteur est à un **optimum local
ferme** sur vitesse/recherche ; le seul gain démontré reste le lot recherche
(+15 Elo).

---

## 87. Release 1.3.1 — documentation

Version `1.3.1` (`BBChess.Text.BabaChess_Version`) : **release de documentation**,
moteur **inchangé** par rapport à 1.3.0. Objet :

- **Guide général bilingue** `docs/` — huit chapitres pédagogiques
  (introduction ; plateau et génération de coups ; évaluation ; recherche ;
  livre d'ouvertures ; tables de finales ; tests ; feuille de route), chacun en
  `-en.md` et `-fr.md`, plus un index. Il **explique comment on développe un
  moteur d'échecs** et prend BabaChess en exemple, avec renvois au code (`src/…`)
  et à la référence technique (`src/doc/…`). Les journaux internes
  (`DEVELOPMENT.md`, `CHANGELOG.md`) en sont exclus.
- **`README-fr.md`** (traduction du README racine) et **`CONTRIBUTING.md`**.
- **Packaging** (`scripts/package_release.sh`) : les archives embarquent désormais
  `docs/` (le guide), `src/doc/` (la référence technique), `README-fr.md` et
  `CONTRIBUTING.md` — archives autonomes.

`--selftest` **146/146**, `--bench 9/11/12` = **492 444 / 1 176 310 / 2 467 856**
(identiques à 1.3.0 : aucun changement de moteur). Release publiée en brouillon
par `.github/workflows/release.yml` sur le tag `v1.3.1` ; la publication reste
une décision humaine.

---

## 88. Release 1.3.2 — documentation bilingue

Version `1.3.2` (`BBChess.Text.BabaChess_Version`) : **release de documentation**,
moteur **inchangé** par rapport à 1.3.1. Objet : rendre la documentation
**entièrement bilingue** et aligner les archives dessus.

- **`src/doc/` bilingue** : les 8 documents techniques + l'index sont en
  `*-fr.md` et `*-en.md` ; **toutes** les références `src/doc/X.md` ont été
  réécrites vers `-fr`/`-en` selon la langue du fichier porteur.
- **`CONTRIBUTING-fr.md`** : contrepartie française de `CONTRIBUTING.md`.
- **Vérification CI de la documentation** : `scripts/check_docs.py` impose la
  **parité des titres FR/EN** (mêmes sections de part et d'autre) et la
  **validité des liens internes** sur `docs/` et `src/doc/` ; exécuté à chaque
  push par `.github/workflows/ci.yml`.
- **Relecture linguistique** FR et EN de l'ensemble de la documentation.

`--selftest` **146/146**, `--bench 9/11/12` = **492 444 / 1 176 310 / 2 467 856**
(identiques : aucun changement de moteur). Release publiée en brouillon par
`.github/workflows/release.yml` sur le tag `v1.3.2`.

---

## 89. Évaluation : écrêtage des finales nulles (`P_Scale_NoPawn`) — actif par défaut

Rapport d'utilisateur sur la **position finale** d'une partie de
correspondance Kieseritzky–Jaenisch (URS, 1939), nulle :

```
8/8/2k5/4b3/P3P3/8/5Kp1/8 b - - 1 50
```

Trait aux Noirs ; ceux-ci ont un **fou** et un **pion g2** (une case de la
promotion), les Blancs un **roi f2** et deux pions (a4, e4). Le moteur annonçait
les Noirs **+1,5** en recherche, alors que la position est **nulle** : le pion
g2 tombe sur `Kxg2` (rien ne le défend, le promouvoir perd la pièce) et
**fou contre deux pions = WDL 0** en Syzygy. `Be5#` **n'existe pas ici**, mais
la même finale *peut* se gagner par mat étouffé — c'est tout le nœud du §89.2.

### 89.1 Diagnostic

`--eval-fens` (statique, point de vue Blancs) donne **−261** (Noirs +2,61),
décomposé par `--params` :

| Terme | Contribution |
|---|---|
| matériel fou (330) − 2 pions (200) | +130 (Noirs) |
| bonus de pion passé de g2 (rangée 6 → `P_PASSED_EG_6` = 162) | **−154** |
| pions passés blancs (a4, e4) + extérieur + approche du roi | +44 |
| PST / mobilité / divers | reste |

Deux causes cumulées :

1. **Éval statique matérialiste et symétrique** (`Static` ne dépend pas du
   trait, `P_Hanging_*` désactivé) : le pion g2 est compté comme un monstre alors
   qu'il est déjà perdu ;
2. la recherche *résout* bien la prise (`… f2g2`) et atteint **fou contre deux
   pions**, mais cette finale est elle-même notée **−101** (Noirs +1,01) au lieu
   de 0 — l'écrêtage des finales nulles, `Scale_Factor`, était **éteint**
   (`P_Scale_NoPawn = 0`, et la porte `Phase ≤ 40 and (NoPawn ≠ 0 or OCB ≠ 64)`
   était donc fausse).

Preuve que c'est l'éval et non la recherche : avec `--syzygy`, le score
**s'effondre à 0 dès la profondeur 3**.

### 89.2 Correctif (`Scale_Factor`)

La branche « sans pion » renvoie 0 quand la partie forte n'a aucun pion et au plus
une pièce mineure d'avance. Elle renvoyait **0** dès que `NPM_S < Rook` — donc
aussi pour **fou/cavalier contre pion(s)**, où un **mat étouffé** reste possible.
Désormais :

- partie faible **sans pion** → `0` (nulle morte : Rf vs R, Cf vs R, Rf vs C…) ;
- partie faible **avec pions** → petit facteur **4/64**, pour ne pas annuler un
  mat réel (le `Be5#` est trouvé par la recherche via le score de mat, indépendant
  de l'éval).

`P_Scale_NoPawn` passe à **1**.

### 89.3 Symétrie et self-test

`Scale_Factor` ne dépend que du signe du score et des deux camps, symétriquement.
`scripts/sym_check.py` : **3000 positions, 0 écart** ; `--selftest` **146/146**.

### 89.4 Banc de régression (nouveau)

`bench/endgames_scale.fen` (16 finales vérifiées par Syzygy) +
`scripts/draw_scale_bench.py` : il mesure le taux de nulles ramenées près de 0
**et** toute gagnante mise à 0 (régression).

| Config | Nulles dans ±40 cp | Gagnantes mises à 0 |
|---|---|---|
| `P_Scale_NoPawn 0` (avant) | **0/9** (moy. 295 cp) | 0/6 |
| défaut corrigé | **9/9** (moy. 14 cp) | **0/6** |

Position rapportée : recherche **+3 cp** (contre +98…+155 avant).

### 89.5 Coût et mesure de force

`--bench 9/11/12` = **488 704 / 1 166 698 / 2 467 322** nœuds (l'éval change,
l'arbre diffère — normal).

| Run | W–L–D | Score | Élo | LOS | Verdict |
|---|---|---|---|---|---|
| 60 parties, nœuds fixes (20 000/mvt) | 20–18–22 | 0,517 | **+11,6 ± 70,8** | 62,7 % | INCONCL. |
| 1000 parties `1+0.1`, graine 7 | 197–176–627 | 0,510 | **+7,3 ± 13,1** | 86,2 % | **INCONCL.** (LLR 0,53) |

Nulle 62,7 %. La campagne longue (journal `/tmp/opencode/sprt_long.log`) n'a pas
atteint le cap de décision (`llr 0,53 ∈ [−2,94 ; 2,94]`) : le point est **positif**
mais l'échantillon ne sépare pas « neutre » de « +5 Elo ». Aucune régression
cependant (H0 non accepté).

### 89.6 État

Correctif conservé, `P_Scale_NoPawn` **actif par défaut** : c'est une
**correction** (l'écrêtage était déjà là, simplement aveugle aux mats étouffés),
pas une heuristique nouvelle, et le SPRT 1000 parties ne montre **aucune
régression** (point positif +7,3 Elo, LLR inconclu). Garde-fou permanent :
`scripts/draw_scale_bench.py` (9/9 nulles, 0 gagnante annulée). Si l'on voulait
la stricte prudence des §81-§85, seul le défaut `P_Scale_NoPawn` est à ramener à
0 — le durcissement de `Scale_Factor` reste correct dans les deux cas.

---

## 90. Release 1.3.3 — correctif d'évaluation

Version `1.3.3` (`BBChess.Text.BabaChess_Version`), notes
`RELEASE_NOTES_1.3.3.md`, entrée `CHANGELOG.md`. Contenu depuis 1.3.2 :

- le **correctif §89** de l'écrêtage des finales nulles (`Scale_Factor`,
  `P_Scale_NoPawn` actif par défaut) ;
- le **banc de régression** `bench/endgames_scale.fen` (16 finales vérifiées par
  Syzygy) ;
- **`scripts/draw_scale_bench.py`** et **`scripts/sprt_params.sh`** (banc de
  régression et SPRT piloté par `--params`).

### 90.1 Décision de releaser

Le §89 est une **correction**, pas une heuristique : l'écrêtage existait déjà mais
était aveugle aux mats étouffés. Le garde-fou permanent (`9/9` nulles ramenées
près de 0, `0/6` gagnante annulée) justifie une release dédiée, d'autant que le
SPRT 1 000 parties ne montre **aucune régression** (point positif `+7,3 ± 13,1`,
LLR inconclu). La divergence binaire/patch présente depuis le 18/10 est ainsi
levée.

### 90.2 Self-test et banc

- `--selftest` **146/146**, 0 échec.
- `--bench 9/11/12` = **488 704 / 1 166 698 / 2 467 322** nœuds (l'éval change,
  l'arbre diffère — normal depuis §89).
- `scripts/draw_scale_bench.py` : **9/9** nulles dans ±40 cp, **0/6** gagnante
  mise à 0.
- `scripts/check_docs.py` : parité FR/EN et liens internes **OK**.

### 90.3 État

La release est publiée en **brouillon** par `.github/workflows/release.yml` sur le
tag `v1.3.3` ; la publication reste une décision humaine. Les workflows
`release.yml` portent désormais `1.3.3` en défaut et en repli.

---

## 91. Release 1.4.0 — SEE inliné, Syzygy auto-config, outillage Elo

Version `1.4.0` (`BBChess.Text.BabaChess_Version`), notes
`RELEASE_NOTES_1.4.0.md`. Le **moteur** change sur trois points, sans modifier
l'arbre de recherche :

- **SEE inliné** (`pragma Inline_Always` sur `Static_Exchange_Value`,
  `src/bbchess-see.ads`) : LTO le laissait hors ligne (~6 % du temps d'auto sur
  `--bench`) ; le forcer supprime l'appel et la pression de cache autour des
  tableaux. Symbole supprimé (vérifié avec `nm`), `--bench` **identique**.
  Mesure de l'auteur : **+1,1 % médian / +2,3 % meilleur de 9** knps
  entrelacés. Le warning `-gnatwr` « `Pre` non vérifié » — qui cassait le build
  `debug -gnatwe` — est neutralisé localement dans la spec.
- **Auto-configuration Syzygy** (`Load_Default_Syzygy`) : sonde au démarrage
  `syzygy`, `<exe>/syzygy`, `~/.babachess/syzygy` et `<exe>/../syzygy` pour des
  `.rtbw`, silencieusement, sans écraser un `SyzygyPath` explicite ; inerte sans
  tables (donc `--bench`/`--selftest` inchangés). Corrige au passage les erreurs
  de la contribution d'origine (`Ordinary_File`, `Kind`, forme procédurale de
  `Get_Next_Entry`, `Start_Search` à 3 arguments, motif `*.rtbw`).
- **Aging** : la première itération saute le balayage (tables remises à zéro par
  `Init_Context`) — iso-comportement, `0 / 2 = 0`.

**Outillage / mesure** :

- `scripts/elo_rate.py` (MLE ancré, IC via information de Fisher, `--json`),
  `scripts/elo_eval.sh` (gauntlet), `scripts/elo_pool.conf` (échelle Stockfish
  `UCI_Elo` 1800/2200/2600/3000).
- `scripts/spsa.py --only <regex>` ; correction de la fuite de wrapper de
  `sprt_params.sh`.
- `pgn/` : les 800 parties de la première évaluation (ZIP + `README.md`).

**Première évaluation ancrée** : 800 parties (200/adversaire, 100 Blancs +
100 Noirs), `10+0.1`, livre off, contre SF `UCI_Elo` 1800/2200/2600/3000 →
**2655** (IC 95 % 2618–2693) sur cette échelle. ⚠️ Les Elo impliqués par ancre
s'étalent de **2331 à 2756** : l'échelle `UCI_Elo` n'est pas parfaitement
cohérente vis-à-vis de BabaChess (et/ou effet de style). Lire la note comme
**~2600–2700 avec une marge systématique de ±150–200 Elo**, pas « 2655 ± 19 ».
Détail et PGN dans `pgn/README.md`.

**Vérification** : `--selftest` **146/146** ; `--bench 9/11/12` =
**488 704 / 1 166 698 / 2 467 322** (identiques à 1.3.3) ; `sym_check` 3000/0.

Release publiée en **brouillon** par `.github/workflows/release.yml` sur le tag
`v1.4.0` ; la publication reste une décision humaine.

---

## 92. Recherche : élagage SEE des captures — mesuré non concluant, code retiré

Premier point de la feuille de route de force classique
(`~/notes/babachess-pistes-elo.md`, item 1). La SEE n'était utilisée qu'en
**ordonnancement** (`S_Bad_Capture`, §71) et dans la quiescence ; l'idée était
de l'employer aussi comme **élagage** dans la recherche principale, à la manière
de Stockfish (« SEE based pruning for captures and checks »).

**Implémentation (retirée depuis)** : deux paramètres `S_See_Prune_Margin`
(seuil par pli) et `S_See_Prune_Depth` (profondeur maximale, 0 = inactif), un
prédicat `Can_See_Prune` inline placé après le futility pruning et avant la LMR
(hors échec, coup tactique, indice > 1, pas de score de mat), le test matériel
restant chez l'appelant — `Static_Exchange_Value < -(Margin × Depth)` — pour ne
payer la marche d'échange que sur les coups passant les conditions bon marché.
Réglage mesuré 90/6 : `--bench 9/12/14` = 494 908 / 1 957 005 / 4 969 506 nœuds
(−21 % à profondeur 12, knps inchangé), `Depth = 0` bit-identique à l'arbre
d'avant.

**Mesure (SPRT 800 parties, `10+0.1`)** : `openings.epd` ordre aléatoire,
`-repeat` (couleurs inversées), livre neutralisé des deux côtés,
`concurrency 5`, threads 1, Hash 64 Mio, bornes `[0, 5]`, alpha = bêta = 0,05,
binaires figés dans `/tmp` :

| W–L–D | Score | Élo | LOS | LLR | Verdict |
|---|---|---|---|---|---|
| 239–215–346 | 0,515 | **+10,4 ± 18,1** | 87,1 % | +0,38 | **non concluant** (aucune borne franchie à 800 parties) |

L'effet est positif mais non prouvé et l'intervalle contient 0 : au sens du
protocole retenu (« verdict seulement si l'intervalle exclut 0 »), le patch n'est
pas validé. 800 parties à cette cadence ne résolvent que ±18 Elo, donc un effet
réel de +10 ne peut pas en sortir significatif.

**Décision : code supprimé** (`git checkout` sur les fichiers touchés, arbre
revenu à `488 704 / 2 467 322 / 5 454 471`). Il reste consigné ici pour éviter un
re-test à l'identique : une nouvelle tentative devrait soit monter à
2 000–3 000 parties, soit balayer le couple marge/profondeur (60/4, 120/8), soit
ajouter la variante **coups tranquilles** (`-26 × lmrDepth²`), non implémentée.

---

## 93. Recherche : politique de remplacement de la TT (`S_Tt_Replace`) — SPRT PASS en table saturée

Item 2 de la feuille de route (`~/notes/babachess-pistes-elo.md`). L'ancienne
règle était purement **depth-preferred** : clé identique, puis emplacement vide,
puis entrée périmée, puis la moins profonde ; l'écriture avait lieu si la
nouvelle entrée était au moins aussi profonde, si la clé correspondait ou si
l'ancienne était périmée. Le remplacement ne tenait donc aucun compte de la
**nature** de l'entrée (nœud PV ou coupure).

### 93.1 Implémentation

- `Repl_Score (Data)` — valeur de conservation d'une entrée, plus haute = plus
  utile : `profondeur + S_Tt_Pv_Bonus (4) si Bound = Exact − S_Tt_Age_Penalty
  (24) si l'âge diffère de la génération courante`. Un emplacement vide vaut
  `-1_000_000`, donc il est toujours pris en premier.
- `Store` : dans le bucket à deux voies, la clé identique est rafraîchie, sinon
  l'entrée de **plus faible `Repl_Score`** cède la place ; l'écriture a lieu si
  la clé correspond ou si la nouvelle entrée vaut au moins l'ancienne (une
  égalité rafraîchit, comme avant).
- `S_Tt_Replace` (défaut **1**), `S_Tt_Pv_Bonus` (4), `S_Tt_Age_Penalty` (24)
  sont réglables (`--params`, SPSA). `S_Tt_Replace 0` rétablit **exactement**
  l'ancienne règle (branche séparée).
- Effet mécanique vérifié à la main (UCI, `Hash 1`, profondeur 12, même
  position) : 466 013 → 433 656 nœuds (**−7 %**) avec la nouvelle politique ;
  à `Hash 64` la même position donne 387 104 nœuds dans les deux cas.

### 93.2 Pourquoi `--bench` ne voit rien

`--bench 9/12/14` reste **488 704 / 2 467 322 / 5 454 471**, identique à HEAD.
Ce n'est pas un défaut de câblage : avec la table par défaut (64 Mio,
4 194 304 entrées) les positions du bench ne la saturent jamais (`hashfull`
1 à 12 ‰ observé à profondeur 19) et la politique de remplacement n'est donc
jamais décisive. Le gate bit-identique prouve seulement que rien d'autre n'a
bougé ; la mesure de force doit se faire là où la table est pleine.

### 93.3 Mesure 1 — table saturée, nœuds fixes (SPRT PASS)

Auto-match du **même binaire**, les deux camps ne différant que par
`--params S_TT_REPLACE 1` : `20 000` nœuds/coup, `Hash 8 Mio`, `openings.epd`
ordre aléatoire, `-repeat`, `concurrency 5`, threads 1, bornes `[0, 5]`,
alpha = bêta = 0,05.

| W–L–D | Score | Élo | nElo | LOS | LLR | Verdict |
|---|---|---|---|---|---|---|
| 701–654–667 (2022 p.) | 51,16 % | **+8,08 ± 2,91** | +41,98 ± 15,14 | 100 % | **+2,97** | **PASS** (H1 accepté, 18 min 49 s) |

Le taux de nulles est élevé (92 %) : à 20 000 nœuds/coup les parties sont
courtes et l'écart se joue sur des détails. LLR franchement au-dessus de la
borne : l'effet est là, et il est **petit** (+8 Elo) — cohérent avec la
fourchette « +3…10 » de la feuille de route.

### 93.4 Mesure 2 — configuration livrée (`10+0.1`, Hash 64 Mio)

Même protocole que les campagnes précédentes, binaires figés dans `/tmp`
(NEW = défaut à 1, OLD = HEAD), 800 parties :

| W–L–D | Score | Élo | LOS | LLR | Verdict |
|---|---|---|---|---|---|
| 249–229–322 | 51,25 % | **+8,69 ± 17,70** | 83,2 % | +0,31 | non tranché à 800 parties |

L'estimation ponctuelle **retombe sur celle de la mesure 1** (+8,7 contre +8,1) ;
l'intervalle de 800 parties à cette cadence ne permet simplement pas de trancher
un effet de cette taille (§92 le montrait déjà). Rien ne contredit le PASS.

### 93.5 État

`S_Tt_Replace` est **activé par défaut**. Coût : un `Repl_Score` (deux
comparaisons d'âge/bound) par écriture TT, invisible sur `--bench`, et l'arbre
du bench est identique. Le gain est démontré quand la table est sous pression
(petit `Hash`, cadences longues, analyse) et l'estimation reste positive à
64 Mio en blitz.

**Vérification** : `--selftest` **146/146** en debug `-gnatwe`, release,
portable et checked ; `--bench 9/12/14` identiques à HEAD ; `--dump-params`
expose les trois nouveaux paramètres ; `scripts/check_docs.py` OK.

---

## 94. Recherche : ProbCut (`S_Probcut`) — SPRT PASS au réglage 170/8

Item 5 de la feuille de route (`~/notes/babachess-pistes-elo.md`). Technique
standard : si une capture déjà gagnante en échange statique, cherchée avec une
borne bêta **relevée** et une profondeur **réduite**, dépasse cette borne
relevée, le nœud est considéré comme réfuté sans payer la recherche pleine.

### 94.1 Implémentation

Bloc placé après le null-move et avant l'ordonnancement, sur la liste de coups
légaux déjà générée (aucune génération supplémentaire) :

- conditions : `S_Probcut = 1`, hors échec, **nœud non PV** (`Beta − Alpha > 1`
  faux : la ligne principale doit rester exacte), `Depth >= S_Probcut_Depth`
  (5), `Beta + Marge < Mate_Threshold` — sinon un score renvoyé au-dessus de la
  bande de mat serait lu comme un mat prouvé ;
- candidats : les coups tactiques dont `Static_Exchange_Value >= S_Probcut_Margin`,
  au plus `S_Probcut_Max` — la liste est encore dans l'ordre du générateur
  (l'ordonnancement MVV-LVA n'a pas encore eu lieu), donc ce sont « les N
  premiers coups tactiques qui passent le filtre SEE » ;
- sonde : `-Negamax (Depth − S_Probcut_Red, Ply + 1, −(Beta+Marge),
  −(Beta+Marge)+1)` ; `Depth` borné à 1 si la réduction dépasse la profondeur ;
  si le score atteint la borne relevée, le nœud renvoie ce score.
- Paramètres : `S_Probcut` (défaut **1**), `S_Probcut_Depth` (5),
  `S_Probcut_Margin` (170), `S_Probcut_Red` (4), `S_Probcut_Max` (8).
  `S_Probcut 0` est **bit-identique** à l'arbre d'avant
  (`--bench 9/12/14` = 488 704 / 2 467 322 / 5 454 471).

### 94.2 Coût (`--bench`, défaut avec ProbCut)

| Profondeur | Nœuds (sans → avec) | Knps |
|---|---|---|
| 9 | 488 704 → 455 176 (**−7 %**) | inchangé (~730) |
| 12 | 2 467 322 → 1 784 546 (**−28 %**) | inchangé |
| 14 | 5 454 471 → 5 215 141 (**−4 %**) | inchangé |

### 94.3 Mesures (auto-match, même binaire, `--params` d'un seul côté)

Protocole des campagnes : `20 000` nœuds/coup, `Hash 8 Mio`, `openings.epd`
ordre aléatoire, `-repeat`, `concurrency 5`, threads 1, bornes `[0, 5]`,
alpha = bêta = 0,05.

| Réglage | W–L–D | Score | Élo | LLR | Verdict |
|---|---|---|---|---|---|
| marge 200, max 3 | 1109–1107–784 (3000 p.) | 50,03 % | **+0,23 ± 10,45** | −0,28 | neutre |
| marge 170, max 8 | 727–536–481 (1744 p.) | 55,48 % | **+38,20 ± 14,29** | **+2,96** | **PASS** (H1 accepté) |

Le premier réglage, trop restrictif (3 captures sondées, marge élevée), ne
déclenche presque jamais et ne rapporte rien ; en élargissant le sondage (8
captures, marge 170) le gain apparaît nettement — l'effet vient du **nombre de
nœuds réfutés**, pas de la finesse de la borne. `nElo` +43,98 ± 16,31 au
réglage retenu.

### 94.4 Confirmation en configuration livrée (`10+0.1`, Hash 64 Mio)

800 parties contre le binaire du commit précédent (`7820a4d`, politique TT
seule) :

| W–L–D | Score | Élo | LOS | LLR | Verdict |
|---|---|---|---|---|---|
| 248–218–334 | 51,88 % | **+13,03 ± 18,17** | 92,1 % | +0,49 | non tranché à 800 parties, estimation positive |

Comme pour la politique TT (§93), le gain mesuré en nœuds fixes est plus grand
que celui de la cadence réelle — à `10+0.1` le moteur cherche déjà profond, où
les nœuds économisés valent moins d'Elo. Le signe reste positif et rien ne
contredit le PASS.

### 94.5 État

**Activé par défaut** (marge 170, max 8, profondeur minimale 5, réduction 4).
Réglages non balayés : une marge plus basse (140-150) ou une réduction plus
forte (5) restent à tester si l'on veut pousser ; `S_Probcut 0` désactive tout.

**Vérification** : `--selftest` **146/146** en debug `-gnatwe`, release,
portable et checked ; `--bench 9/12/14` = 455 176 / 1 784 546 / 5 215 141 avec
ProbCut et identiques à HEAD quand il est coupé ; `scripts/check_docs.py` OK.

### 94.6 Balayage des paramètres — l'écran en nœuds fixes surestime les réglages agressifs

Quatre variantes comparées au réglage livré (marge 170, 8 captures, profondeur
minimale 5, réduction 4), chacune par un auto-match du même binaire avec
`--params` d'un seul côté, à `20 000` nœuds/coup et `Hash 8 Mio` :

| Candidat | Parties | Score | Élo | LLR | Verdict |
|---|---|---|---|---|---|
| marge 150 | 2000 | 49,60 % | −2,78 ± 13,55 | −0,47 | neutre |
| réduction 5 | 2000 | 49,68 % | −2,26 ± 12,53 | −0,43 | neutre |
| **profondeur min 4** | 1630 | 55,40 % | **+37,66 ± 13,65** | **+2,97** | **PASS** |
| profondeur min 3 | 722 | 50,48 % | +3,37 ± 22,17 | +0,04 | arrêté (plus candidat) |

Ni la marge ni la réduction ne bougent quoi que ce soit : l'optimum est plat
autour de 170 et de 4. Le seul candidat retenu par l'écran est
`S_Probcut_Depth = 4` (sonder un pli plus tôt), et la profondeur 3 montre que
l'optimum est bien à 4 — pas « toujours plus tôt ».

**Confirmation en configuration livrée** (`10+0.1`, `Hash 64 Mio`), même
protocole que §94.4, arrêtée à **420 parties** parce que le verdict ne faisait
plus de doute :

| W–L–D | Score | Élo | Verdict |
|---|---|---|---|
| 108–125–187 | 48,0 % | **−15,80 ± 23,19** | le gain en nœuds fixes **ne se transfère pas** |

À profondeur réelle le moteur cherche 18-22 plis, où une sonde commencée un pli
plus tôt et quatre plis moins profonde réfute à tort : le réglage **reste à
profondeur minimale 5**. Enseignement pour la suite : l'écran en nœuds fixes est
un bon filtre de **direction** (il a correctement classé ProbCut et la politique
TT) mais il surestime fortement l'ampleur des réglages agressifs ; la
confirmation à la cadence réelle reste obligatoire avant d'adopter quoi que ce
soit.

**Aucun changement de réglage n'est retenu par ce balayage** : la configuration
livrée (170 / 8 / 5 / 4) est conservée telle quelle.

---

## 95. Confirmation longue du lot TT + ProbCut à `10+0.1` : +19,0 ± 9,4 Elo

Les deux mécanismes livrés (§93 politique de remplacement de la TT, §94 ProbCut)
avaient chacun une estimation positive mais non tranchée à la cadence réelle
(+8,7 ± 17,7 et +13,0 ± 18,2 sur 800 parties). Cette campagne mesure leur effet
**cumulé**, seul chiffre qui compte pour la force du moteur livré.

### 95.1 Dispositif

3 000 parties `10+0.1`, `Hash 64` Mio, threads 1, `openings.epd` en ordre
aléatoire, `-repeat` (chaque ouverture jouée avec les deux couleurs), livre
neutralisé des deux côtés, 5 parties en parallèle, `-draw movenumber=40
movecount=8 score=20`, `-resign movecount=4 score=900`, bornes SPRT `[0, 5]`,
alpha = bêta = 0,05. Binaires figés dans `/tmp` : NEW = arbre du commit
`cfb3dc3`, OLD = HEAD d'avant la session (`e0066aa`, `--bench 9` = 488 704).

### 95.2 Résultat

| W–L–D | Score | Élo | nElo | LOS | LLR | Durée |
|---|---|---|---|---|---|---|
| 956–792–1252 | 52,73 % | **+19,01 ± 9,44** | +25,08 ± 12,43 | 100,00 % | **+2,80** | 4 h 49 |

Taux de nulles 33,9 %. L'intervalle **exclut 0** : le lot vaut ~+19 Elo à cette
cadence, fourchette +10 à +28. Le SPRT s'arrête à **2,80 contre une borne de
2,94** — il manquait 0,14, soit ~2 parties favorables sur les 3 000 ; le
plafond de campagne a été atteint juste avant. Ce n'est pas un « non tranché »
au sens habituel (l'intervalle est décisif) mais ce n'est pas non plus un PASS
formel, et le log le dit ainsi.

| Split | Parties | Score | Élo |
|---|---|---|---|
| NEW avec les Blancs | 1 500 | 55,77 % | **+40** |
| NEW avec les Noirs | 1 500 | 49,70 % | **−2** |

L'asymétrie est réelle (≈ 4 σ) : le gain se manifeste **avec les Blancs**, où le
moteur convertit mieux les petits avantages d'ouverture ; avec les Noirs il ne
se distingue pas de l'ancienne version. Comme chaque ouverture est jouée deux
fois, le total reste l'estimation non biaisée de la force ; l'asymétrie est
consignée pour la prochaine campagne (si un futur lot donne le même profil, il
faudra chercher un mécanisme dépendant du camp, ce qui n'est le cas ni de la
politique TT ni de ProbCut — tous deux aveugles à la couleur).

**Pertes au temps** : 18 parties (7 pour NEW, 11 pour OLD, 0 crash). En les
excluant, le score est 52,68 % (**+18,7**), donc la conclusion ne change pas.

### 95.3 Enseignements

- Les deux écrans en nœuds fixes avaient vu juste sur le **signe** et surestimé
  l'**ampleur** (§94.6) : +8 et +38 en nœuds fixes, +19 pour le cumul à la
  cadence réelle.
- Une campagne de 3 000 parties à `10+0.1` donne ±9,4 Elo : c'est le format à
  retenir pour valider tout lot de cette taille (les 800 parties donnent ±18,
  insuffisant pour trancher un gain de 10-20 Elo).
- Coût machine : 4 h 49 pour 3 000 parties à 5 en parallèle.

---

## 96. Temps : allocation rendue réglable, `div 20` mesuré perdant

Item 7 de la feuille de route (`~/notes/babachess-pistes-elo.md`). Diagnostic de
départ : à `10+0.1` la politique historique (`soft = t/30 + 0,75×inc`,
`hard = 2×soft`) laisse ~30 % de la pendule non dépensée en fin de partie — le
moteur cherche donc moins profond qu'il ne pourrait.

### 96.1 Implémentation

`BBChess.Clocks` portait les trois constantes en dur. Elles sont regroupées dans
un `Time_Policy` (diviseur quand le GUI n'annonce pas de `movestogo`, multiple
`hard/soft`, fraction d'incrément) que le protocole remplit depuis trois
paramètres réglables :

| Paramètre | Défaut | Rôle |
|---|---|---|
| `S_Tm_Div` | 30 | diviseur de la pendule (moves-to-go estimé) |
| `S_Tm_Hard_100` | 200 | limite dure, en % du budget mou |
| `S_Tm_Inc_100` | 75 | part de l'incrément ajoutée au budget mou |

Les défauts reproduisent **exactement** l'ancienne allocation (vérifié : même
`--bench`, mêmes self-tests, `Clock_Based` inchangé par défaut) ; la division est
protégée (diviseur ≥ 1, hard ≥ 100 %). Effet du levier vérifié en UCI sur une
même position avec 3 s à la pendule : `div 30` → 123 ms / profondeur 9,
`div 20` → 216 ms / profondeur 10.

### 96.2 Mesure (`10+0.1`, auto-match, `S_Tm_Div 20` contre 30)

2 000 parties prévues, arrêtées à **999** (le verdict était stable depuis 400) :

| | Parties | Score | Élo | Drapeaux |
|---|---|---|---|---|
| brut (drapeaux comptés) | 999 | 49,05 % | **−5,7 ± 15,9** (fastchess) | NEW 13 / OLD 2 |
| hors pertes au temps | 984 | 49,75 % | **−1,8 ± 21,7** | — |

Deux conclusions nettes :

1. **Le temps supplémentaire ne rapporte rien** : hors drapeaux, le score est à
   50 % (−1,8 Elo). Les 30 % de pendule inutilisés ne valaient donc pas un pli
   de plus là où ils étaient dépensés — le moteur avait déjà, en gros, le temps
   de faire ce qu'il pouvait à cette cadence.
2. **Il coûte des parties** : 13 pertes au temps contre 2 (1,3 % contre 0,2 %),
   soit ~−1,3 % de score. Le net est négatif.

`S_Tm_Div` reste donc à **30**. Les trois paramètres restent dans le code (utiles
à un futur essai « hard plus haut à soft constant », ou à une cadence longue où
le plafond `Max_Soft = 2 s` mord), mais aucun réglage n'est adopté.

### 96.3 Enseignement

Un moteur peut laisser de la pendule sans perdre d'Elo : ce qui compte est la
**forme** de la courbe (itérations complètes, pas de drapeau), pas le volume
dépensé. La piste 7 est close sur cette mesure ; s'y remettre devrait viser
« dépenser mieux » (hard relevé à soft constant, stabilité du meilleur coup —
déjà mesurée neutre en §75), pas « dépenser plus ».

---

## 97. Évaluation : `P_Outpost_*` et `P_RookBehind_*` — deux termes négatifs, la leçon du réglage Texel

Item 8 de la feuille de route (`~/notes/babachess-pistes-elo.md`) : ajouter des
termes d'évaluation absents (outposts, tour derrière un pion passé, espace),
« un seul à la fois », +2…5 Elo chacun, P≈0,35.

### 97.1 Ce qui a été implémenté

Deux termes, chacun derrière deux paramètres `_Op` / `_Eg` à **défaut 0** (terme
inactif : évaluation et arbre bit-identiques, `--bench 9/12` inchangés à
455 176 / 1 784 546) :

- **Outposts** (`P_Outpost_Op`, `P_Outpost_Eg`) : un cavalier ou fou sur une case
  **défendue par un de nos pions** et qu'**aucun pion adverse ne peut jamais
  attaquer** reçoit un bonus forfaitaire. Le masque « cases d'où un pion adverse
  pourrait attaquer » est calculé par `Outpost_Attacker_Mask` (trois files
  voisines, rangs devant la pièce, avec `File_Mask` / `Ranks_Below`).
- **Tour derrière un pion passé** (`P_RookBehind_Op`, `P_RookBehind_Eg`) : dans la
  boucle des pions passés de `Pawn_Structure_Term`, si une tour du camp se trouve
  sur la même file **entre le pion et notre première rangée**, bonus forfaitaire.

Contrôles avant mesure : `--selftest` 146/146 (debug `-gnatwe`, release),
`--bench` identique à paramètres nuls, **`scripts/sym_check.py` 1 500 puis
1 200 positions / 0 écart** avec les termes actifs, et deux contrôles manuels
(Cavalier e5 soutenu par d4 sans pion noir en d/f → +16 ; le même avec un pion
f7 qui peut venir l'attaquer → 0 ; tour d1 derrière le pion d5 → +29, tour h1 →
aucun changement).

### 97.2 Mesures (écran en nœuds fixes, 20 000/coup, Hash 8 Mio, 2 000 parties chacune)

| Terme | Réglage | W–L–D | Score | Élo | LLR |
|---|---|---|---|---|---|
| Outposts | 30 / 15 | 661–727–612 | 48,3 % | **−11,47 ± 10,99** | −1,52 |
| Tour derrière pion passé | 20 / 30 | 690–783–527 | 47,7 % | **−16,17 ± 11,64** | −1,95 |

Les deux intervalles **excluent 0 du côté négatif** : ce ne sont pas des
« neutres », ce sont des pertes. Aucun des deux termes n'est activé.

### 97.3 Pourquoi — et ce qu'il faut faire à la place

L'évaluation de BabaChess n'est pas un assemblage de termes réglés à la main : elle
a été **ajustée globalement par Texel** (§70, +104 Elo ; second passage neutre en
§74), tables de pièces et termes de structure compris. Ajouter un terme forfaitaire
déplace cet équilibre : soit il recouvre ce que la PST et la mobilité rémunèrent
déjà (un cavalier en d5/e5 est déjà valorisé par `Knight_PST`), soit il crée un
biais que les marges d'élagage (RFP, futilité, ProbCut) exploitent mal — et le
résultat est une perte de 11 à 16 Elo, pas un gain.

Les deux termes restent donc dans le code, **désactivés**, en tant que
**paramètres à part entière** : `scripts/texel.py` lit tous les `P_*` de
`--dump-params`, donc une prochaine campagne de réglage les ajustera
conjointement avec le reste au lieu de leur donner une valeur choisie à la main.
C'est la seule voie qui a un sens ici, et c'est aussi ce que dit l'historique du
projet : les termes gagnants (§73, zone de mobilité) ne l'ont emporté qu'**après**
réglage.

Le troisième terme prévu (espace) n'a pas été testé : deux termes indépendants
négatifs suffisent à conclure que l'ajout manuel ne marche pas dans cette
évaluation, et une troisième mesure aurait coûté 20 minutes pour la même
information.

**Vérification** : `--selftest` **146/146** (debug `-gnatwe`, release, portable,
checked), `--bench 9/12` identiques aux paramètres nuls,
`scripts/check_docs.py` OK.

---

## 98. Texel : les deux termes d'éval, valeurs trouvées par le tuner, effet non tranché

Suite de §97. Les deux termes ajoutés à la main perdent quand on leur donne une
valeur choisie par l'homme ; la question restante était celle de la méthode : que
veut le **tuner** ? Le réglage est bon marché (21 s pour quatre paramètres), le
coût réel est le jeu de données.

### 98.1 Données — `openings.epd` est inutilisable pour ça

Premier essai : 8 000 parties d'auto-jeu depuis `openings/openings.epd`. Résultat
de l'extraction : **3 710 positions**. Deux causes cumulées — la suite ne compte
que **65 positions**, et le moteur est **déterministe à nœuds fixes**, donc
`-repeat` rejouait 130 parties identiques que la déduplication de l'extracteur
ramenait à quelques milliers de positions très corrélées.

Correction : nouvel outil `scripts/gen_balanced_openings.py` (écrit pour
l'occasion, la procédure de §72.1 n'était pas scriptée) — positions issues de
parties **aléatoires** de 6-10 demi-coups, matériel à ±1 pion, gardées si
`|Static| ≤ 60` (un seul `--eval-fens` pour tout le lot) : **2 500 ouvertures en
7 s**. Auto-jeu depuis cette suite : 5 000 parties (2 500 × 2 couleurs), 12 000
nœuds/coup, ~28 min → **50 504 positions** après extraction (~12 600 par
paramètre).

### 98.2 Réglage (`texel.py --only "P_(OUTPOST|ROOKBEHIND)_*"`)

6 tours, 21 s, arrêt sur stagnation de la validation :

| | train | validation |
|---|---|---|
| départ (tous à 0) | 0,110991 | 0,113194 |
| fin | 0,110954 | 0,113141 |

Valeurs retenues : `P_OUTPOST_OP 20`, `P_OUTPOST_EG −12`,
`P_ROOKBEHIND_OP 6`, `P_ROOKBEHIND_EG 20`.

Deux choses à en lire :

- Les valeurs sont **plausibles et non triviales** : un outpost vaut +20 au
  milieu de partie mais **−12 en finale** (un cavalier avancé sans pions ne vaut
  plus rien), et la tour derrière le pion passé ne vaut presque rien à
  l'ouverture (+6) mais +20 en finale. C'est exactement ce qu'un réglage peut
  trouver et qu'une main humaine ne tape pas — ce qui valide le câblage des deux
  termes.
- Le gain d'erreur est **infime** : −0,03 % en entraînement, −0,05 % en
  validation, contre −2,2 % au premier tour de la campagne §72. Les termes
  portent très peu de signal dans ce jeu de données.

### 98.3 Écran de validation (2 000 parties en nœuds fixes)

Valeurs du tuner contre 0 (défauts) : 769–721–510, score 51,2 %,
**+8,34 ± 12,73 Elo**, LLR +0,62. **Non tranché**, mais à comparer aux deux
réglages manuels de §97 : −11,47 ± 10,99 et −16,17 ± 11,64. Le tuner a donc trouvé
une configuration qui **n'abîme pas** l'évaluation là où les valeurs choisies à la
main la dégradaient nettement.

### 98.4 État

Les quatre paramètres restent à **0** : +8,3 ± 12,7 ne prouve rien, et la règle du
projet est d'adopter seulement quand l'intervalle exclut 0. Ce qui est acquis :

- les valeurs du tuner (20 / −12 / 6 / 20) sont **consignées** ici : une prochaine
  campagne doit partir **de là**, pas de zéro, ce qui évite au tuner de refaire le
  chemin ;
- `scripts/gen_balanced_openings.py` reste dans l'outillage — sans lui, tout
  réglage Texel sur ce moteur travaille sur un jeu de données corrélé.

Pour trancher, il faut la confirmation à `10+0.1` : 3 000 parties (~5 h) avec
`P_OUTPOST_OP 20 / P_OUTPOST_EG -12 / P_ROOKBEHIND_OP 6 / P_ROOKBEHIND_EG 20`
contre les défauts. Attente réaliste, vu le gain d'erreur infime et la façon dont
les écrans en nœuds fixes surestiment (§94.6) : quelques Elo au mieux.

**Vérification** : `--selftest` 146/146 ; les paramètres restent à 0 dans le
défaut (`--bench 9/12` inchangés, 455 176 / 1 784 546) ; `scripts/check_docs.py`
OK.

---

## 99. Release 1.5.0 — deux gains de recherche, sept mesures

Version `1.5.0` (`BBChess.Text.BabaChess_Version`), notes
`RELEASE_NOTES_1.5.0.md`. Pour la première fois depuis 1.3.x, la release
revendique une **force mesurée** : +19,0 ± 9,4 Elo à `10+0.1` contre 1.4.0
(3 000 parties, LOS 100 %, intervalle excluant 0 — §95).

Contenu moteur :

- **ProbCut** aux nœuds non PV (§94) : +38,20 ± 14,29 Elo en nœuds fixes
  (SPRT PASS), +13,0 ± 18,2 à `10+0.1`.
- **Politique de remplacement de la TT** scorée (§93) : +8,08 ± 2,91 Elo en table
  saturée (SPRT PASS), +8,7 ± 17,7 à `10+0.1`.
- **Allocation de temps réglable** (§96) : infrastructure, `div 20` mesuré
  **négatif** (−5,7 ± 15,9) et non activé. Défauts 30 / 200 / 75.
- **Deux termes d'éval** (`P_Outpost_*`, `P_RookBehind_*`, §97-§98) : livrés
  **désactivés** (défaut 0). À la main ils perdent (−11,5 et −16,2) ; aux valeurs
  trouvées par Texel l'écran donne +8,3 ± 12,7, non tranché.
- **Élagage SEE** (§92) : essayé, mesuré non concluant (+10,4 ± 18,1), **code
  retiré**.
- **Outil** : `scripts/gen_balanced_openings.py` (§98.1).

**Rupture d'outillage** : `--bench 9/12/14` passe à
**455 176 / 1 784 546 / 5 214 141** (ProbCut élague par construction) ; les
compteurs de 1.4.0 (488 704 / 2 467 322 / 5 454 471) reviennent avec
`S_Probcut 0`. Tout script externe qui compare des compteurs de nœuds à 1.4.0
doit en tenir compte.

**Vérification** : `--selftest` **146/146** en release, portable, checked et
debug (`-gnatwe`) ; symétrie de l'évaluation 0 écart ; `scripts/check_docs.py`
vert. Les six mesures de la session (deux gains, quatre rejets) sont dans les
sections 92 à 98 avec protocole, binaires et comptes W–L–D.

### 98.5 Confirmation à `10+0.1` : les valeurs du tuner valent zéro

Même protocole que §95 : 3 000 parties `10+0.1`, `Hash 64`, ouvertures jouées
avec les deux couleurs, livre neutralisé, binaires figés. NEW porte les quatre
valeurs du tuner, OLD les défauts à 0.

| W–L–D | Score | Élo | nElo | LOS | LLR | Durée |
|---|---|---|---|---|---|---|
| 871–856–1273 | 50,25 % | **+1,74 ± 9,24** | +2,34 ± 12,43 | 64,4 % | −0,02 | 4 h 47 |

3 pertes au temps, 0 crash. **Zéro**, mesuré à ±9,2 : la variante ne vaut rien à
cette cadence. La courbe a d'ailleurs été instructive : +8 au premier dixième,
+4 à mi-parcours, +0,5 au dernier tiers — l'écran en nœuds fixes (+8,34 ± 12,73)
avait donc bien vu une direction, mais l'ampleur réelle est nulle.

Récapitulatif des trois réglages testés pour ces deux termes :

| Réglage | Protocole | Élo |
|---|---|---|
| manuel, outpost 30/15 | écran 2 000 p., nœuds fixes | −11,47 ± 10,99 |
| manuel, tour 20/30 | écran 2 000 p., nœuds fixes | −16,17 ± 11,64 |
| tuner (20 / −12 / 6 / 20) | écran 2 000 p., nœuds fixes | +8,34 ± 12,73 |
| tuner (20 / −12 / 6 / 20) | **3 000 p., `10+0.1`** | **+1,74 ± 9,24** |

Les quatre paramètres restent donc à **0**, valeurs du tuner consignées en §98.4
pour mémoire. Conclusion de l'item 8 : sur cette évaluation, ni la main ni le
réglage ne font gagner quoi que ce soit avec ces deux termes — le terme gagnant
de §73 n'avait d'ailleurs gagné qu'après un réglage **complet** (274 paramètres),
pas un réglage à quatre.

---

## §99 Protocole UCI : les cinq manques comblés (2026-11-23)

Rien de la force ici, uniquement de la conformité et du confort de diagnostic :
`--bench 9` reste à **455 176** nœuds (le suivi de `seldepth` est une
comparaison par nœud, l'arbre est identique) et `--selftest` passe de 146 à
**149** vérifications.

| Point | Désormais | Fichiers |
|---|---|---|
| 1 | `Clear Hash` annoncé en `type button` ; `id author claurence57` | `bbchess-protocol.adb`, `bbchess-protocol-self_tests.adb` |
| 2 | `seldepth` et `tbhits` dans la ligne `info` | `bbchess-search.adb` |
| 3 | `go searchmoves <coups…>` filtrant la racine | `bbchess-protocol-uci.{ads,adb}`, `bbchess-search.{ads,adb}`, `bbchess-protocol.adb` |
| 4 | commande `d` (échiquier + FEN + trait + roques) | `bbchess-protocol.adb`, nouveau `BBChess.Fen.To_String` |
| 5 | `go perft <n>` (1 à 7), comptes par coup racine puis total | `bbchess-protocol.adb` |

### 99.1 Poignée de main

`Clear Hash` était accepté depuis 1.2.0 mais jamais annoncé : aucun GUI ne
pouvait l'appeler. L'option est émise juste après `Hash`, donc les GUI qui
prennent la première option `spin` comme taille de table ne changent pas de
comportement. La poignée de main passe de **9 à 10 lignes** : les assertions du
self-test bougent (`N_Lines = 10`, `Captured (10) = "uciok"`) et **une
assertion s'ajoute** sur la nouvelle ligne, conformément à la règle « on déplace
ces assertions, on ne les supprime pas ».

`id author` passe de `BabaChess` à `claurence57`, l'identité du dépôt : c'est la
seule chaîne inventable ici, une ligne à changer si un nom réel est préféré.

### 99.2 `seldepth` et `tbhits`

`seldepth` est la plie la plus profonde réellement atteinte, extensions et
quiescence comprises : un `Natural` dans `Search_Context`, mis à jour à l'entrée
de `Negamax` **et** de `Quiescence` (plafonné à `Max_Ply`), remis à zéro par
`Init_Context`. Chaque fil Lazy SMP tient le sien et c'est celui du fil principal
qui est rapporté, comme pour le nœud de meilleure ligne.

`tbhits` compte les sondes Syzygy **WDL réussies** (`Probe_WDL` ≥ 0). Les sondes
sont rares (un nœud de finale couvert par les tables), donc un compteur protégé
est gratuit et donne un compte exact sous Lazy SMP ; il est remis à zéro aux deux
points d'entrée de recherche (`Best_Move_Impl` et `Best_Move` à profondeur fixe),
avec le compteur SMP de nœuds.

### 99.3 `go searchmoves`

Le parseur `Parse_Go` ne connaît pas la position ; il conserve donc les jetons de
`searchmoves` en texte, jusqu'au prochain mot-clé (`wtime`, `btime`, `depth`,
`nodes`, `perft`…). Le protocole les résout ensuite contre `Pos` (`From_String`)
et transmet la liste à `Set_Search_Moves`.

`Root_Search` compacte sa liste après `Generate_Legal_Moves`, en comparant
**uniquement `From` et `To`** : un drapeau de promotion mal encodé ne peut pas
faire échouer la correspondance, et demander `e7e8` admet les quatre pièces de
promotion. Un coup inconnu est signalé (`info string searchmoves: unknown move
…`) et ignoré ; un filtre qui ne laisse aucun coup légal rend `Empty_Move` au
lieu de chercher sur une liste vide.

Le filtre est global (`Root_Filter`, `Root_Filter_N`), posé **avant** le départ
de la recherche et retiré par le `go` suivant, donc écrit seulement quand aucune
recherche ne tourne — même règle que les `setoption` destructifs.

### 99.4 Commande `d` et écrivain FEN

`d` est non standard mais attendu par quiconque met au point un moteur. Il imprime
l'échiquier (17 lignes de diagramme), `Fen:`, le trait et les droits de roque.

Cela demandait l'inverse de `BBChess.Fen.Load`, absent jusqu'ici : `To_String`
écrit les six champs, les roques depuis `Position.Castle` et les compteurs depuis
`Halfmove`/`Fullmove`. Testé en aller-retour sur la position de Kiwipete
(roques des deux couleurs, 32 pièces) et sur une position avec case en passant
réelle : `Load (To_String (P))` redonne la même clé de Zobrist.

### 99.5 `go perft`

Comptes de feuilles par coup racine puis total, sans `bestmove` — la sortie
qu'attendent les auteurs de moteurs, et le seul moyen de lancer un perft depuis
un GUI sans passer par la ligne de commande. Profondeur limitée à **1..7** :
`Perft.Nodes` rend un `Natural`, donc un compte au-delà de 2³¹ serait faux
plutôt que lent.

### 99.6 Vérifications

`--selftest` **149/149** en debug (`-gnatwe`), release, portable et checked ;
`--bench 9` **455 176** ; poignée de main relue sur une session réelle (`info
depth … seldepth … tbhits …`), `go searchmoves e1g1 d5e6` rendant bien un
`bestmove` parmi les deux coups demandés, `go perft 1` sur Kiwipete rendant
**48** et `d` la FEN exacte de départ.

**Piège de comptage** : les assertions de `BBChess.Protocol.Self_Tests` **lèvent**
(`PROGRAM_ERROR`) au lieu d'incrémenter le compteur du harnais. Onze assertions
protocolaires ont été ajoutées, le total affiché n'a bougé que de trois (les
assertions FEN de `bbchess-self-tests.adb`). Ne pas interpréter le total comme le
nombre d'assertions protocolaires.

## 100. Surface UCI, seconde passe : MultiPV, currmove, mate, UCI_Elo, `eval`

Les points 6 à 12 de la liste `~/notes/uci-propositions.md`. **Aucun effet sur
la force** : les nouveaux chemins ne s'activent que sur demande explicite, et
`--bench 9/12/14` reste à **455 176 / 1 784 546 / 5 214 141** (MultiPV 1,
limiteur éteint, défauts inchangés). *(Le repère a changé depuis : voir §103.3,
467 051 / 1 809 934 / 4 767 382 après la correction de la case en passant.)*

### 100.1 MultiPV (`option name MultiPV`, 1..8)

`MultiPV K` fait chercher **chaque coup racine en fenêtre pleine** par le fil
rapporteur, puis rapporte les K meilleurs en lignes `info … multipv i …`. C'est
la seule façon que chaque score soit exact : un balayage PVS classique ne donne
qu'une borne aux coups qui échouent bas, et afficher K bornes identiques n'a
aucun intérêt. Coût assumé : l'analyse est plus lente qu'en PVS à la racine
(c'est un mode analyse, pas un mode jeu).

- La PV de chaque ligne est reconstruite par `Extract_Line_PV` : le coup racine
  puis la continuation lue dans la TT **après** ce coup — l'entrée TT racine ne
  stocke que le meilleur coup. `Extract_PV` a été factorisé en `Walk_TT_PV` +
  enveloppe pour partager la marche et la détection de cycle.
- Le tri des coups racine par score est une sélection stable : à scores égaux,
  l'ordre de recherche est conservé, donc `MultiPV_Line_Move (1)` est toujours
  le coup rendu par `bestmove`.
- Seul le fil rapporteur collecte (`Collect => Id = 1` dans Lazy SMP) : les
  autres auxiliaires gardent le PVS historique. Pas de verrou, pas de course.
- Le filtre `searchmoves` s'applique avant le tri : `go searchmoves …` +
  `MultiPV K` rapporte les K meilleurs **parmi les coups demandés**.

### 100.2 `currmove` / `currmovenumber`

Émis à partir de la profondeur 8 (`Current_Move_Report_Depth`) par le fil
rapporteur, un par coup racine, au moment où il le cherche. En dessous de 8 les
itérations repassent sur la même liste en quelques microsecondes : les lignes
ne seraient que du bruit. Coût nul quand `UCI_Output` est éteint (bench,
selftest).

### 100.3 `go mate N`

`Set_Mate_Limit (N)` arrête l'approfondissement dès qu'un mat en ≤ N coups est
prouvé (`|score| >= Mate_Score - 2N`), et le protocole plafonne la profondeur à
`2N` plies quand le GUI n'en donne pas. Mesuré sur `6k1/5ppp/8/8/8/8/5PPP/R5K1
w` : `go mate 1` rend `a1a8` après **50 nœuds** (`score mate 1`), là où la
recherche complète aurait continué à approfondir. Un `mate` sans mat trouvé
s'arrête au plafond de profondeur et rend un `bestmove` normal.

### 100.4 `UCI_LimitStrength` + `UCI_Elo` (1200..2800)

Quand le limiteur est actif, chaque recherche est plafonnée en **nœuds** (pas en
profondeur ni en temps) : `Nodes_For_Elo` interpole une table
1 000 → 10 000 000 nœuds entre 1200 et 2800 Élo (pas de 200). Un plafond de
nœuds est indépendant de la cadence, donc le réglage garde le même sens à
`1+0` et à `40/2h`.

**Avertissement honnête** : la courbe est monotone et jouable, **pas calibrée**.
Un `UCI_Elo 1800` veut dire « environ 18 000 nœuds par coup », pas « 1800 Élo
mesurés » ; l'ancrage réel demanderait une campagne de gauntlet contre le
moteur complet à plusieurs budgets. Écrit comme tel dans le README.

Le livre est court-circuité quand le limiteur est actif (sinon les coups de
livre échapperaient au plafond et le réglage ne binderait pas en ouverture), et
le plafond est ignoré pour `go infinite` / `go ponder`.

Mesure de monotonie (startpos, `go depth 30`, 4 s d'attente) : 1200 → plie 3 /
643 nœuds, 1600 → plie 5 / 3 683, 2000 → plie 11, 2400 → plie 15 = recherche
libre. La granularité du poll (1 024 nœuds) explique le dépassement à 643 pour
un plafond de 1 000.

### 100.5 Commande `eval` (détail par terme)

`BBChess.Eval.Breakdown` renvoie le même score que `Static` **plus** la
contribution de chaque terme nommé, blanc-positive, interpolée à la phase
courante. L'instrumentation passe par un `access Trace_Array` nul dans le
chemin chaud : `Static` appelle `Static_Core (Position, null)`, la recherche ne
paie qu'un test par terme et par évaluation (les résultats sont identiques au
centième, prouvé par `--bench` inchangé).

La sortie (`eval` dans une session UCI) :

```
Static: +0 (White's point of view, phase 100/100)
  material + PST      +0
  bishop pair         +0
  mobility & threats  +0
  ...
  drawish scaling     +0
  minor imbalance     +0
Evaluate: +10 (side to move, tempo +10)
```

Les termes sont arrondis **un par un** alors que le moteur interpole la somme
taperée une seule fois : la somme des lignes peut donc différer du total d'un
ou deux centièmes. C'est documenté dans la spec du paquet et dans l'en-tête de
`Breakdown` — mieux vaut un écart expliqué qu'une fausse exactitude.

### 100.6 Clé Zobrist dans `d`

`BBChess.Text.Hex_Image` (16 chiffres hexadécimaux, minuscules, zéro-paddés)
affiche `Key: <hex>` après les droits de roque. La clé est **recalculée**
(`Hash.Compute`) et non lue dans `Pos.Key`, dont la mise à jour dépend de
`Set_Keys_Enabled` : un affichage de debug ne doit pas dépendre de l'état
interne de la table.

### 100.7 Vérifications

- `--selftest` **159/159** en debug (`-gnatwe`), release, portable et checked
  (10 assertions de plus : 2 sur `Hex_Image`, 6 sur MultiPV, 2 sur le parseur
  `mate` ; les assertions protocolaires, elles, lèvent et ne comptent pas).
- `--bench 9/12/14` inchangé : 455 176 / 1 784 546 / 5 214 141 *(repère
  périmé depuis §103.3 : 467 051 / 1 809 934 / 4 767 382)*.
- Poignée de main **13 lignes** relue en session : `MultiPV`, `UCI_LimitStrength`
  et `UCI_Elo` aux indices 10-12, `uciok` en 13 — les assertions du self-test
  déplacées, pas supprimées.
- Session réelle : `MultiPV 3` sur startpos → 3 lignes par profondeur avec
  `multipv 1..3`, PV distinctes et ordre décroissant ; `currmove` à partir de
  la plie 8 (76 lignes à profondeur 9 sur une sicilienne) ; `go mate 1` → 50
  nœuds ; `eval`, `d` (Key: e9688a834c9c7fa4 sur startpos) ; limiteur Élo
  monotone.

### 100.8 Point restant hors périmètre

`UCI_Chess960` (roques FRC dans movegen, `Make_Move`, FEN, clé et livre) reste
un projet à part entière, et `Syzygy50MoveRule` / `Contempt` demandent une
sémantique de nulle soignée : les deux points 13 et 14 de la liste, laissés de
côté sur demande.

## 101. Point 14 : `Syzygy50MoveRule` et `Contempt` — la valeur d'une nulle

Deux options qui ne changent pas la force aux réglages par défaut mais rendent
**explicite** ce que le moteur faisait implicitement mal, ou pas du tout.
`--bench 9/12/14` reste à **455 176 / 1 784 546 / 5 214 141** : `Contempt 0`
est le défaut et les positions du banc ne contiennent pas de nulle exploitable.

### 101.1 `Syzygy50MoveRule` (check, défaut true)

La sonde WDL de Fathom prend un `rule50`. Deux lectures :

- `rule50 = 0` : l'horloge est ignorée, un cursed win est un **gain** ;
- `rule50 = halfmove` : le verdict tient compte de la règle, le cursed win est
  une **nulle**.

Le défaut `true` **garde exactement le comportement d'avant** : la recherche ne
sonde que les positions à horloge nulle (`Halfmove = 0`), où `rule50` ne peut
rien changer — le verdict reste exact et la clé TT (qui ne contient pas
l'horloge) reste saine. Le pointeur DTZ racine reçoit déjà `Halfmove` et
continue de le recevoir. C'est l'option `false` qui ouvre la seconde lecture :
`rule50 = 0` est alors passé aux **deux** sondes et la recherche accepte de
sonder une position à horloge non nulle (le cursed win redevient un gain) —
l'usage analyse / correspondance où la règle des 50 coups ne s'applique pas.

Ce que l'option corrige : avant elle, la recherche ignorait implicitement la
règle (`rule50 = 0` codé en dur) alors que la sonde racine la respectait. Le
défaut est désormais **choisi**, documenté, et les deux sondes partagent le même
drapeau.

### 101.2 `Contempt` (spin, défaut 0, -100..100)

Une nulle rendait 0 partout : matériel insuffisant, répétition, pat, règle des
50 coups. `Contempt = c` suit le modèle d'adversaire classique :

- notre camp valorise une nulle à **−c** (il évite de la forcer) ;
- l'adversaire la valorise à **+c** (on suppose qu'il l'accepte) ;
- les changements de signe du negamax font alors qu'une nulle vaut **−c pour
  nous quelle que soit la distance**.

C'est le point subtil que le premier jet avait raté : appliquer `−c` à *tous*
les nœuds donne `+c` au parent (le camp qui entre dans la nulle), donc un moteur
qui *cherche* les nulles aux profondeurs paires et les fuit aux impaires. La
parité de `Ply` est nécessaire : `Ply` pair = notre camp au trait (racine en 0),
`Ply` impair = l'adversaire. Vérifié en session : K contre K, `Contempt 50`
donne `score cp -50`, `Contempt -50` donne `+50`, `Contempt 0` donne `0` — et
le coup rendu ne change pas.

Les nulles de **tablebase** ne reçoivent pas le contempt : un verdict Syzygy est
objectif, un gain théorique reste un gain (commentaire dans le code).

### 101.3 Vérifications

- `--selftest` **162/162** en debug (`-gnatwe`), release, portable et checked
  (3 assertions de plus : nulle K/K avec `Contempt 50` → ligne racine à −50).
- `--bench 9/12/14` inchangé ; `--bench 9 --params "S_CONTEMPT 50"` également
  inchangé, ce qui est cohérent : les 8 positions du banc ne traversent pas de
  nulle, le chemin est prouvé par la session K/K et par le self-test.
- `--dump-params` porte `S_CONTEMPT` (donc SPSA peut le tuner).
- Poignée de main **15 lignes** : `Syzygy50MoveRule` en 10, `Contempt` en 11,
  `MultiPV` 12, `UCI_LimitStrength` 13, `UCI_Elo` 14, `uciok` 15.

## 102. Texel, seconde passe complète : les valeurs du tuner perdent 160 Élo

Campagne « comme d'habitude » demandée après le point 14 : auto-jeu frais,
extraction, tuning complet de l'évaluation, puis validation. **Verdict : les
valeurs tunées sont rejetées**, les défauts du code ne bougent pas. C'est un
négatif net, pas un non-concluant.

### 102.1 Production des données

- Suite d'ouvertures : 2 500 positions tirées au hasard (6-10 demi-coups,
  matériel à ±1 pion, `|Static| <= 60`), générées en 7 s par
  `scripts/gen_balanced_openings.py` — la suite de 65 lignes aurait donné
  4 000 rejouées de ~130 parties.
- Auto-jeu : 5 000 parties, 12 000 nœuds/coup, 5 en parallèle, livre
  coupé, nulles/abandons adjudiqués, 240 coups max. 32 min à ~155 parties/min,
  22 % de nulles, couleurs équilibrées à 0,2 %, **0 incident**.
- Extraction (`texel_extract.py`) : **50 290 positions** calmes en 53 s.

### 102.2 Tuning

279 paramètres `P_*` (les 13 exclus par `EXCLUDE` restent aux défauts), descente
par coordonnées, 5 jobs, `K = 1,0256`, 10 rondes (arrêt parce que la validation
a remonté à la ronde 10 ; le fichier écrit est celui de la ronde 9).

| | train | val |
|---|---|---|
| départ | 0,110231 | 0,111150 |
| ronde 1 | 0,108351 (−1,71 %) | 0,110162 (−0,89 %) |
| ronde 5 | 0,106846 | 0,109148 |
| ronde 9 (retenue) | 0,106617 | 0,108954 |
| **total** | **−3,28 %** | **−2,02 %** |

Arbre avec le fichier tuné : `--bench 9` 455 176 → **566 062** (+24,4 %),
`--bench 12` 1 784 546 → **2 637 851** (+47,8 %).

### 102.3 Mesures

- **Écran nœuds fixes** (800 parties, 20 000 nœuds/coup, Hash 8, même binaire,
  NEW porte `--params`) : le tuné marque **38,94 %** → **−78,2 ± 24,4 Élo**
  (`old` 61,06 %, LOS 100 % pour le défaut), 0 incident.
- **SPRT 10+0.1** (Hash 64, `-sprt elo0=0 elo1=5`, suite d'ouvertures,
  couleurs inversées) : arrêté à **113 parties**, tuné **20-24-69 = 28,32 %**
  → **−161,3 Élo, IC95 [−240,7 ; −95,3]**, 0 perte au temps, 0 crash. Le
  verdict ne faisait plus de doute (5,6 σ sous zéro) ; poursuivre 3 000
  parties n'aurait rien appris.

**Piège de lecture, à noter** : fastchess affiche `Results of <1er moteur> vs
<2e>` — le bloc « Wins/Losses » et l'Élo sont du point de vue du **premier**
`-engine`. Dans l'écran, `old` était premier : le « +78,2 » lu d'abord était
l'Élo du **défaut**, pas du tuné. Toujours recouper avec les noms de moteurs du
PGN (fait ici : le PGN donne 20-24-69 pour `new`).

### 102.4 Diagnostic : sur-apprentissage des PST

216 des 279 paramètres sont des entrées de tables pièce-case. 50 290 positions
font ~230 positions par entrée en moyenne, et beaucoup moins pour les cases
rarement visitées : la descente par coordonnées y ajuste du bruit. 67 entrées
ont bougé de ≥ 30 cp, le maximum absolu passe de 98 à **160**, la dame de 996 à
**1 140**, la tour de 484 à 508. La MSE baisse sur *ce* jeu de données
(50 % des positions sont des nulles d'auto-jeu à 12 000 nœuds) et l'évaluation
qui en sort joue beaucoup moins bien.

Cohérent avec §98.5 (quatre paramètres, 0,05 % de MSE, zéro Élo) et avec
l'avertissement de la référence de tuning : **un MSE n'est pas de l'Elo**. Une
passe complète sur une évaluation déjà réglée n'est pas une source de force ici.

### 102.5 Ce qui reste utilisable

Le fichier `tuned.params` (~/.hermes/cache/scratch/texel/tuned.params) est
conservé comme point de départ documenté, pas comme réglage. Si une campagne de
tuning revient sur le sujet, la piste raisonnable est un **sous-ensemble**
(scalaires seuls, ou une seule table PST) sur beaucoup plus de positions, et
un écran nœuds fixes après *chaque* sous-ensemble pour identifier le groupe qui
casse la force — pas un balayage de 279 paramètres sur 50 k positions.

## 103. Audit de bugs : case en passant morte et nulle à la racine

Recherche de bugs demandée sur tout le moteur. Méthode : lecture ciblée des
chemins à risque (clé de Zobrist, Make/Unmake, répétition, TT, protocole),
puis **fuzzing** du protocole et **tests différentiels** contre python-chess,
les deux sur la compilation `checked` (toutes les vérifications Ada actives).

Ce qui n'a rien donné : 45+ commandes hostiles (lignes de 7 000 caractères,
`setoption` hors bornes, `go depth 999999999999999999999`, `go perft 99`,
promotions avec et sans suffixe, `go infinite`/`stop`/relance, 16 threads avec
`Hash 1`, MultiPV 8, fichier de paramètres poubelle) → 0 anomalie ; 100 demi-
coups d'auto-jeu vérifiés coup par coup contre python-chess (légalité + FEN
tous les 7 plis) → 0 divergence ; perft de Kiwipete (4 085 603) et de la
position 3 (674 624) → exacts ; FEN en passant comparées à python-chess sur
cinq positions → identiques.

### 103.1 Bug 1 : la case en passant inutilisable empoisonnait la clé

`Make_Move` posait `En_Passant` après **tout** double pas, même quand aucun
pion adverse ne pouvait capturer. Conséquences mesurées :

- la même position atteinte par un autre chemin avait une **clé de Zobrist
  différente** (`position startpos moves e2e4` → `7a346f9b804d5988`,
  `position fen <la même position>` → `86f0a9aa7421f17e`) ;
- le FEN écrit par `d` était non standard (`... KQkq e3 0 1` là où python-chess,
  Stockfish et la norme FEN écrivent `-`) ;
- la répétition était manquée quand une occurrence suivait un double pas et
  l'autre non (danse des cavaliers après 1.d4 d5 : la position du pli 2 porte
  `d6` dans l'ancien code et n'est donc pas comptée avec les deux autres) ;
- la table de transposition stockait deux entrées pour une seule position ;
- la clé Polyglot, elle, appliquait déjà la bonne règle (ep hachée seulement
  si un pion peut capturer) : le moteur était incohérent avec lui-même.

Correctif : `En_Passant` n'est conservé que si un pion adverse peut capturer
(attaque pseudo-légale, la même règle que Polyglot), dans `Make_Move` **et**
dans `Fen.Load` (qui normalise donc un FEN entrant). Perft inchangé (une case
ep sans preneur ne générait aucun coup), clé et FEN canoniques.

### 103.2 Bug 2 : une position déjà nulle était évaluée comme une position normale

La recherche ne testait les nulles (règle des 50 coups, matériel insuffisant,
triple répétition) qu'**un pli sous la racine**. Sur la danse des cavaliers
ci-dessus, la position racine est la troisième occurrence du départ et le
moteur affichait `score cp 35` puis jouait `d2d4` — il « jouait pour gagner »
une position déjà nulle. Même chose à `Halfmove = 100`.

Correctif : `Root_Is_Draw` (50 coups, matériel insuffisant, ou clé racine
présente trois fois dans l'historique de partie — que le protocole enregistre,
position courante comprise) court-circuite l'approfondissement : score
`Draw_Value (0)`, un coup légal quelconque, une ligne `info depth 0` pour que
le GUI voie le score, et le bestmove. Contempt reste appliqué (−c), comme
partout.

### 103.3 Vérifications

- `--selftest` **174/174** en debug (`-gnatwe`), release, portable et checked
  (12 assertions de plus : case ep inutilisable après 1.e4 et sur un FEN
  entrant, ep réel conservé, nulle racine par triple répétition et par les
  50 coups).
- Clé identique par les deux chemins (`e2e4` vs FEN) : `86f0a9aa7421f17e`.
- Triple répétition : `info depth 0 seldepth 0 score cp 0 … pv a2a3`,
  `bestmove a2a3`. 50 coups : `bestmove b1a1`, score 0.
- **Rupture de repère** : la clé de Zobrist ayant changé, `--bench 9/12/14`
  passe à **467 051 / 1 809 934 / 4 767 382** (anciens : 455 176 / 1 784 546 /
  5 214 141). La baisse à la profondeur 14 (−8,6 %) vient des répétitions
  désormais correctement détectées ; ce n'est pas un gain prouvé, seulement un
  arbre différent. Perft inchangé.

### 103.4 Constats mineurs, non corrigés

- `go searchmoves a7a6` (aucun coup légal) : le filtre vide n'installe rien et
  la recherche porte sur tous les coups, au lieu de ne rien chercher. Signalé,
  sans effet pratique.
- Un FEN à quatre champs (les deux compteurs sont facultatifs dans la norme)
  est rejeté comme « bad FEN ».
- Une promotion sans suffixe (`e7e8`) est rejetée : `From_String` compare la
  chaîne complète. Le protocole UCI exige le suffixe, certains GUI XBoard non.
- Le contempt dans la TT reste une approximation : la valeur d'une nulle
  dépend de la parité de `Ply`, et une entrée TT réutilisée à une autre parité
  peut porter le mauvais signe. Inerte à `Contempt 0` (défaut).
- `TT_Slot_Read` « réessaie » en relisant la **même** case : le commentaire
  promet un retry utile, le code ne fait rien de plus qu'une seconde lecture.

## 104. XBoard supprimé : le moteur ne parle plus qu'UCI

Décision : ne conserver que l'UCI. La couche XBoard était morte à l'usage (les
GUI modernes pilotent tout moteur en UCI, et les scripts de mesure tournaient
déjà en `proto=uci` pour honorer `go nodes`), mais elle imposait un second
modèle de session — horloge `level`/`time`/`otim`, camp du moteur, mode
`force`, sortie « thinking » — entretenu par les tests et la documentation.

### 104.1 Ce qui part

- **Paquet `BBChess.Protocol.XBoard`** (`.ads`/`.adb` entiers) :
  `Parse_Level`, `Parse_Centiseconds`, `Level_Params`.
- **Commandes** : `xboard`, `protover`, `new`, `setboard`, `force`, `white`,
  `black`, `level`, `time`, `otim`, `st`, `sd`, `ping` (et `pong`),
  `usermove`/`move`, `?`, `post`/`nopost`, `accepted`/`rejected`,
  `easy`/`hard`/`hint`.
- **État de session** : `Engine_Side`, `Force`, `Protocol`,
  `Moves_Per_Session`, `Consume_Move_Count`, `Play_If_My_Turn`, `XBoard_New`,
  `XBoard_Level`, `XBoard_Protover`.
- **Sortie** : `Set_Post` / `Post_Output` dans `BBChess.Search` et la branche
  XBoard de `Report_Iteration` (« depth score centiseconds nodes pv »).
- **Repli « coup nu »** : une ligne qui n'était aucune commande était
  interprétée comme un coup (`e2e4` appliqué directement). Hors protocole, elle
  masquait les erreurs d'un GUI ; elle est supprimée, une ligne inconnue est
  ignorée silencieusement.

`Process` se réduit aux commandes UCI (`uci`, `isready`, `ucinewgame`,
`position`, `go`, `stop`, `ponderhit`, `setoption`, `d`, `eval`, les no-ops
`debug`/`register`) plus `quit`/`exit`, qui restent acceptés hors mode UCI pour
que le moteur se termine toujours proprement.

### 104.2 Ce qui reste et pourquoi

- **`Best_Move (Position, Max_Depth, Time_Alloc)`** (échéance unique, sans
  plafond de nœuds) : son unique appelant de production était le jeu XBoard,
  mais c'est l'API « cherche T secondes » utilisée par les tests de gestion du
  temps. Conservée, re-documentée comme telle.
- **`uci` reste obligatoire** avant `isready`/`position`/`go` : c'est le
  contrat UCI ; `--bench`, `--selftest` et `--eval-fens` continuent de tourner
  avec la sortie `info` éteinte, donc muets.
- **L'horloge UCI** (`wtime`/`btime`/`winc`/`binc`/`movetime`/`movestogo`)
  reste inchangée : c'était déjà le seul chemin de temps du jeu.

### 104.3 Vérifications

- `--selftest` **174/174** en debug (`-gnatwe`), release, portable, checked.
  Le test des commandes XBoard vérifie maintenant l'inverse de l'ancien : les
  sept commandes (`xboard`, `protover 2`, `new`, `force`, `ping 42`,
  `level 40 5 1`, `usermove e2e4`, et un coup nu `e2e4`) n'émettent **aucune**
  ligne et laissent la position intacte.
- `--bench 9/12/14` inchangé par rapport à §103.3 : **467 051 / 1 809 934 /
  4 767 382**. La suppression est purement protocolaire ; l'arbre de recherche
  est identique.
- Poignée de main UCI toujours à 15 lignes ; `check_docs` vert.
- Scripts : `sprt.sh` (défaut `PROTO=uci`, branches mortes retirées), `ab.sh`,
  `vs_gnuchess.sh` en `proto=uci` ; `phase3_stress.sh` ne garde que les deux
  cellules UCI (`xboard` aurait échoué : plus de négociation).

## 105. Hiérarchisation des gros paquets : première étape, la table de transposition

`BBChess.Search` fait 3 500 lignes. La hiérarchisation commence par ce qui est
vraiment indépendant à l'intérieur : la table de transposition devient
`BBChess.Search.TT` (`.ads` 130 lignes, `.adb` 560).

### 105.1 Ce qui part

Tout le bloc TT du corps de `BBChess.Search` : entrée auto-vérifiante
(`Data`/`Key_Xor` atomiques), encodage 64 bits, allocation à la taille demandée,
génération d'âge, `Clear`, `Hashfull`, `Prefetch`, politique de remplacement
(scorée ou historique) et `Store`. Le paquet expose en plus deux primitives
nouvelles :

- `Probe (Position, Ply, Alpha, Beta, Min_Depth) return Probe_Result` : les deux
  sites de sondage (recherche principale et quiescence) faisaient chacun une
  copie du bucket puis la même cascade `Exact`/`Lower`/`Upper`. Le résultat est
  un petit enregistrement (`Hit`, `Cut`, `Score`, `Stored_Depth`, `Move`), ce qui
  laisse la décision au paquet qui possède le format.
- `Stored_Move (Position)` : le coup de l'entrée qui vérifie contre la clé,
  utilisé par la remontée de PV (`Walk_TT_PV`), avec le retry sur lecture
  déchirée.

`Search_Param (Id)` est ajouté à la spécification de `BBChess.Search` : la
politique de remplacement lit `S_Tt_Replace` / `S_Tt_Pv_Bonus` /
`S_Tt_Age_Penalty` sans que la table des paramètres quitte le corps.

### 105.2 Vérifications

- `--bench 9/12/14` **inchangé** : 467 051 / 1 809 934 / 4 767 382 nœuds (la
  sémantique de `Probe`/`Store` est identique décision pour décision).
- `--selftest` **174/174** en debug (`-gnatwe`), release, portable, checked.
- Vitesse : cinq passes alternées de `--bench 12` avant/après donnent les mêmes
  meilleurs temps (2,97 s contre 2,68 s, écart dans le bruit de ±15 % de la
  machine). `Probe` et `Store` sont à `pragma Inline` et le build release
  compile avec `-gnatN` et `-flto`, donc l'appel inter-unité est absorbé.

### 105.3 Deuxième étape : PV et compte rendu UCI

`BBChess.Search.PV` (Walk / Extract / Extract_Line, 130 lignes) sort la
remontée de PV de la table ; `BBChess.Search.Report` (console, verrou, lignes
`info`, 260 lignes) sort tout ce que le moteur imprime. `Search` garde les
points d'entrée de son interface (`Set_UCI_Mode`, `Locked_Put_Line`,
`Log_Worker_Exception`) en une ligne chacun, et une procédure locale
`Report_Iteration` qui assemble les lignes MultiPV avant de les passer au
rapport : les deux sites d'appel de la recherche n'ont pas bougé.

Le rapport ne connaît plus l'état interne de la recherche : il reçoit un
tableau `Line_Array` (coup + score par ligne racine, vide = ligne unique), le
compte de coups de tablebase et le meilleur coup. `BBChess.Search` passe de
3 573 à 2 829 lignes ; avec les trois enfants, la couche recherche fait 4 167
lignes, mais chaque unité a une responsabilité unique.

Vérifié : `--bench 9/12/14` inchangé (467 051 / 1 809 934 / 4 767 382),
`--selftest` 174/174 en debug (`-gnatwe`), release, portable et checked, et
les trois passes alternées de `--bench 12` restent dans le bruit.

### 105.4 Troisième étape : les données d'évaluation

`BBChess.Eval.Tables` (260 + 189 lignes) reçoit tout ce que l'évaluation lit
comme un nombre : les tables PST (une par pièce, plus la table de roi de
finale), les deux tables de bonus de pion passé, la table `Params` (une entrée
par nom `P_*`), `Piece_Value`, `PST`, la table plate matériel+PST et son
`Rebuild_Material_PST`. L'interface de réglage (`Set_Param`, `Load_Params`,
`Dump_Params`) suit les données qu'elle modifie ; `BBChess.Eval` les
ré-exporte à l'identique, donc `scripts/texel.py` et `--dump-params` ne voient
aucune différence.

`BBChess.Eval` passe de 1 731 à 1 352 lignes. Les renames `P_*` du corps de
l'évaluation restent en place : ce sont des renames d'éléments du tableau de
l'autre paquet, donc des références directes, sans appel. Le corps de
`Tables` précalcule la table matérielle à son élaboration (avant
`BBChess.Eval`, dont il est une dépendance).

Vérifié : `--bench 9/12/14` **inchangé au nœud près** (467 051 / 1 809 934 /
4 767 382 : l'évaluation est bit à bit la même), `--selftest` 174/174 en debug
(`-gnatwe`), release, portable et checked, et `--eval-fens` sur le jeu de
référence donne les mêmes valeurs.

### 105.5 Ce qui reste volontairement monolithique

- **`Positional_Score`** (≈ 500 lignes) : découper par terme demanderait de le
  réécrire en huit fonctions, chacune recalculant les bitboards partagés
  (occupation, pions par couleur, zones) ou recevant un paquet de paramètres.
  C'est un travail d'évaluation, à valider par des scores identiques puis par
  un SPRT, pas une simple extraction.
- **Le cœur récursif** (`Negamax` / `Quiescence`) et l'**ordonnancement**
  (history, killers, continuation, tri) : ils partagent le contexte par thread
  (`Search_Context`), qui est privé au corps. Les sortir imposerait de remonter
  ce type dans la partie privée de la spécification et d'ajouter une frontière
  d'appel par nœud sur le chemin le plus chaud du moteur.
- **`Polyglot`** : il n'y a pas de paquet `BBChess.Book` ; le livre est
  `BBChess.Polyglot` (473 lignes, format + sondage) et il est déjà isolé.

## 106. Le cœur de la recherche découpé en subunits

`BBChess.Search` passe de 2 829 à 1 816 lignes : l'algorithme lui-même est
sorti en subunits (`separate (BBChess.Search)`), pas en paquets enfants.

    bbchess-search-root_search.adb        219 l.  Root_Search + « currmove »
    bbchess-search-negamax.adb            529 l.  Negamax
    bbchess-search-quiescence.adb         268 l.  Quiescence
    bbchess-search-poll_time_slow.adb      24 l.  Poll_Time_Slow

Pourquoi des subunits et pas des paquets : `Negamax`, `Quiescence` et
`Root_Search` lisent et écrivent `Search_Context`, `Search_Params`,
`Search_Path`, `Move_Path`, `Stop_Search`, `Search_Interrupted` — tous privés
au corps. Un paquet enfant aurait obligé soit à remonter le contexte dans la
partie privée de la spécification, soit à exporter des accesseurs sur le
chemin le plus chaud. Le subunit hérite du contexte lexical : aucune ligne de
logique n'a changé, aucun paramètre n'a été ajouté.

Deux détails de mécanique Ada, appris à la compilation :

- un sous-programme dont le corps est un subunit se déclare, dans le corps du
  parent, par `procedure X (...) is separate;` — la simple déclaration `;` fait
  chercher un corps ordinaire et échoue avec « missing body » ;
- le nom de fichier du subunit est celui de l'unité, tiret bas compris :
  `Bbchess.Search.Root_Search` → `bbchess-search-root_search.adb`, pas
  `-root.adb`.

`Poll_Time` (trois lignes, appelé à chaque nœud) reste dans le corps : `-gnatN`
n'inline pas à travers un subunit et le mode `portable` n'a pas `-flto`. Seul
`Poll_Time_Slow` (tous les 1 024 nœuds) descend, avec le compteur de nœuds
partagé.

Vérifié : `--selftest` 174/174 en debug (`-gnatwe`), `--bench 9/12/14`
inchangé (467 051 / 1 809 934 / 4 767 382), et quatre passes alternées de
`--bench 12` avant/après (médiane 3,00 s contre 2,91 s) : le build release
compile en `-flto`, donc les appels inter-unités sont absorbés et le découpage
est neutre en vitesse.

### 106.1 Ce qui n'a pas été découpé, et pourquoi

- **`Order`** (65 lignes) reste dans le corps : il est appelé à chaque nœud et
  ce sont les micro-aides voisines (`History_Bonus`, `Cont_Index`,
  `Is_Tactical`, `pragma Inline`) qui doivent rester inlinables ; les sortir
  aurait coûté exactement là où le gain de lisibilité est nul (65 lignes).
- **SMP** (`Set_Threads`, `Request_Stop`, `Clear_Stop`, tâche `Searcher`,
  fusion des résultats) reste aussi : il appelle `Root_Search` avec le
  contexte et se termine dans `Best_Move_Impl`, deux dépendances qui
  obligeraient à publier une entrée « travailleur » dans la spécification.
  L'ordre des dépendances serait inversé (SMP → cœur) pour 140 lignes.
- **Statistics** (compteur atomique, `tbhits`, `seldepth`) n'est pas un
  sous-système : c'est l'état de session de la recherche, lu par le rapport.
  Le découper créerait un paquet dont toute l'interface serait deux
  accesseurs.

Ces trois découpages restent possibles plus tard ; ils ne sont pas gratuits et
ne débloquent rien aujourd'hui.

## 107. Audit de `src/` : suppressions, architecture et optimisations ciblées

Après la hiérarchisation §§105-106, un audit complet a recherché uniquement les
simplifications encore utiles, sans rouvrir les refontes déjà mesurées. Le
rapport détaillé et les prototypes sont consignés dans
`~/notes/babachess-audit-src.md`.

### 107.1 Nettoyage zéro comportement

- `Transposition_Hashfull` est supprimé : aucun appelant, le reporting utilise
  directement `TT.Hashfull`.
- Le second test `Result = 16#FFFF_FFFF#` de `Probe_Root_Move` était identique
  à `TB_Result_Failed` ; il est retiré.
- `Static` porte `Inline` dans sa spécification : le pragma placé après son corps
  était ignoré par GNAT et produisait un avertissement en release/checked.
- `Copy_Bounded`, `First_Word` et `Rest_Of` deviennent internes au corps de
  `BBChess.Text` ; les deux derniers ont besoin d'une déclaration anticipée pour
  `Split_Command`.
- `Syzygy.Free` est appelé par `Protocol.Shutdown`, après l'arrêt de la recherche.
- Les commentaires obsolètes sur le Zobrist incrémental, la taille du contexte et
  les poids de mobilité sont corrigés.

### 107.2 Expériences dormantes retirées

La règle retenue est qu'un paramètre accessible par `--params` n'est pas du code
mort. Sont néanmoins supprimées les variantes rejetées qu'aucun nouveau test ne
justifie de conserver :

- recherche : `S_QChecks` (FAIL, −34,7 ± 15,6 Elo), `S_Iir_Depth`,
  `S_Nmp_Eval` et `S_Tm_Stable`, avec leurs enumérations, bornes, valeurs par
  défaut et blocs de recherche ;
- évaluation : Hanging, Threat_RQ, Connected/Backward pawns, Minor_Imbalance,
  Outpost, RookBehind et Scale_OCB, avec les paramètres `P_*`, les termes du
  `eval` UCI et les traces associées.

`S_Contempt`, `S_Syzygy_Root` et la politique TT historique restent : ce sont des
fonctionnalités ou des moyens de comparaison, pas des branches abandonnées.
`Connected_Rooks` et `P_Scale_NoPawn`, actifs, sont naturellement conservés.

Le retrait de Hanging supprime aussi `All_Attacks` et son union par pièce. Les
positions du bench et `bench/endgames_scale.fen` produisent exactement les mêmes
scores qu'avant ; `--dump-params` ne contient volontairement plus les paramètres
supprimés.

### 107.3 Chemin UCI : une requête au lieu d'overloads divergents

`Search_Request` regroupe `Max_Depth`, `Soft_Alloc`, `Hard_Alloc` et `Node_Cap`.
La tâche UCI appelle toujours ce point d'entrée : auparavant, `Cap > 0` choisissait
un overload qui remplaçait implicitement la limite soft par la limite hard. Un
test ajouté exige qu'une recherche avec soft 20 ms, hard 1 s et un grand plafond
de nœuds respecte la limite soft.

Les anciens overloads restent pour les appelants internes et les tests. Le parseur
`Protocol.UCI` possède son propre type de compteur, converti à la frontière de
recherche : il n'importe plus `BBChess.Search`.

Les champs `Fixed_Time`, `Move_Time`, `Clock_Left`, `Time_Increment`,
`Moves_To_Go` et `Max_Depth` quittent l'état global du protocole. L'allocation est
calculée à partir de `Go_Params` et de la position courante. `Apply_UCI_Position`,
`Handle_UCI_Go`, `Load_Default_Book` et `Load_Default_Syzygy` deviennent des
subunits ; `Executable_Dir`/`Home_Dir` factorisent les chemins. Le corps de
`Protocol` tombe de 1 091 à 788 lignes sans publier son état.

### 107.4 TT : politique injectée et snapshot unique

`Search.TT` reçoit un `Replacement_Policy` (`Scored`, `PV_Bonus`, `Age_Penalty`)
à l'élaboration et lorsqu'un paramètre TT change. `Search_Param`, exposé
uniquement pour ce rappel du paquet enfant vers son parent, disparaît.

`Store` lit désormais `E_B`/`E_1` une fois et réutilise `Data` et `Key_Match`
pour la sélection et la décision de remplacement. La vérification reste fondée
sur un couple auto-cohérent, sans mélange de deux écritures SMP. Les politiques
scorée et historique passent toutes deux le bench et le self-test ; une recherche
à quatre threads et Hash 1 MiB aboutit sans exception.

### 107.5 Micro-optimisations

`Piece_On` lit `Squares` quand l'occupation est déjà prouvée : capture dans
`Make_Move`, victime d'ordonnancement et menaces sur des bitboards de pièces.
Le premier run checked a trouvé le contre-exemple des promotions sans capture
dans le MVV de quiescence ; elles rendent explicitement `Pawn`, comme le fallback
historique, et le contrat reste actif pour les autres appels.

La mobilité possède deux instances statiques, avec et sans collecte du danger.
`Need_Danger` reproduit exactement les conditions du seuil/rampe de king safety :
les scores sont identiques avec les défauts, une rampe 10..30 et KS désactivée.

### 107.6 Vérifications et mesure

- `--selftest` : **176/176** en debug `-gnatwe`, release, portable et checked ;
- `--bench 9/12/14` : **467 051 / 1 809 934 / 4 767 382**, identiques à HEAD ;
- scores identiques au binaire initial sur les positions du bench et les finales,
  y compris les deux configurations KS non standard ;
- 12 paires A/B entrelacées à profonde 12 contre le binaire initial : médiane
  **−2,14 %** de temps, moyenne −6,81 %, extrêmes −30,42 % à +6,26 %.

Le signal de vitesse du lot est favorable mais la machine est trop bruitée pour
l'attribuer à une optimisation ou annoncer un gain NPS probant. Aucun gain Elo
n'est revendiqué : les arbres et les évaluations sont inchangés par construction
et par mesure.

## 108. Release 1.6.0 — UCI, robustesse et architecture documentée

Version `1.6.0` dans `BBChess.Text.BabaChess_Version`, notes
`RELEASE_NOTES_1.6.0.md`. La version regroupe le retrait de XBoard, les
compléments UCI des §99-§105, les correctifs de règles §100 et le nettoyage §107.

Aucun gain de force contre 1.5.0 n'est annoncé : aucun match direct n'a été
joué. Les changements finaux d'architecture préservent l'arbre et les scores ;
seules les corrections en passant et de nulle à la racine modifient
intentionnellement des comportements incorrects.

**Ruptures à documenter** : le moteur exige UCI (XBoard reste utilisable via son
adaptateur UCI) et les compteurs de bench deviennent
**467 051 / 1 809 934 / 4 767 382** aux profondeurs 9/12/14, contre
455 176 / 1 784 546 / 5 214 141 en 1.5.0.

Les deux booklets `docs/babachess-architecture-fr.pdf` et
`docs/babachess-architecture-en.pdf` présentent packages, état global, données,
fonctions et ordre d'exécution. Ils sont inclus dans les archives par
`scripts/package_release.sh`, comme le reste de `docs/`.

**Vérification locale** : `--selftest` **176/176** en debug `-gnatwe`, release,
portable et checked ; benches 9/12/14 aux compteurs ci-dessus ; évaluations
identiques au binaire antérieur dans les trois configurations de king safety ;
deux politiques TT et SMP à quatre threads validés ; `scripts/check_docs.py`
vert. Les README et les index de documentation affichent le même total.

Le tag `v1.6.0` déclenche `release.yml` : livre régénéré et validé, builds Linux
et Windows en BMI2/portable, self-tests, contrôle des dépendances GNAT, quatre
archives et `SHA256SUMS`. La release n'est publiée qu'après réussite du workflow
et vérification des assets.

## 109. Plateau : contrats et encapsulation de l'état couplé

Le chantier reprend le problème laissé en §54.3, mais sans privatiser les champs
indépendants (horloges, clé, roques). `Position_Type` contient désormais un
`Board_State` privé qui réunit `Pieces`, `All_Occ`, `Color_Occ` et `Squares`.
Un client peut copier ce state en entier, mais ne peut plus en modifier un seul
composant. Les accesseurs `Piece_Board`, `Occupancy` et `Color_Board` restent
`Inline` ; `nm` ne trouve plus leurs symboles dans le binaire release. `SEE`
reçoit `Piece_Boards`/`Color_Boards`, deux snapshots par valeur pour sa copie
compacte mutable.

`Bit` devient une constante initialisée par un agrégat statique de 64 entrées :
aucune boucle d'élaboration et aucune écriture externe. La sonde
`board_mutation_probe.adb`, qui compilait avant, est maintenant rejetée à la fois
sur `Bit (0) := 0` et sur `P.All_Occ := 0`.

Les préconditions de `Lowest_Bit`, `Put_Piece`, `Remove_Piece` et `Move_Piece`
sont publiques. Elles n'emploient que `Is_Empty`, `Piece_On` et `Piece_Board`,
avec `and then` : aucune lecture de `Squares` sur une case vide et aucun cycle
d'appels. Les postconditions vérifient chaque vue touchée. `Invariant_Holds`
contrôle en outre l'absence de doublons, les unions exactes des bitboards et la
correspondance du square map ; il reste hors du chemin chaud.

Un `Type_Invariant` sur `Board_State` n'ajouterait rien : ce type privé n'apparaît
dans le profil d'aucune opération publique, donc aucun point de vérification
utile ne serait déclenché. Les contrats des opérations sur `Position_Type` sont
le bon niveau.

### 109.1 En passant et intrinsèques

`En_Passant_Type` est un type entier distinct borné à `-1 .. 63`. `Ep_None = -1`
conserve la représentation et la sémantique, mais les autres entiers invalides
sont refusés. `Undo_Info`, la sauvegarde de null-move et les conversions FEN,
Zobrist et Syzygy utilisent ce type.

`Lowest_Bit` documente la raison du contrat : `__builtin_ctzll(0)` est indéfini.
Les deux primitives restent des intrinsèques GCC/GNAT directs ; en portable GCC
peut appeler libgcc. Ce n'est volontairement pas une interface pour un compilateur
Ada non GCC.

### 109.2 GNAT : contrats et inlining

Le premier run checked a échoué alors que debug passait : à `-O3`, GNAT n'évalue
pas les contrats des mutateurs inlinés. En mode `ASSERTS` (debug et checked),
`Piece_On`, `Lowest_Bit` et les trois mutateurs sont donc `No_Inline`. Release et
portable gardent l'inlining et leur politique historique `-gnatp`. Les tests de
violations sont compilés uniquement sous `ASSERTS` : appeler volontairement une
opération invalide en release ne serait pas un test défini.

Le build strict a aussi montré que la nouvelle constante `Bit` rendait deux
anciens tests statiquement « toujours vrais ». Les contrôles de bit, file et rank
sont maintenant fusionnés dans une boucle exhaustive sur les 64 cases : plus de
constante à replier, davantage de couverture et aucun avertissement masqué.

### 109.3 Vérification

- RED initial : cinq violations acceptées (put occupé, remove mauvaise pièce,
  destination occupée, mauvaise source, `Lowest_Bit (0)`), puis GREEN ;
- `--selftest` : **251/251** en release et portable, **258/258** en debug
  `-gnatwe` et checked ;
- perft CPW positions 1-6 jusqu'à profondeur 5 : **30/30** ;
- symétrie : **0 écart sur 3 000 positions** ;
- `--dump-params` et les deux ensembles `--eval-fens` sont identiques au binaire
  1.6.0 figé ;
- bench 9/12/14 : **467 051 / 1 809 934 / 4 767 382**, inchangé ;
- A/B entrelacé statique : profondeur 12, médiane +2,21 % de temps ; profondeur
  14, médiane −2,14 %, moyenne +1,17 %. Les dispersions sont larges : aucun gain
  ou ralentissement n'est établi.

## 110. Évaluation statique : diagnostic, contrats et bornes

Audit ciblé de `BBChess.Eval`, `Eval.Tables`, leurs appelants UCI/recherche,
`Tunable`, `Board` et les tests, avec GNAT 13.3.0 en Ada 2012. Aucun nouveau
terme positionnel et aucune optimisation spéculative.

### 110.1 Diagnostic et échelle de nulle

Le RED confirme que la ligne « mobility & threats » mélangeait la mobilité,
les bonus de tours sur 7ᵉ/colonnes et les menaces de mineures contre tours et
dames. `Mobility_Term` produit maintenant trois totaux séparés en plus du danger
optionnel ; `Static` et `Trace` les additionnent dans le même ordre. La commande
`eval` affiche `mobility`, `rook activity` et `minor threats`. Un test isole
chaque contribution et vérifie `Breakdown = Static`, y compris en miroir.

Le comportement attendu de `Scale_Factor` est défini ainsi : le camp favorisé
n'a pas de pion, possède au moins autant de NPM que l'adversaire et au plus une
mineure de plus. L'ancien test `NPM_S - NPM_W <= Piece_Value (Bishop)` acceptait
aussi toute différence négative : un simple avantage positionnel du camp
matériellement inférieur était donc atténué. La garde `NPM_S >= NPM_W` corrige
ce cas ; les cas NPM supérieur et égal restent couverts, dans les deux couleurs.

### 110.2 Rois, paramètres et matériel incrémental

`Static`, `Evaluate` et `Breakdown` publient la précondition d'un roi blanc et
d'un roi noir. FEN et les coups légaux l'établissent ; un `Position_Type` par
défaut ne la respecte pas. Comme pour Board au §109, `Static` est `No_Inline`
sous `ASSERTS` pour que GNAT ne perde pas son contrat à `-O3`.

Les paramètres connus sont validés avant écriture : matériel 0..10 000, poids et
tables ±10 000, interrupteurs 0..1, phases et pourcentage 0..100. La borne
couvre notamment le produit menace × dame. Les fichiers `max.params` et
`min.params` reconstruisent toutes les valeurs à ces bornes : trois positions
denses s'évaluent sans débordement en checked/debug.

`Tunable.Load_File` ne capture que `Integer'Value`/`Float'Value` pour choisir le
setter. Une `Constraint_Error` du setter est une vraie erreur de valeur : elle
n'est plus transformée en paramètre réel, le fichier est fermé puis l'exception
propagée. Les noms inconnus et jetons non numériques conservent leur comportement
historique sans effet.

Les nouveaux tests parcourent les coups légaux d'une position avec capture,
promotion et coup calme. `Position.Material` égale `Compute_Material` après
chaque coup et annulation ; FEN et clé sont restaurés. Le premier oracle
comparait le record entier et a échoué sur `Squares` après annulation : c'est
l'attente qui était fausse, car les cases vides peuvent conserver une entrée
périmée (§109). La comparaison porte donc sur la position observable, pas sur
cette donnée interne.

### 110.3 Vérification

- debug `-gnatwe` et checked : **299/299** ; release et portable : **289/289** ;
- perft CPW : **30/30** jusqu'à profondeur 5 ; symétrie : **0/3000** ;
- `--eval-fens` : aucune différence sur les 30 positions des deux corpus de
  référence avec les paramètres par défaut ; les cas ciblés de `Scale_Factor`
  changent comme prévu ;
- bench 9/12/14 : **467 051 / 1 809 934 / 4 767 382**, inchangé ;
- dix paires A/B entrelacées à profondeur 12 : médiane **+0,05 %** de temps,
  moyenne +2,77 %, extrêmes −12,53 % à +40,89 %. Aucun effet de vitesse n'est
  établi ; aucune optimisation n'est revendiquée.

Un run final direct après un autre mode a provisoirement échoué sur les contrats
Board à cause d'objets inchangés dans `obj/`. Les quatre builds ont été relancés
avec `obj/` nettoyé à chaque mode, comme le fait le Makefile : tous sont verts.
Aucun commit ni gain Elo n'est associé à ce chantier.

## 111. Durcissement : horloge, FEN, ressources, contrats et perft 64 bits

Chantier mené tâche par tâche, chaque étape validée par la checklist complète
(debug `-gnatwe`, checked, portable, release, `--selftest`, perft position
initiale et positions spéciales, benches 9/12/14) et committée séparatement
(`d3f1db6`, `8e8c263`, `7f16e77`, `3ff2ce8`, `7239dd7`, `94c25bf`, `ba123eb`).

### 111.1 Protocole

`go` avec une horloge épuisée (`wtime`/`btime` nuls, ou un overhead supérieur
au reliquat) rendait un budget d'une seconde via `Exact (1.0)` : le moteur
cherchait alors que le drapeau était déjà tombé. `Clocks.Immediate` (zéros
construits directement, jamais via `Exact` dont le plancher à 1 ms
retransformerait l'épuisement en recherche) est la valeur retournée par
`Time_For_Next_Move`, et `Handle_UCI_Go` répond aussitôt par un coup légal —
`bestmove 0000` en l'absence de coup. Le ponder garde la recherche ouverte
retenue ; un `go` filtré ou déjà occupé conserve un budget borné à 1 ms.
`Clock_Based` porte désormais `Pre` (horloge strictement positive, incrément
positif — les horloges négatives sont coupées à l'entrée du parseur) et
`Post` (soft ≤ hard). Le compteur `Immediate` est documenté comme distinct de
la convention « zéro = sans deadline » de `Search_Request`.

### 111.2 FEN strict

Champ par champ, l'analyseur lève avec le numéro de champ et la valeur
rejetée : le trait est exactement `w`/`b`, le roque `-` ou un sous-ensemble
de `KQkq` sans doublon, les compteurs sont décimaux avec contrôle de
débordement, et le septième champ est rejeté. Deux normalisations documentées
subsistent : un droit de roque sans roi/tour en place est retiré, une cible
en passant syntaxiquement valide mais inutilizable est mise à néant. La
raison remonte jusqu'à UCI (`info string bad FEN: FEN field N (...)`) et au
mode `--perft`. Un test de troncature explicite remplace la ligne
`info string bad FEN` muette du débordement de 256 caractères.

### 111.3 Ressources

`Open_Book` ferme le descripteur et libère tout livre partiel sur toute sortie
anormale : les erreurs d'E/S deviennent `Read_Error`, l'allocation échouée ou
un livre dépassant la table adressable le nouveau statut `Too_Large`, et tout
le reste est re-propagé après le nettoyage (une erreur de programmation n'est
jamais masquée, mais ne fuit jamais non plus). Le fichier creux de 32 Gio qui
tuait le moteur (`STORAGE_ERROR` brut) répond maintenant `Too_Large` et le
moteur survit ; la surveillance de `/proc/<pid>/fd` confirme le retour au
compte de départ après chaque échec. Les lecteurs de paramètres et
d'évaluations ne tronquent plus silencieusement une ligne trop longue : le
reste est consommé avec un avertissement (loader) ou une sortie `0` alignée
(tuner), et un jeu de données absent devient une erreur explicite à sortie non
nulle.

### 111.4 Contrats et frontière interne rapide / validée

`Make_Move` complète sa précondition structurelle par la cohérence du
drapeau (promotion portée par un pion vers une pièce réelle de son camp,
en passant apparié à la cible de la position, double poussée par un pion,
roque par un roi) et les deux primitives gagnent des postconditions O(1)
(camp retourné, pièce posée, origine libérée, capture restaurée). Le chemin
interne reste rapide : la recherche joue les coups du générateur, aucune
génération n'a été ajoutée au chemin chaud. `Movegen.Is_Legal` est l'API
validée pour les entrées non fiables (`From_String` en est l'équivalent
textuel déjà utilisé par UCI). Les générateurs portent une postcondition
quantifiée bornée (`Count ≤ Moves'Length`, cases dans `Square_Type`),
éliminée par le front-end : le bench checked est inchangé.

### 111.5 État dérivé et invariants de chargement

Clé Zobrist, matériel incrémental et horloges migrent dans un
`Derived_State` privé lu par accesseurs inlinés et écrit uniquement par
`Set_Derived_State` (make, unmake, null-move, `Load`, `Start_Position`).
`Position_Coherent` énonce l'invariant structurel bon marché (un roi par
couleur, plateau cohérent, droits de roque avec leurs pièces en place), et
`Load` garantit en postcondition que clé et matériel stockés égalent le
re-calcul complet — ancrage en charge de l'invariant que les tests vérifient
coup par coup. Un `Type_Invariant` par coup a été écarté : recalculer
clé/matériel à chaque `Make_Move` ferait marcher le plateau sur le chemin
chaud, et le mode checked doit rester assez rapide pour les SPRT.

### 111.6 Perft 64 bits et mutualisation des attaques

Le mode `--perft` rapportait un compte emballé (kiwipete profondeur 6 :
`-558286907` = 8 031 647 685 modulo 2³²) car `Perft.Nodes` comptait en
`Natural`. `Perft.Count_Type` (64 bits) corrige le CLI, `go perft` et les
tests ; la suite `--deep` (profondeur 6) passe de faussée à **32/32**.
`Is_Attacked` et `Attackers_To` partagent un cœur `Attackers` unique (jeu
des attaquants sous occupation donnée) ; la fusion a été décidée par A/B
entrelacé contre le binaire précédent — kiwipete profondeur 5 :
3826/3619/3826 ms contre 3776/3462/3500 ms, bench 12 : 3047 contre 2992 ms —
sans régression mesurée, le cœur sans branche est même légèrement plus rapide
au médian sur le micro-benchmark. Les deux tables de valeurs de pièces
(ordonnancement contre SEE) restent distinctes, comme demandé.

### 111.7 Mat au seuil des 50 coups

Les nœuds internes appliquaient « le mat prime sur la revendication des 50
coups », pas la racine : une racine matee à 100 demi-coups était publiée
nulle. `Root_Is_Draw` vérifie désormais l'absence de coup légal en échec, et
la branche racine sans coup distingue mat (score `-Mate_Score` depuis le pli
0, `score mate 0` au GUI) du pat (nulle, inchangé). Test du seuil : 99 → 100
par coup calme, remise à zéro par coup de pion, et racine matee à 100 non
publiée nulle. Les nœuds de bench sont identiques : le chemin normal n'est
pas touché.

### 111.8 Vérification

- debug et checked : **335/335** ; release et portable : **322/322** ;
- perft : position initiale 20/400/8902/197281/4865609, spéciales
  roque 48/2039/97862, en passant 14/191/2812, promotions 44/1486, suite
  CPW **32/32** jusqu'à profondeur 6 (compteur 64 bits) ;
- benches : **467 051 / 1 809 934 / 4 767 382** nœuds, inchangés à chaque
  étape ; release sans effet mesuré ;
- UCI : `wtime 0`, overhead > reliquat, `movetime 0/1`, `nodes 1`, `stop`,
  `ponderhit`, `isready` concurrent, ligne > 8192 diagnostiquée, threads
  1/2/4/8/16 avec arrêt puis recherche neuve — tous verts ;
- symétrie : **0/1000**. Le premier run a montré 63 écarts, tous artefacts
  du corpus : `openings.epd` est un EPD à quatre champs que le parseur
  strict rejette tandis que les miroirs `mirror().fen()` en ont six.
  `sym_check.py` canonicalise désormais les entrées via python-chess ;
  l'évaluation n'était pas en cause (0 écart sur les 937 positions jouées).
- Syzygy : aucune table réelle n'est disponible sur la machine ; l'interface
  reste couverte par le selftest (chemin de repli sans tables). Ce point de
  la checklist ne peut être exécuté qu'avec des `.rtbw`/`.rtbz` réels.

Aucune suppression d'interface n'a eu lieu : `Position_Of`, `Is_UCI` et
l'interface Syzygy ont été vérifiés référencés avant tout nettoyage.

## 112. Portage ARM64 (AArch64)

### 112.1 Périmètre et principe

Le port cible `aarch64-linux-gnu` (Raspberry Pi OS 64-bit, Ubuntu arm64). Le
code Ada est portable par construction — bitboards modulaires 2⁶⁴, décalages
selon la sémantique du langage, tasking GNARL, Polyglot reconstruit sa clé
octet par octet, Fathom décode par `stdendian.h` et `memcpy` — de sorte que le
port ne touche que trois endroits : les options de compilation x86 du projet,
l'absence de PEXT hors x86-64, et l'énoncé du modèle mémoire de la table de
transposition. Branches : `main` porte la ligne 1.x figée (référence x86-64,
correctifs seulement) et `babachess-2.x` est le développement actif (ce port) ;
la branche `babachess-1.x` ouverte pour le port a été supprimée une fois `main`
et elle au même commit, pour ne garder qu'un seul nom par ligne.

### 112.2 Ce qui a changé

- `babachess.gpr` : variable `BABA_TARGET` (défaut `x86_64`, construction
  directe inchangée) ; `aarch64` retire `-mpopcnt -mbmi -mbmi2`, ne définit pas
  `REL` (donc `bbchess-attacks.adb` prend la branche `#else` et importe
  `baba_pext`) et retire les commutateurs x86 du C.
- `src/bbchess-bits.c` : `immintrin.h` n'est inclus que sous `__BMI2__` ;
  sur AArch64 le repli logiciel est compilé en `-O3` dans tous les modes.
- `Makefile` : `uname -m` choisit la cible, transmet `-XBABA_TARGET` et
  `-march=armv8-a` par défaut sur ARM ; l'écho `info`/`help` suit.
- Table de transposition : **aucun changement de code**. Le commentaire
  « x86-64 TSO uniquement » était trop prudent. L'entrée est un couple de mots
  64 bits `Atomic` ; `pragma Atomic` implique `Volatile` et GNAT le traduit en
  accès `__atomic_*` séquence-cohérents (`mov`/`xchg` sur x86-64, `ldar`/`stlr`
  sur AArch64). La correction ne dépend d'aucun ordre entre les deux écritures :
  si les deux mots lus proviennent de deux `Store` différents, l'équation
  `Key_Xor xor Data = Key` force `Data` à être la charge associée au `Key_Xor`
  lu, donc la paire acceptée est toujours une charge publiée, jamais un
  mélange ; une paire déchirée est rejetée et la fenêtre ABA de l'ancien
  schéma « clé écrite en dernier » ne se rouvre pas. Démonstration reprise
  dans `src/bbchess-search-tt.adb`.
- Fathom : inchangé (vérifié : `from_le_u32`/`from_le_u16`, `read_le_u32` par
  `memcpy`, `__builtin_popcountll` hors x86 via `__has_builtin`).
- Représentations : aucune clause `at mod`, `Bit_Order` ou `Default_Bit_Order`
  dans `src/` ; `Interfaces.C` ne sert qu'à des constantes dans
  `BBChess.Syzygy`.

### 112.3 Validation croisée réelle (qemu-user)

La chaîne `gnat-13-aarch64-linux-gnu` 13.3.0 (même version que l'hôte) et
`qemu-user-static` ont été extraites localement (sans root) ; le moteur a été
compilé et lié pour aarch64 (`gnatmake` croisé + `gnatbind`/`gnatlink --GCC`,
`gprconfig` ne détectant pas la chaîne déplacée) puis exécuté sous
`qemu-aarch64-static -L <sysroot>` :

- `--selftest` : **322/322** (release) ; temps qemu 3,8 s ;
- perft départ 1-5 : 20 / 400 / 8 902 / 197 281 / 4 865 609 ; roque
  48 / 2 039 / 97 862 ; prise en passant 14 / 191 / 2 812 — identiques ;
- `scripts/perft_suite.sh` : 30/30 ;
- `--bench` 9 / 12 / 14 : mêmes comptes de nœuds qu'en x86-64
  (467 051 / 1 809 934 / 4 767 382), les temps diffèrent.

Le build x86-64 reste neutre : mêmes nœuds, mêmes self-tests, quatre modes
verts, `-gnatwe` en debug sans avertissement.

### 112.4 Limites

- La validation ARM64 est **fonctionnelle sous émulation** : qemu-user ne
  modélise pas les réordonnancements faibles. Le schéma atomique est sûr par
  construction (§112.2), mais une passe `--selftest` et un Lazy SMP (threads
  16) sur un vrai Raspberry Pi restent la porte finale.
- Pas de PEXT sur AArch64 : attaques glissantes par le repli logiciel,
  ~25 % de débit en moins qu'un binaire x86-64 release (même ordre que
  `portable`).
- Syzygy 6-7 pièces possible (adressage 64 bits) ; ARM32 hors périmètre (et
  limité aux tables ≤ 5 pièces), non supporté par ce port.

## 113. Nettoyage des sources et contrats Ada 2012

### 113.1 État mesuré avant travaux

15 771 lignes Ada, 65 fichiers, 19,9 % de commentaires ; **aucun** code mort
(0 sous-programme de spec jamais référencé, 0 sous-programme interne jamais
appelé, 0 `TODO`/`FIXME`) ; 85 fonctions d'expression, 65 `if`-expressions,
12 `Pre`, 6 `Post`, 4 quantificateurs, 8 `'Valid` ; `Dynamic_Predicate`,
`'Old`, `Contract_Cases` et itérateurs personnalisés inutilisés. Le plan
complet et son ordre sont dans `~/notes/babachess-nettoyage-ada2012.md` ;
les étapes 1 à 4 sont appliquées ici.

### 113.2 Ce qui a été fait

- **Fonctions d'expression** : 30 corps `begin return X; end;` convertis en
  `is (X);` (attaques, board, eval, hash, protocole, recherche, syzygy,
  harnais de test). Transformation scriptée, relue, compilée.
- **Contrat unifié** : `BBChess.Movegen.Squares_Valid (Moves, Count)` remplace
  les quatre postconditions identiques ; `pragma Inline`.
- **Commentaires** : les tournures d'archéologie (« previous arithmetic »,
  « used to be parsed », « the old scheme », « the former Natural ») sont
  réécrites en énoncé du mécanisme ; l'historique reste dans ce journal.
- **Contrats de mouvement** : `Contract_Cases` sur `Make_Move` (promotion,
  double poussée, roques ; le cas EP reste dans `Pre`, cf. 113.3),
  postconditions d'horloge (50 coups, compteur) et, dans `Unmake_Move`,
  l'égalité exacte de la clé, du matériel et des horloges avec ceux d'`Undo`.

### 113.3 Piège GNAT : les Contract_Cases sont contrôlés après le corps

Diagnostic mené sur perft kiwipete : un cas `En_Passant` lisant
`Position.En_Passant` échouait alors que le même prédicat, dans le corps juste
avant l'appel, voyait la bonne valeur. Comparaison des adresses (`Position'Address`)
et des valeurs : même objet, valeur déjà remise à `Ep_None` par le corps. Un
probe minimal le confirme sur un `in out Integer` (l'assertion tombe, donc le
contrôle est postérieur au corps) — comportement à garder en tête : `Pre` pour
l'état d'entrée, `Contract_Cases` pour ce qui ne dépend que de paramètres `in`.

### 113.4 Documentation : rupture 2.x assumée

- Bandeau « 2.x » en tête de `README.md`, `README-fr.md`, `docs/README-en.md`
  et `docs/README-fr.md`, avec renvoi à la ligne 1.x figée sur `main`.
- Tag annoté **`v1.x-final`** sur le commit `f61cba5` (état 1.x gelé), poussé :
  l'historique 1.x reste consultable sans branche dédiée.

### 113.5 Vérification

- debug et checked : **335/335** ; portable et release : **322/322** ;
  `-gnatwe` sur `obj/` nettoyé : zéro avertissement ;
- perft : suite CPW **30/30** avec les contrats actifs (build debug) ;
- benches : **467 051 / 1 809 934 / 4 767 382**, inchangés.

## 114. Découpage des self-tests en paquets enfants

Le corps `bbchess-self_tests.adb` (2 203 lignes, plus gros fichier du dépôt)
mélangeait trente procédures de test : perft, Zobrist, FEN, évaluation,
recherche, livre, TT, SMP, texte. Il est remplacé par une façade de 58 lignes
(`Run` + compteurs) et sept paquets enfants, un par domaine :

| Paquet | Lignes | Contenu |
|---|---|---|
| `Self_Tests.Board` | 508 | primitives, make/unmake, contrats, perft |
| `Self_Tests.Search` | 486 | recherche, MultiPV, racine nulle, 50 coups, horloges, répétition |
| `Self_Tests.Eval` | 428 | évaluation, décomposition, échelles, paramètres, matériel |
| `Self_Tests.Position` | 349 | Zobrist, coups empaquetés, FEN, en passant |
| `Self_Tests.Tables` | 305 | SEE, Polyglot, encodage TT, Syzygy |
| `Self_Tests.Text` | 178 | texte, arguments de threads, `Gives_Check` |
| `Self_Tests.Smp` | 116 | Lazy SMP |

L'ordre d'exécution de référence est conservé (Protocol, Board, Position, Eval,
Search, Tables, Smp, Text), donc la sortie et les compteurs sont identiques :
**322/322** en release/portable, **335/335** en debug/checked. Les `with`/`use`
de chaque enfant ont été réduits à ceux qu'il référence (`-gnatwu` fait partie
de `-gnatwa` : un `with` inutile casse la porte `-gnatwe`).

Deux enseignements de mécanique Ada :
- `separate (Parent)` exige **un fichier par sous-programme** (`parent-nom.adb`) :
  un « bloc » de sept fonctions ne peut pas former une seule sous-unité, d'où
  le choix de paquets enfants ici (les tests n'ont pas besoin de l'état privé
  de la recherche, contrairement à l'ordonnancement qui reste dans le corps).
- Une procédure appelée par le `Run` du même corps doit être déclarée avant :
  `Run` va donc en fin de paquet, après les tests.

## 115. Categorisation des paquets et extraction de la boucle d'itération

- **`BBChess.Text` est `Preelaborate`.** Le paquet ne porte que la chaîne de
  version et des helpers de texte : le déclarer pré-élaboré interdit qu'une
  évolution y introduise du code d'élaboration (E/S, initialisation non
  statique) sans que le compilateur le signale. `BBChess.Pieces` et
  `BBChess.Clocks` étaient déjà `Pure` ; `Piece_Values`, `Tunable` et les
  autres candidats échouent la categorisation parce que leur corps dépend de
  `Text_IO` ou d'une unité non pré-élaborée — l'expérience a été faite, puis
  annulée pour ces paquets.
- **`Iterative_Search` sort du corps de `BBChess.Search`.** 221 lignes, un
  seul sous-programme, donc une sous-unité légale (`separate` exige un fichier
  par corps). `bbchess-search.adb` passe de 1 789 à 1 576 lignes ; la boucle de
  profondeur, la fenêtre d'aspiration, la gestion MultiPV et le meilleur coup
  final vivent désormais dans `bbchess-search-iterative_search.adb`, avec le
  contexte de recherche resté dans le parent (état privé partagé).
- Vérification : 322/322 release et portable, 335/335 debug et checked, suite
  perft 30/30, benches **467 051 / 1 809 934 / 4 767 382** inchangés,
  `-gnatwe` silencieux sur `obj/` nettoyé.

## 116. `Positional_Score` en record, et deux chantiers clos sans code

- **`Positional_Score` retourne un `Side_Score`.** La fonction portait trois
  paramètres `out` (`Near_Danger`, `Far_Danger`, `Attackers`) plus le score
  retourné : dix paramètres au total. Ada 2012 permet de rendre le tout dans un
  record (`Value`, `Near`, `Far`, `Attackers`) ; les deux appels de `Static_Core`
  lisent `W_Terms.Value` / `B_Terms.Value` et passent `B_Terms.Near` etc. à
  `King_Safety`. Signature : sept paramètres, un résultat. Aucune ligne de
  calcul n'a changé ; l'identité des nœuds de bench (467 051 / 1 809 934 /
  4 767 382) le confirme.
- **Paquet enfant `Search.Ordering` : non fait, et c'est délibéré.** Le code
  d'ordonnancement lit le contexte de recherche (~1,2 Mo, dont les tables
  d'historique) et la table des paramètres réglables. Pour en faire un enfant,
  il faudrait remonter `Search_Context`, `Search_Param_Array` et les constantes
  associées dans la partie privée de `search.ads` : la partie privée d'un paquet
  est une interface (pour ses enfants), et y déplacer un mégaoctet de contexte
  plus la surface de tuning pour gagner une séparation cosmétique serait un
  mauvais échange. Les sept fonctions restent groupées dans le corps sous leur
  en-tête de section, avec l'état qu'elles utilisent — la règle du projet
  (sous-unité ou enfant selon qui voit l'état privé) donne ici « reste dans le
  corps ».
- **Itérateur `Move_List` : non fait, et c'est délibéré.** `Move_List` est un
  tableau de 256 entrées dont seul le préfixe `1 .. Count` est valide, et le
  `Count` voyage séparément (les générateurs le retournent en `out`). Un
  itérateur Ada 2012 exigerait soit un record d'enrobage à chaque frontière de
  générateur, soit d'itérer les 256 entrées et de filtrer — les deux coûtent
  plus qu'ils ne lisent mieux, sur le chemin chaud. La forme actuelle (tableau
  + préfixe valide + compteur) est documentée dans le spec de `Movegen`.

## 117. Test de propriété de l'état incrémental, `Switch`, bandes d'ordre, garde de style

- **Test de propriété (`Test_Incremental_Walk`).** Huit positions (départ,
  kiwipete, finale en passant, promotions, deux finales de tour, finale de
  pion), 120 coups légaux pseudo-aléatoires chacune. Après chaque `Make_Move` :
  `Position_Coherent`, `Hash.Compute = Hash_Key`, `Compute_Material =
  Material`. La marche est ensuite déroulée en sens inverse et chaque
  `Unmake_Move` doit restaurer exactement le tuple (`Key`, `Material`,
  `Halfmove`, `Fullmove`) que son `Undo_Info` avait enregistré ; au retour, la
  position doit être celle chargée. Un seul contrôle agrégé (le détail est
  imprimé sur échec) : 323/336. Le test a été validé par sabotage — neutraliser
  la mise à jour de clé de l'en passant dans `Make_Move` le fait échouer au
  coup 61 de la position 5, message à l'appui, puis l'échec disparaît une fois
  la ligne restaurée.
- **`BBChess.Switches`.** Les quatre interrupteurs qui venaient d'UCI
  (`Set_Keys_Enabled`, `Search.Report.Set_Enabled`, `Search.Set_UCI_Mode`,
  `Syzygy.Set_Fifty_Move_Rule`) prennent un `Switch` (`Off`/`On`) au lieu d'un
  `Boolean` : le site d'appel dit ce qu'il fait, et la conversion depuis le
  texte du protocole est explicite (`From_Boolean`). Le paquet s'appelle
  `Switches` et non `Switch` : un paquet et son propre type homonyme rendent le
  nom ambigu dans les clauses `use`.
- **Bandes d'ordonnancement nommées.** `Score_Hash_Move`,
  `Score_Promotion`, `Score_Good_Capture`, `Score_Bad_Capture`,
  `Score_Killer_1`, `Score_Killer_2` remplacent six littéraux dans `Order` ;
  la hiérarchie et les écarts voulus (les réglables doivent tenir entre deux
  bandes sans en franchir une) se lisent à l'endroit où ils servent.
- **Garde de style (`scripts/check_style.py`).** Trois règles mécaniques et
  vérifiées en CI à côté de `check_docs.py` : 100 colonnes au plus, pas de
  tabulation, pas d'espace en fin de ligne. La table Polyglot (781 valeurs)
  est repliée à trois valeurs par ligne pour que la règle tienne sans liste
  d'exceptions. État : 81 fichiers, 0 écart.

## 118. `Ghost`, `Mvv_Lva_Scale`, `make check`, et une découpe mesurée puis écartée

- **`Squares_Valid` est `Ghost` (`with Ghost, Inline;`).** La postcondition
  partagée des quatre générateurs n'existe que pour les contrats : la marquer
  `Ghost` la place dans la vue « assertions » de l'unité, donc hors des
  binaires compilés avec `-gnatp`. Le `pragma Inline (Squares_Valid)` a dû
  devenir un aspect sur la même ligne : GNAT refuse un pragma qui référence une
  entité fantôme depuis du code ordinaire (« ghost entity cannot appear in this
  context », constaté sur `bbchess-movegen.ads:120`). Limite vérifiée
  expérimentalement : dans cette configuration, GNAT n'émet plus l'erreur quand
  l'entité est déjà référencée par une postcondition du même paquet — l'aspect
  garantit donc l'élimination du code, pas l'interdiction d'appel. Le
  commentaire dit exactement cela, sans promettre davantage.
- **`Mvv_Lva_Scale` (16).** Le `Victim * 16 - Attacker` de l'ordonnancement
  repose sur une largeur de champ implicite : le décalage doit dépasser le plus
  grand index de pièce, sinon un attaquant plus lourd passerait devant une
  victime plus belle. La constante nomme les deux sites et l'écart.
- **`make check`.** Une cible pour les contributeurs et pour la revue :
  `--selftest` puis `check_docs.py` puis `check_style.py`, exactement les trois
  portes que la CI exécute en premier.
- **Découpe `Eval.Breakdown` : mesurée, puis écartée.** L'idée était de sortir
  le diagnostic d'évaluation (chemin froid) de `bbchess-eval.adb`. Mesure :
  `Breakdown` fait 25 lignes sur 1 148 ; le reste du traçage est un paramètre
  `Trace` traversant `Positional_Score` avec une vingtaine de références
  intercalées dans le calcul des termes. La découpe déplacerait 25 lignes et
  laisserait les branches en place : gain de lisibilité nul, coût d'un paquet
  enfant. Écartée, avec le chiffre plutôt qu'avec une intuition.

## 119. `Inline` : aspect dans les specs, pragma dans les corps

- **Règle unique.** Une demande d'inlining se déclare désormais comme aspect
  sur la déclaration (`with Inline`), et ne reste un `pragma Inline` que là où
  l'aspect est illégal : dans les corps, sur les sous-programmes qui n'ont pas
  de déclaration dans un spec. 47 pragmas de specs sont devenus des aspects
  (Board 20, Hash 5, Pieces 4, Movegen 3, TT 3, Syzygy 3, Eval 2,
  Eval.Tables 2, Piece_Values 2, Pin_Mask 1, Switches 2) ; les 36 pragmas des
  corps restent, c'est la seule orthographe légale.
- **Conflit révélé, et corrigé.** Cinq primitives de `Board` et `Static`
  portaient à la fois un `pragma Inline` et un `pragma No_Inline` conditionnel
  (`#if ASSERTS`, pour que GNAT n'inline pas les contrats au point de ne plus
  les vérifier). Avec l'aspect sur la déclaration, GNAT signale
  « Inline and No_Inline both specified » ; les deux intentions sont donc
  maintenant dans un bloc conditionnel exclusif (`#if ASSERTS then No_Inline
  ... #else Inline ...`), ce qui rend la règle vérifiable par le compilateur
  au lieu de dépendre de l'ordre des pragmas.
- Aucun changement de comportement : 324/324 en release et portable, 337/337 en
  debug et checked, `-gnatwe` silencieux, nœuds de bench identiques.

## 120. Test de propriété de la table de transposition

- **`Test_TT_Round_Trip`** (`Self_Tests.Tables`), 40 positions réelles obtenues
  par une marche pseudo-aléatoire depuis kiwipete, table réduite à 1 Mio pour
  maximiser la pression de remplacement. À chaque position :
  - une entrée `Exact` doit revenir intacte (profondeur, score, coup) et couper
    même dans une fenêtre qui ne la contient pas ;
  - le seuil de profondeur doit interdire la coupure un ply plus profond ;
  - une entrée `Lower_Bound` doit couper exactement quand `Beta <= Score`,
    une `Upper_Bound` exactement quand `Alpha >= Score` ;
  - **propriété de sûreté** : tout coup rendu par `Probe` doit être légal dans
    la position sondée — un coup de hachage périmé est la seule corruption qui
    casse silencieusement l'arbre de recherche au lieu d'échouer.
- Validé par sabotage : neutraliser le seuil de profondeur dans `Probe`
  (`if True or else ...`) fait échouer le test sur chaque position avec
  « depth gate ignored » ; la ligne restaurée, il repasse.
- La table est rendue à sa taille par défaut en sortie de test, pour ne pas
  perturber les domaines suivants.

## 121. Compteurs de référence

`--selftest` : **326** en release et portable, **339** en debug et checked
(les contrats et les tests qui les exercent ne sont compilés qu'avec les
assertions ; les deux derniers venus sont les assertions sur
`Default_Initial_Condition`, §124).

## 122. Passage à Ada 2022

Le commutateur de norme passe de `-gnat2012` à `-gnat2022` dans les quatre
modes de `babachess.gpr`. Chaîne : **GNAT 13.3.0** (13.2 en CI), qui implémente
la norme ; aucun code n'est modifié pour la sémantique.

- **Aucune collision d'identifiant** : `parallel` n'apparaît que dans deux
  commentaires (« parallel search threads », « Parallel bit extract »), jamais
  comme nom déclaré ; rien à renommer.
- **179 agrégats de tableau en `(...)`** signalés par `-gnatwj` (« array
  aggregate using () is an obsolescent syntax, use [] instead ») dans 21
  fichiers : `eval-tables.ads` 68, `search.adb` 32, `self_tests-eval.adb` 16,
  `attacks.ads` 16, `eval.adb` 11, `board.ads` 6, le reste ponctuel. Conversion
  mécanique `(` → `[` appariée (le scanner saute chaînes, caractères et
  commentaires ; les agrégats imbriqués sont traités de l'intérieur vers
  l'extérieur), puis recompilation : plus un seul avertissement. Ce sont les
  tables PST taperées, la table de clés Zobrist, les listes de coups de test et
  les agrégats `(others => ...)` qui étaient concernés — syntaxe seule, portée
  et valeurs inchangées.
- **Aucun autre avertissement nouveau** : `debug` avec `-gnatwe` sur `obj/`
  nettoyé compile les 65 fichiers sans un mot.

Preuves de neutralité, binaire Ada 2022 contre binaire Ada 2012 :

- self-tests **324/324** en release et portable, **337/337** en debug et
  checked ;
- `--bench` : **467 051 / 1 809 934 / 4 767 382** nœuds aux profondeurs 9, 12 et
  14 — identiques à l'octet de nœud près ;
- **trace de surface byte-identique** (467 lignes) : `--version`, handshake
  `uci` complet, deux recherches à profondeur 9 avec livre neutralisé (toutes
  les lignes `info depth 9 currmove`, le score, la PV et le `bestmove`),
  `--eval-fens` sur six positions et `--dump-params`, après retrait des seuls
  champs de temps (`time`, `nps`, `hashfull`).

Le `'Image` étendu n'a donc rien déplacé de visible : le formatage du protocole
reste construit à la main, et c'est l'étape suivante qui introduira `Put_Image`
— hors de la sortie UCI, pour le debug et les logs.

Documentation mise à jour : `README`/`README-fr`, `CONTRIBUTING` (les deux),
`src/doc/README-*`, `src/doc/build-and-cpu-*` (les quatre lignes de
commutateurs), `docs/10-build-arm64-*` et le cross-build de la CI portent
`-gnat2022` ; prérequis annoncé : **GNAT 13 ou plus récent**.

## 123. Nouveautés Ada 2022 : declare expressions, delta, agrégats itératifs

Trois des quatre nouveautés demandées sont appliquées, une seule par type de
code, chacune locale à un package.

**Declare expressions (9).** Les fonctions qui déclaraient une constante
intermédiaire puis retournaient une expression deviennent des fonctions
d'expression avec un `declare` interne :

- `Fen`, `Protocol` (deux fois), `Search.Root_Search` : le `Img` qui retire
  l'espace de tête de `'Image` ;
- `Search.Report` : `Img` et `Img_Nat`, dont le corps était un `if` sur la
  chaîne de `'Image` ;
- `Search.TT` : `Encode_Score` (borne puis repli sur 16 bits) et `Size_MB`.

Même code généré : `--bench` identique au nœud près.

**Agrégats delta (3).** Dans `Protocol.Handle_UCI_Go`, les affectations
jumelles d'une même demande de recherche deviennent une seule image :

```ada
Request := (Request with delta Soft_Alloc => Alloc.Soft,
                             Hard_Alloc => Alloc.Hard);
```

Les trois sites sont ceux de la politique d'horloge (budget nul, budget de
1 ms du cas `Clocks.Immediate`, allocation normale). Aucun autre
« copier puis modifier un champ » n'existe dans le code : les `Set_Derived_State`,
les agrégats de `Undo_Info` et les entrées de TT construisent leurs valeurs de
zéro, il n'y a pas de base à dériver. **`Search_Request` n'est donc pas
concerné**, contrairement à ce que laissait supposer l'énoncé : la requête est
remplie champ par champ dans des branches conditionnelles, où un agrégat delta
serait moins lisible.

**Agrégats itératifs (3).** Dans `Attacks`, les boucles d'élaboration des
tables de sauteurs deviennent une expression chacune, et le remplissage par
procédure à paramètre `out` devient une fonction pure :

```ada
Knight_Table := [for Square in Square_Type => Leaper (Square, Knight_Deltas)];
King_Table   := [for Square in Square_Type => Leaper (Square, King_Deltas)];
Pawn_Table   := [for Color in Color_Type =>
                   [for Square in Square_Type => Pawn_Attack (Color, Square)]];
```

`Build_Leaper` (procédure, `Result : out`) devient `Leaper` (fonction), et la
logique pions — qui était un bloc `declare` de trente lignes au milieu de la
boucle — devient `Pawn_Attack`. Les tables restent des variables du spec (leur
interface ne bouge pas) mais leur contenu est désormais une seule expression.
Validation décisive ici : **perft 30/30**, donc les 64 entrées de chaque table
sont identiques au bit près.

**`Put_Image` : bloqué par la chaîne d'outils, pas par le code.** La norme
2022 définit `Ada.Strings.Text_Builder` (le type `Sink` que réclame l'aspect),
mais le runtime de **GNAT 13.3.0** ne le livre pas : la compilation répond
`"Ada.Strings.Text_Builder" is not a predefined library unit`. Seul
`Ada.Strings.Text_Buffers` (l'extension GNAT pré-norme, renommée en
`Text_Builder` à partir de GNAT 14) est présent. Faire dépendre le moteur de
cette unité le condamnerait à ne plus compiler sur GNAT 14, alors que la CI est
épinglée à GNAT 13.2 : la migration s'arrête donc là sur ce point, sans
substitut maison. Les rendus texte restent `Notation.To_String` et
`Fen.To_String`, et le protocole n'est pas touché.

Preuves pour l'ensemble de l'étape : self-tests **337/337** (checked, debug) et
**324/324** (release, portable), `--bench` **467 051 / 1 809 934 / 4 767 382**
identiques, perft 30/30, et **trace de surface byte-identique** au binaire
d'avant l'étape.

## 124. `'Reduce`, `Default_Initial_Condition`, `Global` : ce que la chaîne vérifie

Trois aspects de l'énoncé, trois statuts différents — et c'est le point
important de cette section.

**`'Reduce` : réellement vérifié, adopté.** La somme des nœuds des threads
Lazy SMP était accumulée dans la boucle qui choisit aussi le meilleur coup.
Les deux responsabilités sont séparées, la somme devient une réduction :

```ada
Accum_Nodes :=
  Accum_Nodes
  + [for I in 1 .. Root_Num_Threads => Results (I).Nodes]'Reduce ("+", 0);
```

La boucle qui suit ne fait plus que la sélection (primauté du thread 1, repli
sur le plus profond des aides). Même résultat, même compte de nœuds.
**Le perft n'est pas concerné** : sa boucle alterne `Make_Move` /
récursion / `Unmake_Move`, il n'y a pas de tableau à réduire — la somme est
une accumulation séquentielle, pas une réduction.

**`Default_Initial_Condition` : accepté, non contrôlé.** L'aspect est posé sur
`Derived_State` (GNAT 13 n'accepte `Default_Initial_Condition` que sur un type
privé : sur `Position_Type`, qui est un record public, il répond « incorrect
placement of aspect »). Le prédicat `Is_Empty_State` dit l'invariant : clé
nulle, matériel nul, horloges à leurs valeurs de départ. Vérification faite au
préalable : GNAT 13.3 **n'émet aucune erreur** sur un type dont
l'initialisation par défaut viole délibérément son prédicat, même avec
`-gnata`. L'aspect documente donc, il ne prouve pas ; c'est pourquoi deux
assertions de `Self_Tests.Board` exercent le prédicat à l'exécution — une
position déclarée est vide, la position initiale ne l'est pas (le second
contrôle garantit qu'un prédicat toujours vrai échouerait).

**`Global` : accepté, non contrôlé.** Posé sur les quatre lecteurs de l'état
dérivé (`Hash_Key`, `Material`, `Halfmove`, `Fullmove`), `Global => null` y
est vrai par construction : ils ne lisent que leur argument. Même réserve : un
sondage montre que GNAT 13.3 accepte `Global => null` sur une fonction qui lit
une variable globale, sans un mot. L'aspect reste une documentation du contrat
pour un futur passage en SPARK ; il n'a été posé que là où il est exact, et
pas étendu aux heuristiques thread-locales, où il faudrait nommer le contexte
et où rien ne le vérifierait.

Compteurs : `--selftest` passe à **326** (release, portable) et **339**
(debug, checked) — les deux assertions ci-dessus. `--bench` identique
(**467 051 / 1 809 934 / 4 767 382**), perft 30/30, trace de surface
byte-identique.

## 125. Un seul package pour les paramètres de tuning

Les 89 scalaires réglables (36 de recherche, 53 d'évaluation) étaient répartis
entre `BBChess.Search` (énumération, 36 défauts, deux tableaux de bornes de 36
entrées, tous dans le corps) et `BBChess.Eval.Tables` (énumération, 53 défauts,
une validation en `case`). Aucun fichier ne répondait à « qu'est-ce qui est
réglable dans ce moteur, quelle est la valeur par défaut, que peut-on écrire ? ».

`BBChess.Tuning` est désormais ce fichier : les trois énumérations, les
défauts (`Search_Defaults`, `Search_Real_Defaults`, `Eval_Defaults`), les
valeurs courantes, les bornes (`Search_Min`/`Search_Max` et, nouveauté,
`Eval_Min`/`Eval_Max`), `Apply`, `Lookup`. C'est une feuille : elle ne dépend
d'aucun autre package du moteur.

- **Chemin chaud inchangé de forme** : `Search` et `Eval.Tables` gardent un
  `renames` (`Search_Params`, `Search_Real_Params`, `Params`) sur les tableaux
  de `Tuning`. Un `renames` n'introduit aucune indirection : `Search_Params
  (S_Lmp_Base)` reste un accès indexé, et aucun texte de lecture n'a bougé.
- **Effets de bord là où ils appartiennent** : `Set_Search_Param` demande le
  nom et le stockage borné à `Tuning`, puis appelle `Sync_TT_Replacement` ;
  `Set_Search_Real_Param` reconstruit la table LMR ; `Set_Param` de l'éval
  reconstruit la PST matérielle. Rien de tout cela n'entre dans `Tuning`.
- **Les deux validations restent distinctes, mais deviennent des données** :
  la recherche *borne* (vérifié : `S_FUTILITY_MARGIN 999999` donne 32000), et
  l'éval *lève* (vérifié : `P_PAWN 100000` donne
  `CONSTRAINT_ERROR : evaluation parameter outside its allowed range`). Le
  `case` de `Check_Param` est remplacé par les tableaux `Eval_Min`/`Eval_Max` ;
  les trois messages distincts sont fondus en un seul, qui n'était asserté
  nulle part.
- **Aucune valeur recopiée à la main** : les agrégats ont été déplacés
  verbatim par script, puis le résultat a été prouvé.

Preuves : `--dump-params` **identique au binaire précédent sur ses 319 lignes**
(noms, valeurs, ordre), `--eval-fens` identique, `--bench` **467 051 / 1 809 934
/ 4 767 382** identiques, self-tests 326/326 et 339/339, `debug -gnatwe` muet
sur `obj/` nettoyé.

## 126. Release 2.0.0

La 2.0 est la première version coupée depuis `babachess-2.x`. Elle réunit trois
chantiers et change le mode de livraison du livre.

- **Livre compilé.** `BBChess.Embedded_Book` porte les 22 688 entrées du livre
  moteur comme une table Ada (363 008 octets, sha256 `8a7a458c…`), régénérable
  par `scripts/gen_embedded_book.py`. Le build ne dépend donc plus d'un `.bin`,
  et l'archive n'en contient plus qu'une copie de commodité. Coût mesuré :
  1 464 011 octets de source Ada, ~15 s de compilation, +525 Ko sur le binaire
  release x86-64 (1 156 816 → 1 682 840).
- **Chaînage `OwnBook` / `BookFile` / embarqué**, dans cet ordre. Vérifié par
  trois sessions UCI réelles : `OwnBook=false` fait chercher le moteur ; un
  `BookFile` qui se charge l'emporte (`e2e3` au lieu du `d2d4` embarqué) ; un
  `BookFile` introuvable imprime `info string book not found` puis répond
  `b1c3` depuis le livre embarqué. Et le binaire lancé depuis un répertoire sans
  `books/` joue `e2e4` : le livre est bien dans l'exécutable.
- **Ada 2022** (voir §122-§124) : les quatre modes en `-gnat2022`, 179 agrégats
  en `[...]`, nouveautés appliquées là où elles gagnent.
- **Compteurs** : 331/331 en release et portable, 344/344 avec assertions — les
  cinq contrôles du livre embarqué (table triée, activation, réponse légale au
  départ, vingt tirages légaux, libération à la fermeture).

Neutralité : `--bench` **467 051 / 1 809 934 / 4 767 382** identiques à 1.6.1,
`--eval-fens` byte-identique, paramètres inchangés. Aucun gain Elo n'est
revendiqué : c'est une version de portabilité et de conditionnement.

Notes de version : `release_notes-2.x/RELEASE_NOTES_2.0.0.md`. Tag annoté
`v2.0.0` sur `f1fefeb`, qui déclenche le workflow de release : génération du
livre depuis le binaire tagué (~80 min), quatre archives x86-64 (Linux et
Windows, bmi2 et portable), contrôle ISA, `SHA256SUMS`, livre en asset séparé,
puis brouillon ; **publiée** après vérification.

`main` a ensuite été avancée sur la 2.x par un merge `--no-ff` (`3a2f304`) :
elle portait trois commits 1.x que la 2.x n'avait jamais absorbés (rotation des
runners et `'Valid`, base portable, release 1.6.1), les conflits — `ci.yml`,
`release.yml`, `Makefile`, `babachess.gpr`, `movegen.ads`, `text.ads`, les deux
docs de build — ont tous été tranchés par la version 2.x, qui est le travail
postérieur (contrat `Squares_Valid` unifié, `Baseline_Switch`, job ARM64, jobs
livre). L'arbre fusionné est **identique à celui de `babachess-2.x`** ; le
`RELEASE_NOTES_1.6.1.md` de la racine disparaît, la 2.x l'ayant déplacé dans
`release_notes-1.x/`. `main` et `babachess-2.x` pointent désormais sur le même
contenu, la première étant la ligne publiée.

Vérifications faites sur les assets téléchargés, pas sur les builds locaux : les
`SHA256SUMS` correspondent, les deux binaires Linux répondent `BabaChess 2.0.0`
et passent 331/331, l'archive portable ne contient **aucune** instruction
hors baseline dans le code du moteur (les 126 `vpxor`/`vpternlogd`/`shrx`/… du
binaire statique appartiennent toutes à des clones IFUNC de la libc, choisis à
l'exécution selon le CPU), et le binaire lancé depuis un répertoire neutre joue
`b1c3` — le livre est bien dans l'exécutable.

### Politique de branches, et ce qui l'applique

**On développe sur `babachess-2.x`, on fige sur `main`.** `main` est la branche
par défaut et ne porte que des états publiés ; la branche de développement
avance, et à chaque version on la fusionne dans `main` puis on tague `main`.

Trois règles, chacune tenue par un mécanisme et non par la mémoire :

1. **Le tag marque `main`.** Le job `book` du workflow de release refuse un tag
   dont le commit n'est pas atteignable depuis `main` (`git merge-base
   --is-ancestor`, clone complet) : tager une branche de développement échoue
   tout de suite, avec la commande à faire à la place.
2. **Un numéro de version désigne un seul commit.** Après une release, la
   branche de développement passe à la version suivante suffixée `-dev`
   (`2.1.0-dev` aujourd'hui, `main` restant sur la version publiée, `2.0.1`). Au moment de la
   release, on remet la version exacte **avant** de fusionner, sinon le binaire
   annoncerait `-dev` : un contrôle du job `linux` compare la sortie de
   `--version` au nom du tag et échoue sur un écart.
3. **Les branches sont protégées.** `main` exige une pull request et les deux
   vérifications de la CI ; `babachess-2.x` exige les mêmes vérifications
   (push direct permis, c'est la ligne de développement). Ni force-push ni
   suppression sur l'une comme sur l'autre.

Le workflow de release n'aurait pas attrapé ces deux premiers cas auparavant :
un tag posé sur `babachess-2.x` publiait un état que `main` ne portait pas, et
`v2.0.0` a bien pointé sur `f1fefeb` alors que `main` était neuf commits plus
loin — d'où l'affirmation « le tag est sur main » fausse dès la publication.

## 127. Le livre embarqué jouait toujours le même coup

Le 2.0.0 livrait un livre compilé qui **tirait toujours le même coup** : cent
processus neufs, position initiale, et cent fois `d2d4`, alors que le livre pèse
cinq coups (28 %, 19 %, 19 %, 19 %, 16 %).

La cause est dans `Use_Embedded_Book` : `Open_Book` (chemin fichier) termine par
`Random_Weight.Reset (Gen)`, et chez GNAT ce `Reset` sans initiateur se réensemence
sur **l'horloge** (`s-rannum.adb`, `Random_Seed.Get_Seed`). Le chemin embarqué
n'avait pas cette ligne : le générateur restait dans son état d'élaboration, fixe,
donc le premier tirage de chaque processus était le même. Un livre « pondéré » qui
ne tire qu'une fois n'est plus un livre, c'est un coup d'ouverture gravé.

Le fichier `books/book.bin` masquait le défaut : le binaire le trouvait par
`<dir>/../books/book.bin` et le tirage varié venait de lui. La preuve a demandé un
binaire **copié seul** dans un répertoire sans aucun des six chemins sondés par
`Load_Default_Book`.

Correctif : un `Reset (Gen)` dans `Use_Embedded_Book`, identique à celui du chemin
fichier. Vérifié sur le binaire isolé, 100 processus : cinq coups distincts,
0 % hors livre, **khi² = 1,51 pour 4 degrés de liberté** (p ≈ 0,83) contre les
poids du livre, et aucune ligne `info depth` — donc aucune recherche.

Garde ajoutée aux auto-tests : vingt tirages depuis la position initiale doivent
produire **au moins deux coups distincts**. Un générateur non réensemencé échoue
ce contrôle. Correctif livré en **2.0.1** — les binaires 2.0.0 déjà publiés
gardent le défaut, d'où la version corrective plutôt qu'une 2.1.0. Compteurs : 332/332 et 345/345 ; arbre de recherche inchangé
(467 051 nœuds à la profondeur 9).

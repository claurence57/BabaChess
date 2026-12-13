# Recherche BabaChess

Ce document décrit les algorithmes de recherche du moteur **BabaChess**. Il
explique les principes et les choix de conception, pas le code ligne à ligne, et
garde la trace des techniques **gardées**, **retirées** et **à l'essai**, en
cohérence avec `DEVELOPMENT.md`.

Le code est découpé pour qu'aucun fichier ne porte tout l'algorithme :
`BBChess.Search` (`bbchess-search.ads`) est l'interface et le contexte partagé,
l'algorithme vit dans des **sous-unités** (`separate`, sans spec, avec accès
complet à l'état privé du parent), et les parties qui possèdent leur propre état
sont des **paquets enfants** :

```text
bbchess-search.ads / .adb      interface, contexte de recherche, Poll_Time, paramètres
├── iterative-search.adb      la boucle de profondeur et les fenêtres d'aspiration
├── root-search.adb           la boucle des coups racine, MultiPV
├── negamax.adb               le cœur récursif
├── quiescence.adb            captures et évasions à l'horizon
├── poll-time.adb / poll-time-slow.adb   les sondes d'horloge et de nœuds
├── search-tt.adb/.ads        BBChess.Search.TT : la table, son encodage,
│                             sa politique de remplacement (état propre)
├── search-pv.adb/.ads        BBChess.Search.PV : parcours de la variante triangulaire
└── search-report.adb/.ads    BBChess.Search.Report : les lignes UCI info
```

La recherche est un **négamax alpha-bêta** avec approfondissement itératif,
table de transposition, PVS, quiescence et un ensemble d'élagages modernes. Les
scores sont en centipions, du point de vue du trait (`Score_Type`, `Infinity`,
`Mate_Score` dans `BBChess.Eval`).

`bbchess-search.ads` expose `Best_Move (Position, Depth)` (profondeur fixe, pour
les bancs), `Best_Move (Position, Max_Depth, Time_Alloc)` (temporisée, point
d'entrée du multi-thread) et `Reset_Search` (vide table et heuristiques entre
deux parties, sur `new` ou `ucinewgame`). `Set_Game_History` transmet les clés de
la partie pour la répétition, `Set_Threads` fixe le nombre de threads, et `Nodes_Searched` / `Reset_Nodes` alimentent le banc.

## Approfondissement itératif et fenêtres d'aspiration

`Iterative_Search` boucle de la profondeur 1 jusqu'à `Max_Depth`. À chaque
itération, `Root_Search` cherche les coups racine et renvoie le meilleur ainsi
que son score, qui sert d'ancre à l'itération suivante.

- **Itération 1** : fenêtre pleine (`Alpha = -Infinity`, `Beta = Infinity`),
  faute de score précédent.
- **Itérations suivantes** : fenêtre d'aspiration de `Aspiration_Window = 40`
  centipions autour du score précédent. Si le score sort de la fenêtre (fail low
  ou fail high), seule la **borne franchie est élargie**, en doublant la marge à
  chaque échec (`S_Asp_Grow`) ; au-delà de 1000 cp la fenêtre devient pleine.
  Avant §71 de `DEVELOPMENT.md`, tout échec relançait directement en fenêtre
  pleine.
- L'itération s'arrête plus tôt en cas de mat trouvé
  (`Abs (Best_Score) >= Mate_Score - 200`) ou de résultat de tablebase
  (`Abs (Best_Score) >= BBChess.Syzygy.TB_Win - 100`).

Le principal intérêt de l'approfondissement itératif n'est pas le score, mais
**l'ordonnancement** : le meilleur coup de la profondeur `D` est cherché en
premier à `D+1`, ce qui produit tôt des coupures bêta et réduit l'arbre.

La recherche est **interruptible** : `Poll_Time` vérifie l'échéance toutes les
`Check_Interval = 1024` visites et lève `Search_Interrupted`. `Iterative_Search`
conserve alors le coup de la **dernière itération complète** ; si aucune n'a fini,
`Best_Move` retombe sur `Quick_Move` (un coup légal sans recherche, tactiques
d'abord).

```mermaid
flowchart TD
    A["Best_Move temporisé"] --> B["Iterative_Search : D = 1 .. Max_Depth"]
    B --> C{"D = 1 ?"}
    C -- "oui" --> E["Root_Search fenêtre pleine"]
    C -- "non" --> F["Fenêtre d'aspiration : Best_Score ± 40"]
    F --> G["Root_Search fenêtre d'aspiration"]
    G --> H{"Score hors de la fenêtre ?"}
    H -- "oui" --> I["Root_Search fenêtre pleine"]
    H -- "non" --> J["Best_Score et Best mis à jour"]
    I --> J
    E --> J
    J --> K{"Report ?"}
    K -- "oui" --> L["Report_Iteration : depth score time nodes bestmove"]
    K -- "non" --> M{"Mat ou WDL tablebase atteint ?"}
    L --> M
    M -- "oui" --> N["Arrêt de la boucle"]
    M -- "non" --> B
    B -. "Search_Interrupted" .-> O["Conserver la dernière itération complète"]
```

## Alpha-bêta et PVS

`Negamax` est le cœur de la recherche. La fenêtre `[Alpha, Beta]` borne ce que
le trait peut espérer : un score `>= Beta` est un **fail high** (le nœud est trop
bon pour être vrai), un score `<= Alpha` un **fail low**. La recherche **PVS**
(Principal Variation Search) est appliquée au root comme à chaque nœud :

1. Le **premier coup** (le mieux ordonné) est cherché en fenêtre pleine
   `[-Beta, -Alpha]`.
2. Les coups suivants sont cherchés en **fenêtre nulle** `[-Alpha - 1, -Alpha]`,
   plus sévère donc moins chère. Si un coup dépasse `Alpha`, il est
   **re-recherché en fenêtre complète**.

Ce mécanisme n'est correct que si l'ordonnancement place le bon coup en tête :
c'est là que l'approfondissement itératif et l'ordre des coups se rejoignent. Le
root (`Root_Search`) applique la même stratégie, avec `Prev_Best` en tête.

Deux garde-fous protègent les scores : l'**élagage de distance de mat** (score
borné par `-Mate_Score + Ply` et `Mate_Score - Ply - 1`) et la **normalisation
des scores de mat dans la TT** (`Adjust_Score` à la lecture, `Store` à
l'écriture, décalage par le ply).

```mermaid
flowchart TD
    N0["Negamax Depth, Ply, Alpha, Beta"] --> N1["Poll_Time, nulles terminales, Halfmove ≥ 100"]
    N1 --> N2{"Depth = 0 ?"}
    N2 -- "oui" --> Q["Quiescence"]
    N2 -- "non" --> N3["Chemin de recherche, Is_Repetition, Syzygy WDL"]
    N3 --> N4["Élagage de distance de mat, puis sonde TT"]
    N4 --> N5{"Coup TT donnant un cutoff ?"}
    N5 -- "oui" --> RET["Retour du score borné"]
    N5 -- "non" --> N6["Generate_Legal_Moves, razoring, extension échec"]
    N6 --> N7["Reverse futility, null-move, ProbCut"]
    N7 --> N8["Order : hash, promotions, MVV-LVA, killers, history"]
    N8 --> N9{"Premier coup ?"}
    N9 -- "oui" --> PV["Fenêtre pleine"]
    N9 -- "non" --> ZW["Fenêtre nulle, LMR éventuel"]
    ZW --> RH{"Score supérieur à Alpha ?"}
    RH -- "oui" --> RS["Re-recherche fenêtre complète"]
    RH -- "non" --> UPD["Mise à jour Best_Score et Alpha"]
    PV --> UPD
    RS --> UPD
    UPD --> BC{"Score supérieur ou égal à Beta ?"}
    BC -- "oui" --> CUT["Killers, history, Store Lower_Bound"]
    BC -- "non" --> NEXT["Coup suivant"]
    CUT --> RET
```

## Table de transposition

La table mémorise un résultat par position déjà vue et est indexée par la **clé
Zobrist** (`BBChess.Hash`).

### Zobrist

`BBChess.Hash` construit une clé 64 bits par XOR de constantes tirées d'un
générateur congruentiel déterministe (`Next_Random`, graine fixe) :
`Piece_Key_Val (Piece, Square)`, `Side_Key_Val` pour le trait noir,
`Castle_Key_Val (Color, Castle_Side)` et `Ep_Key_Val (File)` pour la colonne de
prise en passant. `Hash.Compute` recalcule la clé complète ; pendant la
recherche, elle est maintenue **par mise à jour incrémentale** dans `Make_Move`,
ce qui reproduit exactement `Compute` (vérifié par le self-test).
`Set_Keys_Enabled` active ce calcul, désactivé par défaut pour que le perft ne
paie pas le hachage.

### Entrée et buckets

Chaque `TT_Entry` fait 16 octets : une charge utile `Data` de 64 bits et une clé
d'auto-vérification `Key_Xor = clé xor Data`.

```text
TT_Entry : 16 octets, deux mots de 64 bits, tous deux atomiques

  bit   63          49 48 47 46        39 38             23 22                    0
      ┌───────────────┬─────┬─────────────┬─────────────────┬──────────────────────┐
Data  │ Age  (15 b)   │ B 2 │ Depth (8 b) │ Score  (16 b)   │ Move  (23 b)         │
      └───────────────┴─────┴─────────────┴─────────────────┴──────────────────────┘
Key_Xor  clé Zobrist xor Data  →  l'entrée n'est valide que si Key_Xor xor Data = clé
```

`Data` empile donc **Move 23 | Score 16 | Depth 8 | Bound 2 | Age 15** ;
`Depth = 255` marque un emplacement vide. La
table est **allouée à l'exécution** (option UCI `Hash`, 64 Mio par défaut, 1 à
1024 Mio) en un nombre d'entrées puissance de deux ; les deux mots sont lus et
écrits de façon atomique, si bien qu'une entrée n'est acceptée que si
`Key_Xor xor Data` redonne la clé de la position — deux écritures concurrentes
(Lazy SMP) ne peuvent pas produire une paire cohérente d'origines différentes.

Les positions sont rangées dans des **buckets de deux voies** : `TT_Bucket`
calcule un index pair à partir de la clé (`Key and (TT_Mask - 1)`), et la sonde
regarde l'index pair puis l'impair. `Store` choisit l'emplacement ainsi : clé
identique d'abord, puis l'entrée de **plus faible valeur de conservation**
(`Repl_Score = profondeur + bonus PV − pénalité d'âge`), les emplacements vides
valant infiniment moins que toute entrée. Une entrée `Exact` (ligne principale)
vaut `S_Tt_Pv_Bonus = 4` plis de plus ; une entrée d'une génération antérieure
perd `S_Tt_Age_Penalty = 24`, ce qui la fait céder avant toute entrée fraîche.
L'écriture a lieu si la clé correspond ou si la nouvelle entrée vaut au moins
l'ancienne (`S_Tt_Replace = 1`, défaut ; `0` rétablit l'ancienne règle
**depth-preferred** « la plus profonde gagne, les périmées d'abord »).
`New_Search` incrémente la génération à chaque nouvelle recherche, donc une
entrée d'une recherche précédente cède la place avant une entrée fraîche.

La table **n'est pas vidée entre les coups** (« Phase A »), seulement sur
`Reset_Search` : le moteur réutilise les nœuds vus plus tôt dans la partie.
`Clear_Transposition_Table` vide entrée par entrée, et non par agrégat, pour ne
pas construire la table entière sur la pile. Le cutoff n'est appliqué que si
`E.Depth >= Depth` ; le coup TT est extrait dans `Hash_Move` même quand la
profondeur ne suffit pas, car il sert alors à l'ordonnancement.

## Ordonnancement des coups

`Order` attribue un score d'ordonnancement à chaque coup ; la boucle de `Negamax`
trie la liste par sélection. Du plus prioritaire au moins prioritaire :

1. **Coup de la table de transposition** (`Hash_Move`, score `100_000_000`).
2. **Promotions** (`50_000_000 + valeur de la pièce promue`).
3. **Captures MVV-LVA** (`2_000_000 + 16 × victime - attaquant`) : *Most Valuable
   Victim, Least Valuable Attacker*, la pièce la plus chère prise par la moins
   chère ; `Captured_Kind` gère la prise en passant. Une capture **perdante**
   (attaquant plus cher que la victime et `Static_Exchange_Value < 0`) passe en
   revanche **après tous les coups tranquilles** (`-2_000_000 + ...`,
   `S_Bad_Capture`).
4. **Killers** (`1_000_000` et `900_000`) : les deux coups tranquilles ayant
   provoqué une coupure bêta au même ply ailleurs, dans `Ctx.Killers`.
5. **History** : les autres coups tranquilles sont ordonnés par
   `Ctx.History (couleur, From, To)`. `History_Bonus` vaut `depth²` plafonné à
   `1024` et `Bump_History` le borne à `History_Max = 16_384` ; un coup qui
   n'améliore pas `Alpha` reçoit un **malus**, pour apprendre aussi les mauvais
   coups. À chaque itération d'approfondissement, `History` et `Cont_History`
   sont **halvés** (aging) pour que les cutoffs de l'itération précédente perdent
   leur poids au lieu de saturer `History_Max`.

En quiescence, l'ordonnancement est réduit : coups tactiques en tête, triés par
valeur de la victime (MVV), sans killers ni history.

## Quiescence

`Quiescence` prolonge la recherche au-delà de l'horizon, car on ne peut pas
évaluer statiquement une position au milieu d'une série d'échanges. Sa logique :

- **Table de transposition** (`S_Qs_TT`) : la quiescence sonde la TT (toute
  entrée de profondeur ≥ 0, coupure selon la borne) et y écrit ses résultats en
  profondeur 0, sans jamais écraser une entrée de la recherche principale
  (profondeur ≥ 1).
- **Stand pat** : hors échec, on évalue la position (`Evaluate`) ; si la valeur
  atteint `Beta`, on coupe, si elle dépasse `Alpha`, on l'adopte.
- **En échec**, pas de stand pat : toutes les évasions sont générées et
  cherchées, coups tranquilles compris. Hors échec, seuls les **coups tactiques**
  sont générés (`Generate_Legal_Tactical_Moves`).
- **Mat et pat** détectés à l'horizon : sans coup disponible en échec, le nœud
  renvoie `-(Mate_Score - Ply)`.
- **Élagage de delta** : une capture dont la victime plus `Delta_Margin = 200`
  n'atteint pas `Alpha` n'est pas cherchée.
- **Élagage SEE** : une capture dont `Static_Exchange_Value` est négative est
  perdante et sautée, sauf les promotions et les évasions sous échec.

L'évaluation statique des échanges vit dans `BBChess.See` : `Attackers_Of` liste
les attaquants d'une case (les x-ray apparaissent grâce à l'occupation mise à
jour), `Weakest` choisit le moins cher **en excluant les pièces clouées**
(`Pin_Mask`), et `Exchange` déroule récursivement la séquence. Un camp peut
**renoncer** (rester à 0), le roi n'est admis qu'en dernier attaquant, et
`Static_Exchange_Value` gère promotions et prise en passant.

## Élagage et réductions

Ces techniques coupent des branches jugées inutiles. Toutes vérifient d'abord
qu'on n'est ni en échec ni dans une position de mat.

- **Null-move pruning** : `Depth >= 3`, hors échec, et seulement si le camp a
  une pièce autre qu'un pion (`Has_Non_Pawn`), pour éviter le zugzwang des
  finales de pions. Le trait est passé (`Position.Side` inversé, en passant
  annulé, clé mise à jour) et le nœud est cherché avec `Null_Reduction = 2` plis
  en moins ; un score `>= Beta` coupe.
- **Reverse futility** : à `Depth <= 6` (`S_Rfp_Depth`), si l'évaluation
  statique moins `Futility_Margin + 80 × (Depth - 1)` (`S_Rfp_Step`) atteint
  déjà `Beta` (hors scores de mat au-delà de la profondeur 1), le nœud est
  renvoyé tel quel.
- **Futility pruning** : à `Depth <= 2`, un coup tranquille dont l'évaluation
  statique plus `Futility_Base = 120` fois la profondeur ne peut pas atteindre
  `Alpha` est sauté.
- **Razoring** : à `Depth <= 2`, si l'évaluation statique est très en dessous
  d'`Alpha` (`Razor_Margin = 300` fois la profondeur), le nœud est **vérifié par
  une quiescence**, renvoyée si elle ne remonte pas jusqu'à `Alpha`.
- **Late move pruning (LMP)** : à `Depth <= 3`, les coups tranquilles au-delà de
  l'index `4 + Depth²` ne sont pas cherchés ; ordonnés en dernier, ils
  n'améliorent presque jamais la fenêtre.
- **Late move reduction (LMR)** : à `Depth >= 3`, dès le 4ᵉ coup et hors échec,
  un coup tranquille reçoit la réduction de `LMR_Table` (`Compute_LMR`,
  `R = 0.75 + ln (depth) × ln (move) / 2.25`), ajustée par le **régime** : −1 ply
  aux nœuds **PV** (`Beta − Alpha > 1`), +1 ply aux nœuds **cut** (zéro-fenêtre),
  et **jamais** de réduction pour un **killer** ni pour un coup qui **donne
  échec** (testé après `Make_Move`, sur la position adverse). Un fail-high de la
  recherche réduite est **toujours re-vérifié à profondeur pleine** (correction
  de la Phase 0).
- **ProbCut** (`S_Probcut`) : sur un nœud **non PV**, hors échec et à
  `Depth >= 5`, une capture dont la SEE atteint `S_Probcut_Margin = 170` est
  cherchée avec une borne bêta relevée de cette marge et une profondeur
  réduite de 4 plis (`S_Probcut_Max = 8` captures au plus) ; si la sonde atteint
  la borne relevée, le nœud est réfuté sans recherche pleine. Mesuré
  **+38,2 ± 14,3** Elo en nœuds fixes (SPRT PASS), `+13,0 ± 18,2` à `10+0.1`
  (`DEVELOPMENT.md` §94).

## Extension en échec

Un nœud où le trait est **en échec** cherche ses évasions **un ply plus profond**
(`Child_Depth := Depth`), car elles sont forcées et une séquence d'échecs ne doit
pas être tronquée par l'horizon. Le mécanisme est borné par
`Ply <= Max_Ply - 4`. Une variante plus agressive, qui étendait **tout coup
donnant échec**, a été essayée puis retirée (voir plus bas).

## Nulles et impasses

Avant tout cutoff de table, `Negamax` traite les nulles : **`Halfmove >= 100`**
(règle des 50 coups), **`Insufficient_Material`** (roi seul contre roi seul, roi
plus une pièce mineure contre roi, fous de même couleur, avec la garde
`Popcount (All_Occ) <= 4` qui maintient la détection hors du chemin chaud), et
**`Is_Repetition`** : une position déjà sur la ligne courante (`Ctx.Search_Path`)
vaut nulle dès la deuxième occurrence, tandis que l'historique de partie
(`Ctx.Game_Keys`, `Max_Game_Keys = 512`) exige **trois** occurrences. La
recherche ne remonte que depuis le dernier coup irréversible (`Position.Halfmove`).

## Threading : Lazy SMP

`Best_Move` temporisé supporte jusqu'à `Max_Threads = 16` threads
(`Set_Threads`, option `--threads` ou UCI `Threads`), selon un **Lazy SMP** :

- La **table de transposition est partagée** : un thread exploite les nœuds
  trouvés par les autres.
- Chaque thread a son propre `Search_Context` (killers, history, chemin de
  répétition, compteur de nœuds, échéance), donc les heuristiques ne se marchent
  pas dessus.
- Les threads sont des **tâches Ada** (`task type Searcher`) ; le thread primaire
  (`Id = 1`) rapporte les itérations, les autres remplissent la TT.
- L'arrêt passe par `Stop_Search`, un booléen `pragma Atomic` positionné par le
  thread primaire et testé par `Poll_Time`. Une barrière protégée `Completion`
  (`Done.Wait_All`) attend la fin de tous les threads.
- `Abort_Request` (`Request_Stop` / `Clear_Stop`, Phase 5) est une **seconde**
  demande d'arrêt, externe (UCI `stop`/`quit`) : elle est également testée par
  `Poll_Time` et n'est effacée que par `Clear_Stop`, au démarrage d'une
  recherche. Le `go nodes N` arme le champ `Node_Limit` du contexte de recherche,
  aussi testé par `Poll_Time`, ce qui borne le dépassement à un intervalle de
  sondage (`Check_Interval = 1024` nœuds). Les lignes UCI (`info`, `readyok`,
  `bestmove`) passent par le verrou protégé `Console`
  (`Locked_Put_Line`), `Ada.Text_IO` n'étant pas sûr en concurrence de tâches.
- Le résultat retenu est celui du thread ayant atteint la **plus grande
  profondeur**, départagé par le score ; à défaut, `Quick_Move`.

Les écritures dans la TT ne sont pas verrouillées. Pour que les courses restent
bénignes, `Store` écrit **le payload champ par champ, clé en dernier**, et la
sonde **teste la clé avant de copier** l'entrée : un emplacement n'est utilisé
que si la clé nouvelle est visible, donc avec un payload déjà consistant. Une
clé ancienne sur un emplacement à moitié écrit échoue simplement au test de clé.
Deux threads peuvent encore écrire des entrées valides dans le même emplacement
(la dernière clé gagne) ou remplacer un emplacement entre le test et la copie,
ce qui ne donne qu'un nœud cohérent sur la clé, éventuellement moins profond.

## Techniques gardées, retirées et à l'essai

### Implémenté et validé

- **Iterative deepening, PVS, aspiration windows** (itération 1 en fenêtre
  pleine puis ± 40 cp), table à deux voies avec aging, ordonnancement hash /
  promotions / MVV-LVA / killers / history.
- **TT 64 Mio**, **aging de l'history** et **régime LMR** (PV −1 / cut +1,
  killers et coups donnant échec jamais réduits) : lot mesuré à **+15 Elo** sur
  deux graines indépendantes (`DEVELOPMENT.md` §80).
- **Politique de remplacement de la TT** (valeur de conservation
  profondeur + bonus PV − pénalité d'âge, `S_Tt_Replace`) : **+8,08 ± 2,91** Elo
  en table saturée (SPRT PASS), estimation cohérente à `10+0.1`/64 Mio
  (`DEVELOPMENT.md` §93).
- **ProbCut** (`S_Probcut`) : **+38,20 ± 14,29** Elo en nœuds fixes (SPRT PASS
  à 1 744 parties, LLR +2,96), `+13,03 ± 18,17` à `10+0.1` sur 800 parties ;
  activé par défaut (`DEVELOPMENT.md` §94).
- **Null-move pruning** (`Null_Reduction = 2`) et **reverse futility** à
  profondeur 1.
- **Phase 0 (correction)** : re-recherche pleine de tout fail-high LMR, history
  quadratique avec malus, nulles terminales, élagage de distance de mat. Bilan neutre
  en A/B (10-9-21, environ ± 9 Elo) mais supprime des erreurs réelles : conservée
  comme prérequis.
- **Phase 1 (élagage)** : LMR log, LMP, futility pruning, razoring, élagage
  delta en quiescence. Arbre divisé par environ 11 à profondeur 9 (7,6 M vers
  0,67 M nœuds), environ **+61 Elo** en self-play et **+140 Elo** contre GNU
  Chess (de 0-8-2 à 1-13-6).
- **SEE** dans la quiescence, promotion d'abord, évasions toujours cherchées.
- **Extension en échec** des évasions, bornée par le ply.
- **Lazy SMP** : TT partagée, contexte par thread. À 1 s+0,1 s : 1 thread 2-9-9,
  4 threads environ **+127 Elo**.
- **Sonde WDL Syzygy** dans `Negamax` (gain, perte, nulle).

### Implémenté et retiré (neutre ou négatif)

- **Singular extensions** : implémentées puis **retirées** (commit `f17f217`).
  La sonde cherchait la même position à `(Depth - 1) / 2` avec le coup TT exclu ;
  une SPRT de 300 parties a conclu **neutre** (`+4,6 ± 31,3` Elo, LOS 38,6 %) pour
  un coût en nœuds (`--bench 11` : 2,62 M vers 2,95 M, +12,5 %). Le paramètre
  `Excluded` et tout le câblage ont été supprimés avec la sonde.
- **Phase 2 « ordonnancement »** : history persistante entre les coups,
  **countermove**, et tri **SEE** des captures. Régression nette contre GNU
  Chess (Phase 1 : 8/30, Phase 2 : 2/30) et tri SEE à environ 13 % de knps en
  moins. **Tout le lot a été annulé.**
- **Extension en échec de tout coup donnant échec** : arbre multiplié par 2,8,
  sans corriger le coup visé. **Revertée.**
- **Extension « recapture »** (capture sur la case du coup précédent) : arbre
  multiplié par 3,1, sans effet sur le coup visé. **Revertée.**
- **IID** (recherche itérative interne) : +5 % de nœuds, SPRT de 300 parties
  **neutre** (`+6,9 ± 32,5` Elo). **Non retenue.**
- **Échecs tranquilles en quiescence** : corrigeaient une position diagnostique
  mais coûtaient **+49 % de temps** à nœuds quasi égaux. **Écartés.**
- **Échecs tranquilles en quiescence, variante contrainte** (`S_QChecks`, premier
  pli seul, test de sûreté `not Is_Attacked`) : **+33 à +91 % de temps** sur
  `--bench`, SPRT `1+0.1` **FAIL** (**−34,7 ± 15,6** Elo, H0 accepté à 714
  parties). La variante a été **retirée du code** lors du nettoyage §107.
  Détail historique : `DEVELOPMENT.md` §81.
- **Continuation history 2-ply** (*follow-up*, seconde table indexée par le coup
  deux plis plus haut) : **KNpS −5 à −7 %** et SPRT `1+0.1` **INCONCLUSIVE**
  (**−9,0 ± 13,6** Elo, score 0,487), poids 2 idem → **retirée**. Détail :
  `DEVELOPMENT.md` §83.
- **Flag « improving »** (éval maintenant vs 2 plis avant, pour gater
  razor/RFP/futility/LMP, `S_Improving`) : variante proposée **neutre** (0,501
  sur 669 parties), variante « relâcher si improving » **+53 % d'arbre**,
  variante « élaguer si non-improving » **non inerte** flag off → **retirée**.
  Détail : `DEVELOPMENT.md` §84.

### En cours d'expérimentation

*(aucune technique en cours : ProbCut est désormais validé, voir ci-dessus et
`DEVELOPMENT.md` §94.)*

## Références

- [Alpha-Beta](https://www.chessprogramming.org/Alpha-Beta)
- [Principal Variation Search](https://www.chessprogramming.org/Principal_Variation_Search)
- [Iterative Deepening](https://www.chessprogramming.org/Iterative_Deepening)
- [Aspiration Windows](https://www.chessprogramming.org/Aspiration_Windows)
- [Transposition Table](https://www.chessprogramming.org/Transposition_Table)
- [Zobrist Hashing](https://www.chessprogramming.org/Zobrist_Hashing)
- [Move Ordering](https://www.chessprogramming.org/Move_Ordering)
- [Killer Heuristic](https://www.chessprogramming.org/Killer_Heuristic)
- [History Heuristic](https://www.chessprogramming.org/History_Heuristic)
- [Late Move Reductions](https://www.chessprogramming.org/Late_Move_Reductions)
- [Null Move Pruning](https://www.chessprogramming.org/Null_Move_Pruning)
- [Quiescence Search](https://www.chessprogramming.org/Quiescence_Search)
- [Static Exchange Evaluation](https://www.chessprogramming.org/Static_Exchange_Evaluation)
- [ProbCut](https://www.chessprogramming.org/ProbCut)
- [Lazy SMP](https://www.chessprogramming.org/Lazy_SMP)

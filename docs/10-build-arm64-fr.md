# 10. Construction et portage ARM64

BabaChess est écrit en Ada 2022 et en C portable : les bitboards sont des
entiers modulaires 2⁶⁴, les décalages suivent la sémantique du langage, le
tasking passe par GNARL et les fichiers binaires (livre Polyglot, tables
Syzygy) sont décodés octet par octet, indépendamment de l'endianness de la
machine. Le portage vers **AArch64** (Raspberry Pi OS 64-bit, Ubuntu/Debian
arm64, serveurs ARM) ne demande donc pas de réécriture : il tient à trois
choses, l'absence de PEXT (instruction BMI2 réservée à x86-64), les
options de compilation x86 codées en dur dans le projet, et la preuve que
le schéma de la table de transposition reste sain sur un modèle mémoire
faible. Ce chapitre documente les trois, puis les procédures de build et la
validation obtenue.

## 10.1 Ce qui est portable par construction

- **Bitboards** : `Bitboard` est un type modulaire 2⁶⁴ ; décalages et
  rotations gardent la sémantique Ada, quelle que soit la plateforme.
- **Endianness** : le livre Polyglot reconstruit sa clé octet par octet
  (`Key * 256 + octet`) et Fathom passe par `stdendian.h`, `from_le_u32` /
  `from_le_u16` et des `memcpy` pour les accès non alignés : aucun cast brut
  ne dépend de l'ordre des octets de la machine.
- **popcount** : l'Ada utilise `__builtin_popcountll` ; Fathom le fait
  aussi dès que le compilateur le fournit. Sur AArch64, GCC le résout en
  instruction `CNT`, matérielle elle aussi.
- **Tasking** : le Lazy SMP repose sur GNARL (threads POSIX), identique sur
  les deux architectures.

Seul vrai manque : **PEXT**, l'extraction parallèle de bits de BMI2, n'existe
pas sur AArch64. Le moteur utilise alors le repli logiciel de
`bbchess-bits.c` — le même chemin que la construction `portable` en x86-64,
environ 25 % plus lent qu'un binaire x86-64 release, mais correct.

## 10.2 Build natif sur AArch64

Sur un Raspberry Pi OS 64-bit ou une distribution arm64 :

```bash
sudo apt install gnat gprbuild gcc
make                 # release, cible détectée depuis uname -m
make checked         # release + contrôles d'exécution (campagnes SPRT)
make debug           # assertions + tous les avertissements
make test            # release + --selftest
make info            # affiche TARGET/aarch64 et les options retenues
```

Le `Makefile` lit `uname -m` : sur `aarch64` il passe
`-XBABA_TARGET=aarch64` à gprbuild et choisit `-march=armv8-a` par défaut
(niveau de base, valable de Cortex-A53 à Graviton). `make ARCH=native` ou
`make ARCH=cortex-a76` force un autre niveau ; `make ARCH=generic` n'ajoute
rien.

Dans `babachess.gpr`, `BABA_TARGET=aarch64` retire `-mpopcnt -mbmi -mbmi2`,
ne définit pas `REL` (donc `bbchess-attacks.adb` importe `baba_pext` au lieu
de l'intrinsèque `__builtin_ia32_pext_di`) et compile `bbchess-bits.c` sans
`immintrin.h`. Sur `aarch64`, `release` et `portable` produisent donc le
même code de glissement ; la différence reste le mode `debug` (assertions)
et `checked` (contrôles).

## 10.3 Cross-compilation depuis x86-64

Paquets nécessaires (Ubuntu 24.04) : `gnat-13-aarch64-linux-gnu`,
`gcc-aarch64-linux-gnu`, `libc6-dev-arm64-cross`, `gprbuild`,
`qemu-user-static` pour exécuter les tests.

```bash
gprconfig --target=aarch64-linux -o aarch64.cgpr
gprbuild --config=aarch64.cgpr -P babachess.gpr \
         -XMode=release -XBABA_TARGET=aarch64
qemu-aarch64-static -L /usr/aarch64-linux-gnu ./bin/babachess --selftest
```

`-XBABA_TARGET=aarch64` est **obligatoire** en croisé : un fichier de
projet ne peut pas déduire la cible du compilateur, et sans lui gprbuild
transmettrait `-mbmi2` à un compilateur qui ne le connaît pas.
`gprconfig` doit avoir détecté le GNAT croisé ; il sonde la cible en
cherchant la ligne `^   /usr/lib/gcc(-cross)/<cible>/<version>/adalib` dans
`gnatls -v`, ce qu'une chaîne système installée fournit mais pas une chaîne
simplement extraite dans un répertoire personnel. Dans ce cas, la séquence
explicite ci-dessous est celle qui a été exercée de bout en bout (mêmes
options que le mode `release`) :

```bash
mkdir -p obj-aarch64 bin
aarch64-linux-gnu-gcc-13 -O3 -Isrc/fathom -c src/fathom/tbprobe.c        -o obj-aarch64/tbprobe.o
aarch64-linux-gnu-gcc-13 -O3 -Isrc/fathom -c src/fathom/bbchess-tbwrap.c -o obj-aarch64/bbchess-tbwrap.o
aarch64-linux-gnu-gcc-13 -O3 -c src/bbchess-bits.c                       -o obj-aarch64/bits.o
aarch64-linux-gnu-gnatmake --GCC=aarch64-linux-gnu-gcc-13 -c babachess.adb -Isrc \
  -gnat2022 -gnatp -gnatN -O3 -gnatf -gnatep=$PWD/src/prep.data -D obj-aarch64
aarch64-linux-gnu-gnatbind-13 -Iobj-aarch64 -Isrc obj-aarch64/babachess.ali
aarch64-linux-gnu-gnatlink-13 --GCC=aarch64-linux-gnu-gcc-13 -o bin/babachess-aarch64 \
  obj-aarch64/babachess.ali obj-aarch64/tbprobe.o obj-aarch64/bits.o obj-aarch64/bbchess-tbwrap.o
```

Les objets C sont listés **positionnellement** pour `gnatlink` (`-largs` est
une option de `gnatmake`, pas de `gnatlink`), et un `--sysroot` doit être
ajouté si la chaîne croisée déplacée exige d'être pointée vers son sysroot.

## 10.4 Ce qui a été ajusté pour le port

- `babachess.gpr` : variable `BABA_TARGET` (défaut `x86_64`, donc une
  construction x86-64 directe reste inchangée) et commutateurs ISA
  conditionnés ; `Makefile` : détection `uname -m`, `BABA_TARGET` transmis,
  `-march=armv8-a` par défaut sur ARM.
- `src/bbchess-bits.c` : `immintrin.h` n'est inclus que sous `__BMI2__` ;
  sur AArch64 le repli logiciel est compilé en `-O3` dans tous les modes.
- **Table de transposition** : aucun changement de code. L'entrée reste un
  couple de mots 64 bits `Atomic` (Data, Key_Xor = Key xor Data) ; `pragma
  Atomic` implique `Volatile` et GNAT le traduit en accès séquence-cohérents
  (`mov`/`xchg` sur x86-64, `ldar`/`stlr` sur AArch64). Le schéma ne dépend
  d'aucun ordre entre les deux écritures : si les deux mots viennent de deux
  `Store` différents, l'équation `Key_Xor xor Data = Key` force `Data` à
  être la charge publiée par l'écriture qui a posé `Key_Xor`. Une paire
  déchirée est rejetée, et la fenêtre ABA de l'ancien schéma « clé écrite en
  dernier » ne peut pas se rouvrir. Voir `DEVELOPMENT.md` §112.
- **Fathom** : inchangé — `stdendian.h`, accès non alignés par `memcpy`,
  `__builtin_popcountll` hors x86. Aucune retouche du code vendored.
- **Interfaces et représentations** : aucune clause `at mod`, `Bit_Order`
  ou `Default_Bit_Order` dans `src/` ; `Interfaces.C` ne sert qu'à des
  constantes dans `BBChess.Syzygy`.

## 10.5 Validation

Les mêmes binaires compilés pour les deux cibles ont été comparés :

| Contrôle | x86-64 | AArch64 (qemu-user) |
|---|---|---|
| `--selftest` | 322/322 | 322/322 |
| perft départ 1–5 | 20 / 400 / 8 902 / 197 281 / 4 865 609 | identiques |
| roque 1–3 | 48 / 2 039 / 97 862 | identiques |
| prise en passant 1–3 | 14 / 191 / 2 812 | identiques |
| `scripts/perft_suite.sh` | 30/30 | 30/30 |
| `--bench` 9 / 12 / 14 (nœuds) | 467 051 / 1 809 934 / 4 767 382 | identiques |

Les compteurs de `--selftest` sont ceux mesurés au commit du port (322) ; la
suite a gagné deux contrôles depuis (`DEVELOPMENT.md` §117 et §120), sans
changer les arbres de recherche ni les valeurs de perft.

Les temps diffèrent (qemu-user émule l'instruction), les **comptes de nœuds
et les scores ne doivent pas** : toute divergence serait un bug de
portabilité, pas une différence acceptable.

Reproductibilité : depuis une simple archive du commit (`git archive HEAD`),
`make test` passe en x86-64 et la séquence croisée de 10.3 produit un binaire
ARM64 qui passe 322/322 sous qemu. Aucun fichier non versionné n'est
nécessaire ; le binaire, lui, n'est volontairement pas versionné. Le job CI
`arm64-cross` (`.github/workflows/ci.yml`) rejoue cette compilation et ce
self-test sous qemu à chaque push ; il ne publie rien.

## 10.6 Limites connues

- **Validation ARM64 par émulation** : les tests ci-dessus tournent sous
  `qemu-user`, qui ne modélise pas le modèle mémoire faible. Le schéma
  atomique de la TT est sûr par construction (voir 10.4), mais une passe
  `--selftest` et une campagne SMP sur un vrai Raspberry Pi restent la
  porte finale avant de distribuer un binaire ARM64.
- **Pas de PEXT** : les attaques glissantes passent par le repli logiciel,
  d'où un débit inférieur d'environ un quart à celui du binaire x86-64
  release, comparable à la construction x86 `portable`.
- **Syzygy 6–7 pièces** : disponible sur ARM64 (adressage 64 bits), comme
  sur x86-64 ; les tables restent optionnelles (`--syzygy`, `SyzygyPath`).
- **ARM32** : non supporté par ce port. Si une cible 32 bits était visée,
  elle serait limitée aux tables Syzygy ≤ 5 pièces (adressage 32 bits) et
  exigerait des accès non alignés par `memcpy` partout ; ce n'est pas un
  objectif du projet.

## 10.7 Branches

| Branche | Rôle |
|---|---|
| `main` | ligne 1.x figée : référence x86-64, correctifs de bugs uniquement (branche par défaut du dépôt) |
| `babachess-2.x` | développement actif, inclut le support ARM64 (ce portage) ; publiée en **2.0.0** (tag `v2.0.0`), sur laquelle `main` pourra être avancée |

La ligne 1.x reste la référence de force ; tout changement de comportement
mesuré (recherche, évaluation) est développé sur `babachess-2.x`, validé par
les portes habituelles, et ne rejoint `main` qu'à une release.

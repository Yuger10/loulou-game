<!-- Gabarit cothon 0.4.0 (setting-up-docs), adopté dans Conductor (cothon 0.2.0-2 et 0.4.0-6). -->
# Plan : 🎼 L'Île du Grand Concert (saison 3, île 5, grand final)

Spec : [spec.md](spec.md)

Chaque phase est une PR livrable seule (chaque merge est en production une minute après). Avant chaque PR : rebase sur `main`, `bun run verify`, puis la livraison selon la règle « Track livrée en plusieurs PR » de [conductor/workflow.md](../../workflow.md) (section « Fin de track : livraison ») : phases 1 et 2 par `bun run release patch "résumé"`, phase 3 (la dernière) par `bun run release track "résumé"`, numéro pris sur `main` après le rebase ; et la section du PRD. Les numéros entre parenthèses renvoient au « Comportement attendu » de la spec.

## Tâches

### Phase 1 : le xylophone partagé et « Do, ré, mi » (`notes`) : une PR

Visible après le merge : « Do, ré, mi » dans « Choisir un jeu » sur toutes les îles, et le groupe « 🎵 Musique » de l'espace parents.

- [x] 1. Tests d'abord : créer `test/concert.test.js` (même harnais que `test/musique.test.js:1-70`) avec les sections « Le xylophone » (1 à 4) et « Do, ré, mi » (5 à 14). Lancer `bun run test concert` : échec attendu (slice absente).
- [x] 2. Tests d'abord : solveur `notes` dans `test/games.test.js` (15), tel qu'écrit dans « Contrat DOM de `notes` et de `melody` » de la spec (il n'utilise que les sélecteurs de ce contrat).
- [x] 3. Tests d'abord : dans `test/musique.test.js:289-291` et `351-353`, remplacer `"logique"` par `"musique"` et le libellé par « compétence « Musique » » (D16). Ajouter dans `test/concert.test.js` : `logique` ne contient plus `rhythm` ni `pitch` (13), et une partie avec `state.skills.rhythm` affiche ses chiffres sous « 🎵 Musique » (14).
- [x] 4. Slice `js/features/xylophone/` (`xylophone.js`, `xylophone.css`, `index.js`) : `XYLO_NOTES`, `xyloHTML`, `playXylo`, `staffSVG` (tables de la spec). `openGoldenXylophone` n'est pas encore exporté. Déclarer la slice dans `js/slices.cjs` juste après `hints`, sa feuille dans `CSS_ORDER` avant `island.css`, et l'importer dans `js/app/main.js` juste après `../features/hints/index.js` (ligne 21).
- [x] 5. `@typedef NotesRound` et `notesRound` (`@param`, `@returns {NotesRound}`) dans `js/entities/difficulty/difficulty-s3.js`, sur le modèle de `difficulty-s2.js` (bloc commenté comme `pitchRound`, `import { tierValue } from './difficulty.js'`, déjà exporté). Le créer s'il n'existe pas : déclaré dans la slice `difficulty` de `js/slices.cjs` après `difficulty-s2.js`, et réexporté par `js/entities/difficulty/index.js` dans un bloc `export { … } from './difficulty-s3.js'` (comme le bloc de `difficulty-s2.js`, lignes 39-53).
- [x] 6. `js/features/minigames/notes/` (`notes.js`, `notes.css`, `index.js`) : `renderNotes`, anti-répétition de la cible, `#notes-listen`, `loseLife(..., { onRetry: renderNotes, disable: false })`, `winSoon()`, `registerGame('notes', …)`, `registerHints('notes', …)`. Slice `minigame-notes` dans `js/slices.cjs` après `minigame-mirror`, CSS avant `island.css` ; `import '../features/minigames/notes/index.js';` dans `js/app/main.js` après la ligne de `mirror` (ligne 66).
- [x] 7. Tables : `GAME_TYPES`, `AGE_GAME_TYPES` (tranche `max: 5` avec un commentaire comme pour `rhythm`), `GAME_LIST`, `GENEROUS_KINDS`, `NO_TIMER_KINDS`, `PROGRESS_CHEERS`.
- [x] 8. `SKILL_GROUPS` : groupe `musique` en dernier (`rhythm`, `pitch`, `notes`), `logique` sans `rhythm` ni `pitch`.
- [x] 9. `bun run sync`, puis `bun run typecheck` (strict sur tout `js/`) et `bun run check` verts.
- [x] 10. Test S8 (règles CSS de `.xylo` présentes) ; S8b proposé à Amrou sur téléphone. Doc : `conductor/tracks.md` (phase 1 livrée).

### Phase 2 : « La mélodie » (`melody`) : une PR

Visible après le merge : « La mélodie » dans « Choisir un jeu » sur toutes les îles.

- [x] 11. Tests d'abord : section « La mélodie » de `test/concert.test.js` (16 à 24) ; dans `test/games.test.js` (`playToWin`) et `test/companions.test.js`, l'attente de `#melody-state[data-turn="you"]` écrite dans « Jouable par le harnais » ; solveur `melody` dans `test/games.test.js` (25) : la suite des `data-n` de `#melody-score .ml-note` (et, en portée, `n = (104 - cy) / 8` qui doit donner la même suite) égale celle des lames de la solution. Échec attendu.
- [x] 12. `@typedef MelodyRound` et `melodyRound` (`@returns {MelodyRound}`) dans `js/entities/difficulty/difficulty-s3.js`, réexporté par `js/entities/difficulty/index.js` ; `melody` dans `LIVES_TABLE` (`{ 2: 3, 3: 3, 4: 2, 5: 2 }`) et `NO_TIMER_KINDS`.
- [x] 13. `js/features/minigames/melody/` : `MELODIES`, `renderMelody` (écoute à 650 ms, touches ignorées pendant l'écoute, `covered` au palier 3, lecture aux paliers 4 et 5 puis jeu de la mélodie et `winSoon(melodyReadEnd(n))` avec les constantes `MELODY_READ_STEP`, `MELODY_NOTE_MS`, `MELODY_END_MARGIN` : la victoire attend la fin de la mélodie jouée, comme le rythme magique depuis la v66.15, `test/rythme-lecture.test.js`), `#melody-listen`, `q.replay()` à 1,6 fois plus lent, indices. Slice `minigame-melody` après `minigame-notes`, et son import dans `js/app/main.js` après celui de `notes`.
- [x] 14. Tables : `GAME_TYPES`, `AGE_GAME_TYPES` (`max: 5`), `GAME_LIST`, `PROGRESS_CHEERS`, `SKILL_GROUPS.musique` (+ `melody`).
- [x] 15. `bun run typecheck` vert (strict sur tout `js/`) ; `bun run sync`, `bun run check` vert ; S8b (paliers 1 et 5) proposé à Amrou.

### Phase 3 : l'île, l'histoire, le grand final et le xylophone d'or : une PR

Prérequis : `saison3-ouverture` mergée (dont les fichiers frères vides `characters-s3.js`, `characters-art-s3.js`, `squishies-s3.js`, `squishy-art-s3.js`, `story-s3.js`, `island-s3.js`), et les quatre îles précédentes (`crayons`, `dumplings`, `coffres`, `chatouilles`) dans `WORLDS`. Visible après le merge : l'île au niveau 102, son chapitre, le final, le xylophone d'or.

- [x] 15 bis. Tests existants à effectif figé (spec, « Tests existants touchés » ; `conductor/checklist-ile.md`, « 2 quater »), avant le code des personnages et des squishies : `test/smoke.test.js` « personnages : les N ids possèdent un SVG » (N + 4), `test/squishies.test.js` « 3 séries au lancement… » (`'concert'` à la fin) et « 6 modèles par série (N squishies) » et « noms uniques » (N + 6). Ils échouent jusqu'aux tâches 19 et 21.
- [x] 16. Tests d'abord, clés en double : dans `test/concert.test.js`, une section « Clés uniques » qui échoue si une clé est écrasée ou reprise : le nombre d'entrées `world: 'concert'` vaut exactement 4 dans `CHARACTERS`, 8 dans `ITEMS`, 2 dans `CRAFTED`, 5 dans `DECOS`, 6 dans `SQUISHIES` (série `concert`), chacune avec le `name` de la spec (une clé en double dans un objet littéral écrase l'autre en silence) ; aucune clé de `ITEMS`, `CRAFTED`, `DECOS` n'est aussi une clé de `WARDROBE` (`js/features/wardrobe/wardrobe.js:61`) ; aucun id de `CHARACTERS` n'est un id de `COMPANIONS` ; aucun `name` de personnage de l'île n'est le `name` d'un autre personnage ou d'un compagnon ; `GAME_TYPES` n'a aucun doublon. Échec attendu avant les données.
- [x] 16 bis. Tests d'abord : sections « L'île » (26 à 30), « Le chapitre et le final » (31 à 36, 40), « Le xylophone d'or » (37 à 39, 43) et « Sauvegarde » (41, 42) de `test/concert.test.js`. Échec attendu.
- [x] 17. Sauvegarde (zone sensible) : `season3Done: boolean` dans le `@typedef GameState` et `season3Done: false` dans `DEFAULT_STATE` ; mettre `test/licornes.test.js:499` (`ev('SAVE_VERSION') === 9`) au nouveau numéro, même force ; les tests de migration de `test/concert.test.js` lisent `ev('SAVE_VERSION')`, sans numéro en dur. Puis `SAVE_VERSION` à la version suivante au moment de la livraison, étape de `migrate()`.
- [x] 18. `WORLDS.concert` ; thème CSS ; `ISLE_SCENERY_S3.concert` dans `js/features/island/island-s3.js` (avec le xylophone doré ou le drap selon `state.season3Done`).

### Livraison après intégration des migrations précédentes

La migration 10 (`expeditionIntroSeen`), les caisses v11, les souvenirs v12 et les étoiles v13 sont déjà sur `main`. Le Grand Concert conserve ces étapes et ajoute `season3Done` en migration 14. Après les livraisons v76 et v77, cette track est livrée en v78.
- [x] 19. Personnages dans `CHARACTERS_S3` (`js/entities/character/characters-s3.js`) et leurs 4 dessins dans `season3Art(ART, kit)` (`js/entities/character/characters-art-s3.js`, outils lus dans `kit` comme `season2Art`) ; aucun dessin existant, ni `characters.js`, ni `characters-art.js` touché (sauf une ligne au `@typedef ArtKit` et aux deux appels si un outil manque, règle « 2 bis »).
- [x] 20. Objets, recettes, décorations (`items.js`).
- [x] 21. Série de squishies « Concert » : la série en une ligne dans `SQUISHY_SERIES`, `SQUISHY_SERIES_ORDER` et `SQUISHY_ISLAND_SERIES` (`js/entities/squishy/squishies.js`), les 6 modèles dans `SQUISHIES_S3` (`js/entities/squishy/squishies-s3.js`), les 6 dessins dans `SQ_ART_S3` (`js/features/squishies/squishy-art-s3.js`, sur le modèle de `'licorne-etoile'`, `squishy-art.js:550-558`), et `SQ_BOX_COLORS.concert` en une ligne dans `js/features/squishies/squishy-art.js`.
- [x] 22. `MUSIC_THEMES.concert` et `'concert-fete'`.
- [x] 23. `STORY_S3.concert` (`js/features/story/story-s3.js`) et `EPISODES.concert` (`episodes.js`).
- [x] 24. `openGoldenXylophone` dans la slice `xylophone` (export ajouté à son `index.js`).
- [x] 25. `js/features/story/finale3.js` (déclaré dans la slice `story` après `finale.js`), son déclenchement dans `storyWin`, ses styles dans `story.css` ; journal (`data-finale="2"` et `"3"`, `data-xylo`, ✅) ; bouton `#btn-xylo` du dialogue de Stella.
- [x] 26. `bun run sync`, `bun run typecheck` puis `bun run verify` verts (S1 à S7).
- [x] 27. Doc : `conductor/niveaux.md` (« Dans le jeu, aujourd'hui » : la cinquième île de la saison 3 existe), `conductor/tracks.md`, `README.md` si la structure change ; section du PRD avec le paragraphe « Pour le parent » de la spec.
- [x] 28. Lignes 👤 S9 à S14 proposées à Amrou et à la joueuse ; leurs choix (noms gardés ou changés) vont dans le journal de décisions.

## Preuves

Chaque affirmation pointe vers une preuve : commande exacte, code de sortie, chemin de la sortie. `build-only` n'est jamais une preuve de comportement.

| Ligne du smoke test | Résultat | Niveau | Preuve |
|---|---|---|---|
| S1 | réussi | test-verified | `bun run test concert` (exit 0, 12 suites) ; rouge constaté avant le code par `prove-red-green.sh` (exit 1 sans le changement, exit 0 avec), phase par phase |
| S2 | réussi | test-verified | `bun run test games` (exit 0) : `notes` et `melody`, paliers 1 à 5, 3 tirages chacun |
| S3 | réussi | test-verified | `bun run test companions` (exit 0) |
| S4 | réussi | test-verified | `bun run test musique` (exit 0) |
| S5 | réussi | test-verified | `bun run test smoke`, `bun run test niveaux` (exit 0) |
| S6 | réussi | test-verified | `bun run test licornes` (exit 0) ; seul le numéro de version y change (journal, ligne 15) |
| S7 | réussi | test-verified | `bun run verify` (exit 0 : 84 suites, puis le holdout `sauvegardes`) |
| S8 | réussi | test-verified | `bun run test concert-xylophone` (exit 0), section « la feuille de style (S8) » |
| S8b | à faire par Amrou | humain | réponse d'Amrou dans la PR (l'agent n'a vu que des images à 320 px, journal ligne 20) |
| S9 à S14 | à faire par Amrou et la joueuse | humain | réponse d'Amrou dans la PR |

## Journal de décisions

En ajout seul : une décision fausse reçoit une nouvelle ligne qui la remplace, on ne modifie ni ne supprime une ligne.

| # | Décision | Décidé par | Pourquoi | Preuve | Résultat |
|---|---|---|---|---|---|
| 1 | Trois phases : `notes`, `melody`, puis l'île avec le final | politique | Brief de la saison 3 : chaque mini-jeu seul, puis l'île ; le final reste avec son chapitre pour ne jamais livrer un chapitre qui ne mène nulle part | spec, Comportement attendu | gardée |
| 2 | Taille des fichiers (D26) : l'ancienne règle d'avant la v66.16 (`characters-art-saison3.js` et `ART_S3`, `characters-art-kit.js`, `rounds-saison3.js`, export de `tierValue`) est remplacée par le modèle `-s2` à 800 lignes : `characters-s3.js`, `characters-art-s3.js` (`season3Art`), `squishies-s3.js`, `squishy-art-s3.js` (`SQ_ART_S3`), `story-s3.js`, `island-s3.js`, `difficulty-s3.js` | politique | La v66.16 a posé le modèle `-s2` et abaissé `max-lines` à 800 ; nouvelle section « 2 bis » de `conductor/checklist-ile.md` | `.oxlintrc.json:40`, `js/entities/character/characters-art-s2.js`, `js/entities/difficulty/difficulty-s2.js` | remplace l'ancienne règle |
| 3 | Lecture de `melody` (critère 20) : la référence au rythme magique suit la v66.15 (la victoire attend la fin du rythme joué, `winSoon(play(false, null) + READ_END_PAUSE)`) ; `melodyReadEnd(n)` reste le délai nommé de `melody`, de même effet | politique | La v66.15 a remplacé `READ_END_DELAY = 900` par la fin réelle du rythme joué | `js/features/minigames/rhythm/rhythm.js:31-32,193`, `test/rythme-lecture.test.js` | gardée |
| 4 | Une seule PR pour toute la track, livrée une fois par `bun run release track` ; les phases restent des commits séparés | Amrou (consigne du workflow du 27/11/2026) | Elle prime sur le découpage en trois PR écrit dans la spec et dans ce plan ; les lignes « `conductor/tracks.md` (phase N livrée) » et les `release patch` intermédiaires n'ont donc plus d'objet | corps de la PR | remplace la ligne 1 pour la livraison |
| 5 | `notesRound` et `melodyRound` vivent dans un fichier frère `js/entities/difficulty/difficulty-s3-concert.js`, réexporté par `difficulty/index.js`, et non dans `difficulty-s3.js` | Claude | `difficulty-s3.js` fait 299 lignes : y ajouter deux fonctions lui ferait passer la limite de 300 lignes du contrôle « violations ajoutées » de la CI (`conductor/checklist-ile.md`, « 2 bis ») ; même modèle, mêmes noms, mêmes types | `wc -l js/entities/difficulty/difficulty-s3.js` ; `bash .cothon/bin/new-violations.sh` | à juger à la revue |
| 6 | Les suites de la track sont plusieurs fichiers courts `test/concert-*.test.js` et un harnais `test/tools/concert.js`, au lieu du seul `test/concert.test.js` de la spec ; `bun run test concert` les lance tous | Claude | Limite de 300 lignes par fichier et de 50 lignes par fonction du contrôle de qualité (`conductor/checklist-ile.md`, « 2 bis ») ; même découpage que les quatre îles précédentes | `test/concert-*.test.js` | gardée |
| 7 | Les slices `minigame-notes` et `minigame-melody` sont déclarées à la fin des mini-jeux (après `minigame-sentence`), et non juste après `minigame-mirror` | Claude | La spec a été écrite quand `mirror` était le dernier mini-jeu ; depuis, les jeux des quatre îles de la saison 3 se sont ajoutés après lui. L'ordre ne change rien au jeu (aucune dépendance entre mini-jeux) | `js/slices.cjs`, `js/app/main.js` | à juger à la revue |
| 8 | Au palier 5 de `notes`, `notesRound(5).lames` vaut `[]` (pas de xylophone, seulement les 5 petites portées) ; toucher une petite portée ne joue pas de note | Claude | La table de la spec donne « 5 notes différentes dont la cible » à la place des lames, tirées par le jeu ; aucun son n'est demandé pour les cases, et jouer la note d'une case permettrait de répondre à l'oreille par essais | `js/entities/difficulty/difficulty-s3-concert.js`, `js/features/minigames/notes/notes.js` | à juger à la revue |
| 9 | Dans `melody`, une réécoute ne redécouvre jamais les points cachés du palier 3, que ce soit par le bouton « 🔈 Écouter » ou par l'indice 2 (qui rejoue lentement, en allumant les lames) | Claude | D27 l'écrit pour le bouton ; pour l'indice, la spec ne dit rien : garder les points cachés garde l'exercice de mémoire, et les lames qui s'allument montrent déjà la mélodie | `test/concert-melody-jeu.test.js` (critères 22 et 23) | à juger à la revue |
| 10 | Les mélodies sont dans un fichier frère `js/features/minigames/melody/melody-tunes.js` (`MELODIES`, typé `Record<number, number[][]>`), pas dans `melody.js` | Claude | Limite de 300 lignes par fichier du contrôle de qualité ; `melody.js` l'importe | `js/slices.cjs` (slice `minigame-melody`) | gardée |
| 11 | Un point de la partition s'allume (`lit`) quand sa note sonne, en plus de sa lame | Claude | « Écoute et regarde la mélodie » : même repère que les points de « Grave ou aigu ? », la référence visuelle de la spec ; rien n'est lu par les tests | `js/features/minigames/melody/melody.js` (`melodySound`) | à juger à la revue |
| 12 | Tâche 10 : la ligne « `conductor/tracks.md` (phase 1 livrée) » est sans objet (une seule PR, ligne 4) ; le registre est mis à jour une fois, à la livraison | Claude | consigne d'une seule PR | `conductor/tracks.md` | gardée |
| 13 | Les 4 personnages sont dans un fichier frère `js/entities/character/characters-concert.js` (`CHARACTERS_CONCERT`, étalé dans `CHARACTERS_S3`), et leurs 4 dessins dans `js/entities/character/characters-art-s3-concert.js` (`concertArt`, appelé par `season3Art`) | Claude | `characters-s3.js` (261 lignes) et `characters-art-s3.js` (298 lignes) auraient dépassé la limite de 300 lignes du contrôle « violations ajoutées » de la CI ; `characters.js` et `characters-art.js` ne changent pas | `wc -l`, `bash .cothon/bin/new-violations.sh` (0 ajoutée) | à juger à la revue |
| 14 | Le garde des zones sensibles reconnaît le nouveau fichier de dessins : le motif des fichiers `characters-art` reçoit le suffixe `-s3-concert` dans `test/tools/sensitive.js` (avec son cas de `--selftest`) et ligne de `docs/factory/AUDIT.md` (section 8). `AGENTS.md` (ligne « Toucher aux dessins ») et `.github/CODEOWNERS` (zone protégée) ne sont pas modifiés par l'agent | Claude | Un fichier de dessins hors du motif aurait échappé à la relecture humaine obligatoire ; étendre le garde le renforce. `AGENTS.md` et `.github/` restent à la main d'Amrou | `bun run selftest` ; corps de la PR | décision d'Amrou attendue pour `AGENTS.md` et `CODEOWNERS` |
| 15 | Trois assertions existantes, hors de la liste de la spec, sont réécrites avec la même force : `test/licornes.test.js` (`m.v === 10` devient `14`, quelques lignes sous la ligne 499 nommée par la spec) ; `test/saison3-migration.test.js` (`oldSave().v` : `SAVE_VERSION - 1` devient `9`, la version d'avant `expeditionIntroSeen`) ; `test/crayons-cles.test.js` (les clés de `CHARACTERS_CONCERT` s'ajoutent au compte des personnages lus dans le texte source) | Claude | La spec demande `SAVE_VERSION + 1` et un fichier frère est imposé par la limite de 300 lignes : ces trois vérifications échouaient sans pouvoir rester vraies. Chacune garde son scénario (la migration depuis la version 9 traverse maintenant deux étapes ; le compte des clés couvre un fichier de plus). Aucune n'est affaiblie ni supprimée | `bun run test licornes saison3 crayons-cles` (exit 0) | à juger à la revue (écart à la règle « Tests existants touchés ») |
| 16 | Dessins des squishies : `body: 'ovale-v'` pour la guitare, la note croche et la clé de sol, au lieu de `'ovale'` écrit dans la spec | Claude | `'ovale'` n'est pas un corps de `SQ_BODIES` (`rond`, `ovale-h`, `ovale-v`, `carre`) : il aurait donné un corps rond sans le dire. Les trois modèles sont hauts (manche, hampe, boucle) | `js/features/squishies/squishy-art.js` (`SQ_BODIES`), `test/concert-objets.test.js` | à juger à la revue |
| 17 | Les deux boutons du journal (« Revoir le grand final », « 🎼 Mon xylophone d'or ») et leurs gestionnaires sont dans `finale3.js` (`season3JournalHTML`, `season3JournalBind`), appelés par `story.js` | Claude | `story.js` fait 786 lignes pour un plafond de 800 : la spec estimait 25 lignes de journal, il en reste 14 | `wc -l js/features/story/story.js` | gardée |
| 18 | Le gestionnaire du bouton de la saison 2 vise `[data-finale="2"]` et non le premier `[data-finale]` | Claude | Une partie peut finir la saison 3 sans avoir résolu l'énigme des Licornes : le premier `[data-finale]` serait alors celui de la saison 3, et il ouvrirait le final de la saison 2. Le test de `test/licornes.test.js` (premier `[data-finale]`) reste vrai sans modification (critère 40) | `test/concert-journal.test.js` | gardée |
| 19 | `openGoldenXylophone` est dans un fichier frère `js/features/xylophone/xylo-gold.js` ; dans le final, le xylophone montré (scène 2 et écran du trésor) n'a ni noms ni gestionnaire, et son conteneur porte `pointer-events: none` | Claude | Taille des fichiers ; la spec demande un xylophone « non cliquable » à la scène 2, et l'écran du trésor a déjà son bouton « 🎼 Jouer maintenant » | `test/concert-final.test.js` (critère 33) | à juger à la revue |
| 20 | Vérification visuelle faite par l'agent sur des images des écrans (planche des 4 personnages, des 6 squishies et du paysage ; « Do, ré, mi » paliers 1, 4, 5 ; « La mélodie » paliers 2 et 5 ; xylophone d'or ; final), page jsdom figée à 320 px, rendue par `qlmanage`. Deux retouches en ont résulté : la scène de `notes` n'a plus de bordure (les 8 lames du palier 4 débordaient de 2 px), les oreilles de Trompi ne sortent plus du cadre | Claude | jsdom ne fait pas de mise en page ; ce n'est pas la ligne S8b (téléphone réel), qui reste à Amrou | images non commitées (dossier de travail de l'agent) | S8b à S14 restent à faire par Amrou |

## Écarts et non vérifié

Livrée en v78 après les tracks déjà intégrées à `main`, en une seule PR (journal, ligne 4). La migration finale est v14, après v10 (ouverture saison 3), v11 (boîtes), v12 (souvenirs) et v13 (étoiles).

Écarts à la spec, tous au journal de décisions :
- fichiers frères imposés par la limite de 300 lignes : `difficulty-s3-concert.js` (ligne 5), `melody-tunes.js` (ligne 10), `characters-concert.js` et `characters-art-s3-concert.js` (ligne 13), `xylo-gold.js` (ligne 19) ; suites de test en plusieurs fichiers (ligne 6) ;
- trois assertions existantes réécrites hors de la liste de la spec, avec la même force (ligne 15) ;
- le garde des zones sensibles étendu au nouveau fichier de dessins (ligne 14) ; `AGENTS.md` et `.github/CODEOWNERS` restent à mettre à jour par Amrou ;
- corps des dessins de trois squishies : `ovale-v` au lieu de `ovale` (ligne 16) ;
- place des slices des deux jeux dans le manifeste (ligne 7).

Non vérifié par l'agent (lignes 👤 du smoke test) : S8b (téléphone réel), S9 (justesse et douceur des 8 notes à l'oreille), S10 (jouer le son coupé), S11 (la joueuse comprend seule), S12 (émotion du final, réactivité du xylophone d'or), S13 (espace parents à l'œil), S14 (noms et dessins des 4 personnages et de la série « Concert », à garder ou à renommer avec la joueuse).

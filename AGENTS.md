# Le Lagon Magique

## Ce que fait le projet
Jeu éducatif en français pour une enfant de 6 ans (mathématiques, lecture, logique) : des îles, des personnages, des mini-jeux, une collection. PWA sans dépendance de production, jouée sur téléphone et tablette, en ligne sur GitHub Pages depuis `main` : **chaque merge est en production une minute après.** Données uniquement sur l'appareil (`localStorage`).

## Commandes
- Installer : `bun install` (installe aussi le hook git). **bun seulement** : npm, yarn et pnpm sont interdits, `check` échoue si leur lockfile apparaît.
- Vérifier avant de terminer : `bun run check` (obligatoire, doit passer) : garde des lockfiles, lint et format, docs, tests en parallèle (environ 20 s).
- Tests ciblés : `bun run test jardin` (filtre sur le nom des suites).
- Avant une PR : `bun run verify` (`check` puis les tests holdout de `test/holdout/`). Le hook `pre-push` relance `bun run verify` et signe sa preuve (`.cothon/bin/attest.sh`) ; la CI GitHub (`.github/workflows/cothon.yml`, jobs `check-*`) relance tout sur chaque PR, puisque le projet a un holdout.
- Fusionner une PR : seulement `bash .cothon/bin/ship.sh <n>`, depuis un checkout propre de la branche par défaut à jour (`git fetch origin && git switch --detach origin/main`), sur la phrase explicite de l'humain (`--dry-run` pour voir).
- Contrat de sortie de `check`, `verify` et des scripts : `0` réussi, `1` échec, `2` bloqué (un outil n'a pas pu tourner) ; bloqué n'est jamais une réussite. Les scripts non triviaux ont un `--selftest` (`bun run selftest`).
- Types : `bun run typecheck` (TypeScript 7 vérifie le JavaScript en mode **strict**, [ADR 0003](docs/adr/0003-typescript.md), 0,1 s), déjà dans `check` et dans le hook de l'agent.
- Mettre en forme : `bun run format` (le hook de l'agent et le commit le font déjà).
- Après un ajout ou un déplacement de fichier : `bun run sync` (régénère `index.html` et `sw.js`).
- Lancer en local : `bun run start`, puis `http://localhost:8080` (jamais `file://`, les modules ES ne chargent pas).

## Architecture
- **Feature slices** sur 4 couches, en modules ES natifs : `js/app` > `js/features` > `js/entities` > `js/shared`. Voir [ADR 0001](docs/adr/0001-architecture-feature-slices.md) et [ADR 0002](docs/adr/0002-modules-es-natifs.md).
- Une slice n'importe que l'`index.js` d'une autre slice (son API publique), de sa couche ou d'une couche inférieure, sans cycle. Pour prévenir une slice plus haute : un événement (`emit`/`on`, `js/shared/lib/events.js`) ou un point d'accroche. `test/slices.test.js` le vérifie.
- `js/slices.cjs` est le manifeste (ordre des slices, CSS). Où ajouter quoi : [conductor/workflow.md](conductor/workflow.md#où-ajouter-quoi-feature-slices-v51-modules-es-v54).
- Ajouter un mini-jeu : [checklist-mini-jeu](conductor/checklist-mini-jeu.md). Une île : [checklist-ile](conductor/checklist-ile.md). Niveaux : [conductor/niveaux.md](conductor/niveaux.md).
- Sauvegarde versionnée : `SAVE_VERSION` et `migrate()` dans `js/entities/game-state/state.js`.
- Décisions : `docs/adr/` (lire les ADR avant de changer un outil ou un pattern). Outillage et mesures : `docs/factory/` (dont `LEARNINGS.md` : chaque correction d'Amrou y devient un check).

## Comment on travaille
- **Conductor** est la seule convention de spec et de plan : `conductor/tracks/<id>/spec.md` et `plan.md`, registre `conductor/tracks.md`. Cycle et livraison : [conductor/workflow.md](conductor/workflow.md).
- Tests d'abord : le comportement attendu s'écrit dans `test/*.test.js` avant le code. Un nouveau fichier de test est trouvé tout seul par le lanceur.
- Plusieurs sessions livrent en parallèle : le numéro de version s'attribue **à la livraison** (le suivant sur `main`), et on rebase sur `main` avant de pousser. `main` exige une branche à jour (cothon 0.6.1-1) : une PR en retard se met à jour par `gh pr update-branch N`, jamais par un push forcé. Livrer : `bun run release track "résumé"` (67) ou `bun run release patch "résumé"` (66.3, sans track), juste avant la PR ; il reste à compléter la section du PRD.
- L'enfant d'abord : [conductor/product-guidelines.md](conductor/product-guidelines.md) (peu de texte et voix, pas de punition, anti-devinette, pas de minuteur avant le CP).

## Conventions
- **Handlers d'événements : `setHandler(el, 'click', fn)`** (`js/shared/ui/handlers.js`) : il remplace le handler précédent du même type, donc un rendu qui rebranche ses boutons ne crée jamais de doublon. Jamais `el.onclick = …` (oxlint). `addEventListener` direct seulement pour plusieurs écouteurs voulus ou `{ capture: true }`.
- **Voix : tout texte s'écoute d'un toucher** (`js/shared/ui/listen.js`, un seul écouteur pour tout le jeu, rien à brancher). Toucher un texte le lit ; un bouton agit puis dit son libellé si son action n'a rien dit ; un 🔈 (`.btn-speak[data-say]`) fait écouter sans agir. `data-say` donne une forme dite différente du texte. Un bouton inactif porte `aria-disabled="true"` et `data-say-why` (la raison dite), **jamais `disabled`** à l'ouverture d'un écran : son handler ignore alors le toucher. Un mot à lire porte `data-voix="lire"` (jamais dit), un choix écrit de mini-jeu `data-voix="choix"` et `data-say`. Un handler de clic se pose par `setHandler`, qui marque `data-act` un élément non actif : sans lui, l'écoute au doigt lirait l'élément au lieu de l'actionner. `speak(texte, { interrupt, demand, el })` met en file (`interrupt` coupe, `demand` parle même voix coupée) ; `stopSpeech()` fait taire, `newVoiceScene()` annonce un nouvel écran ; `speechSynthesis` ne s'utilise que dans `js/shared/ui/voice.js`. `showToast(msg, say?)` dit son message : `''` quand l'appelant parle déjà. Tout nouvel écran ajoute son scénario dans `test/voix-ecrans.js` (`test/voix-partout.test.js` échoue sinon).
- **Voix enregistrée :** toute nouvelle phrase fixe dite doit être reconnue par `test/voix-clips.test.js` et avoir son clip. Avec les identifiants Azure présents uniquement dans l'environnement local, `bun run voix` régénère les MP3 et `js/shared/ui/voice-clips.js`. Ne jamais mettre une clé ou une région dans `voix/voix.json`.
- **Compatibilité : le jeu doit marcher partout** (choix d'Amrou : c'est pourquoi il est en HTML). Pas d'API récente sans repli : par exemple `toSorted` et `toReversed` (Safari 16) sont interdits, on garde `.sort()` sur une copie si besoin.
- **Hasard : `random()`, `pickRandom()`, `shuffle()`** de `js/shared/lib` (oxlint interdit `Math.random` dans `js/`). Les tests sont rejouables : chaque passage affiche sa graine, et `TEST_SEED=1234 bun run test games` rejoue exactement le même. Un test peut forcer un tirage en remplaçant `Math.random`.
- **Prénoms : `cleanName()` à l'entrée** (`js/shared/lib/text.js`). Tout prénom saisi, chargé ou importé passe par elle avant d'être stocké : il ne contient alors jamais de HTML et s'insère sans risque dans les templates. `test/prenoms.test.js` vérifie chaque porte et refuse toute affectation `x.name = …` d'un joueur sans `cleanName`. De même, **avatars : `fixAvatar()`** (`js/entities/player`) à chaque chargement ou import : un avatar qui n'est ni proposé ni un emoji redevient 👧 (`test/avatars.test.js`).
- **Stockage : `storageWrite()` et `storageRemove()`** de `js/shared/lib` (oxlint interdit `localStorage.setItem` et `removeItem` ailleurs). Elles renvoient `false` si l'écriture échoue (mémoire pleine, navigation privée) et préviennent l'interface : message à l'enfant une fois par session, carte « Enregistrement » dans l'espace parents.
- **Partie lue : `readSave()`** (`js/entities/game-state`) : toute partie enregistrée se lit par elle, pour jouer (`load`) comme pour l'espace parents (autre joueur). Elle migre, garde les champs connus et remet en forme ce qui s'affiche (suivi des jeux, journal des pauses) et la file de révision (`sanitizeReview`, `js/entities/review`) ; un champ absent d'une partie réelle reste absent (holdout). `test/parties-importees.test.js`.
- **Palier joué : `gameDiff()`, essais et minuteur : `normalDiff()`** (`js/features/adaptive`). Le plafond d'un enfant se lit par `playerCap(p)` (sa classe, sinon son âge), jamais par `ageToDiff(p.age)` seul ; les jeux proposés et la règle « pas de minuteur avant 6 ans » restent liés à l'âge. Pendant un défi étoile (`stars.js`), `gameDiff()` vaut un cran de plus, `normalDiff()` non (`test/aller-plus-loin*.test.js`).
- **Fin de mission : `winSoon()`** du moteur (`WIN_DELAY`, ou `WIN_DELAY_LONG` si le jeu finit sur une animation), jamais `setTimeout(onMissionWin, …)` dans un mini-jeu (`test/gardes.test.js`).
- **Bloc vide** : interdit par `no-empty`, sauf avec un commentaire qui dit pourquoi l'échec est sans gravité (`catch { // … }`).
- **État lu par les tests** : les tests lisent l'état du jeu par son nom (`ev('gameSolution')`). Une variable qui ne sert qu'aux tests porte `// oxlint-disable-next-line no-unused-vars -- lu par les tests` : ne pas la supprimer.
- **Types en JSDoc** (pas de fichiers `.ts`, pas de build) : un champ ou un bouton s'annote à sa déclaration (`/** @type {HTMLInputElement} */ (…)`), un point d'accroche a son type, un nom ne change pas de type (un `Set` et un tableau ont deux noms). Jamais `any` ni `@ts-ignore` (`test/gardes.test.js`).
- **Lint** : corriger le code plutôt que désactiver une règle. Toute exception `oxlint-disable` dit pourquoi, sur la même ligne. Les règles encore désactivées sont suivies par la track `lint-regles-completes`.
- Commentaires en français, qui expliquent le *pourquoi*. Styleguides : [JavaScript](conductor/code_styleguides/javascript.md), [HTML et CSS](conductor/code_styleguides/html-css.md).
- Textes (docs, commentaires, PR) en français, termes techniques anglais standards, **pas de tirets cadratins**.

## Interdits
- Merger sans ordre explicite d'Amrou, `push --force`, activer l'auto-merge.
- Poser l'étiquette `human:approved` : seul un humain la pose, jamais l'agent, même sur délégation.
- Annuler une expérience (`git checkout`, `reset`) sans avoir commité son travail avant.
- Modifier à la main `sw.js` et `index.html` (générés par `bun run sync`).
- Assouplir la garde d'architecture (`test/slices.test.js`, `test/tools/boundaries.js`, `js/slices.cjs`) pour faire passer du code.
- Désactiver, affaiblir ou supprimer un test existant pour faire passer `check`.
- Modifier une **zone protégée** : les tests holdout (`test/holdout/`, écrits ou validés par Amrou) et la CI (`.github/`). La CI échoue sans l'étiquette `human:approved`, posée par Amrou seul. Une telle PR le dit en tête de sa description, avec le geste : étiquette `human:approved` (colonne Labels, ou `gh pr edit N --add-label human:approved`), **pas le bouton Approve**, que GitHub refuse à l'auteur (l'agent ouvre les PR avec le compte d'Amrou).
- Modifier `.codex/` ou `.agents/` (config des harness d'agents, comme `.claude/`).
- Retirer une couche de qualité pour économiser ; une dépense en plus (modèle, run payant, CI) se justifie par un gain mesuré (principe 8 du playbook cothon).
- Changer la forme de la sauvegarde sans augmenter `SAVE_VERSION` ni écrire la migration.
- Ajouter une dépendance (`package.json`, `bun.lock`) sans le demander.
- Toucher aux dessins des personnages et compagnons (`characters-art.js`, `characters-art-s2.js`, `characters-art-s3.js`, `characters-art-s3-concert.js`, SVG) sans demande explicite.

## Ressources protégées (cothon 0.2.0-1)
Jamais supprimées, vidées ni réécrites par l'agent : la branche `main` (pas de `push --force`, `reset --hard`, `clean -f`, merge `--admin`, ni changement de sa protection), et les dossiers `js/`, `docs/`, `conductor/`, `test/`, `test/holdout/`, `.git/`, `.github/`. Le hook `PreToolUse` `.claude/hooks/guard-resources.js` refuse ces commandes (sortie 2, `--selftest`) ; il lit la ligne comme le shell (commande par commande, hors guillemets et heredocs), donc citer une commande dans un texte ne déclenche rien. L'agent ne supprime que ce qu'il a créé.

## Zones sensibles (relecture humaine obligatoire)
Sauvegarde et migrations (`js/entities/game-state/`), import de sauvegarde (`js/features/backup/`, entrée non fiable), pause et porte des parents (`js/features/rest/`, `js/features/parents/`), PWA (`sw.js`, `manifest.json`, `index.html`), garde d'architecture, dépendances (`package.json`, `bun.lock`, `bunfig.toml`), config de l'agent et de l'éditeur (`.claude/`, `.codex/`, `.agents/`, `.mcp.json`, `.vscode/`), le garde lui-même (`test/tools/sensitive.js`). Liste complète : [docs/factory/AUDIT.md](docs/factory/AUDIT.md#8-zones-sensibles-proposées).

## Définition de "terminé"
- `bun run check` passe.
- Les critères d'acceptation de la spec sont couverts par des tests.
- La doc touchée par le changement est à jour dans la même PR (ce fichier, `conductor/`, `docs/`, ADR si décision).
- Description de PR au format de `.github/pull_request_template.md` : partie humaine courte, détails pour l'IA dans « Pour l'IA » ; une PR d'agent porte `agent-generated: true` dans son corps et l'étiquette `agent`, un correctif a un titre `fix: …` (métriques : `docs/factory/METRICS.md`).

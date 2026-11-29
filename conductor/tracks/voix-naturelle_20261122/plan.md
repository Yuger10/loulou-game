<!-- Gabarit cothon 0.4.0 (setting-up-docs), adopté dans Conductor. -->
# Plan : une voix plus naturelle

Spec : [spec.md](spec.md). Prérequis : la phase 1 de [voix-partout](../voix-partout_20261122/plan.md) est sur `main` (file de parole, `stopSpeech()`, `toSpoken()` dans `js/shared/lib/spoken.js`, lecteur interne `playItem`).

> **État au 29/11/2026 :** phases 1 à 3 livrées dans **une seule PR** (#111), qui reste en brouillon jusqu'à l'essai sur les appareils de la famille (S6 à S8, S10). Amrou a choisi Eloise après l'essai Azure dans cliamp. Les clips ont été générés avec les identifiants de l'environnement local, jamais écrits dans le dépôt. La livraison v79 est attribuée.
>
> **Relecture du 26/11/2026 (PR 111) :** la CI était rouge sur le job « violations ajoutées » (23 fonctions ou fichiers au-dessus des seuils de qualité, 2 identifiants factices pris pour des secrets). Corrigé sans changer le comportement : `voice.js`, les outils et les tests sont découpés (décisions 16 à 19). Les trois autres points de la relecture restent vrais et attendent Amrou : voir « Écarts et non vérifié ».

Trois PR. Les phases 1 et 2 ne changent rien pour l'enfant (`VOICE_CLIPS` vide) ; la phase 3 allume la belle voix d'un coup. Chaque PR : `bun run check` vert, puis `bun run verify`, corps de PR avec `agent-generated: true`, étiquette `agent`, zones sensibles citées.

## État du dépôt et du jeu après chaque phase

| Après | Dépôt | Ce que voit l'enfant |
|---|---|---|
| Phase 1 seule | `test/tools/voix.js`, `test/tools/voix-phrases.js`, ADR 0007 « Proposée », script `voix` ; pas de `voix/`, pas de `voice-clips.js` | rien ne change (outil de développement seulement) |
| Phases 1 et 2 | `voice-clips.js` avec `VOICE_CLIPS = {}`, `VOICE_SERVICE = ''`, `VOICE_UNLOCK = ''` ; `sw.js` a `VOICE_CACHE` et le bloc `voix:` ; carte parents codée ; pas de `voix/` | rien ne change : lecteur inerte (spec, avant la ligne 14), règle `voix/` du service worker jamais atteinte, carte « Voix » absente |
| Phases 1 à 3 | `voix/voix.json`, `voix/*.mp3`, `voice-clips.js` rempli | la belle voix pour les phrases fixes, Web Speech pour le reste, carte « Voix » chez les parents |

## Fichiers générés ou modifiés par un outil, et ce qui les relit

| Fichier | Écrit par | Relu par |
|---|---|---|
| `js/shared/ui/voice-clips.js` | `bun run voix` puis oxfmt (D23) | `bun run lint` (oxlint et `oxfmt --check`), `bun run typecheck`, `test/slices.test.js` (manifeste), `test/modules.test.js` (vrais modules), `test/voix-clips.test.js`, `bun run sync` (le met dans `FILES`) |
| `sw.js` | `bun run sync` (D24) | `test/update.test.js` (expressions existantes et ajouts de 2.3) ; ignoré par oxfmt (`.oxfmtrc.json`) |
| `voix/*.mp3` | `bun run voix` | `test/voix-clips.test.js` (noms, poids, orphelins, fraîcheur) |
| `voix/voix.json` | Amrou (choix 1.7), à la main | `test/voix-clips.test.js` (ligne 13), `bun run voix` |
| `package.json` | à la main (1.5) | `bun run check` (étape selftests) |

## Tâches

### Phase 1 : l'outil et l'essai d'écoute (PR 1, livrée par `bun run release patch "outil de génération des voix"`)

- [x] 1.1 `docs/adr/0007-voix-enregistree.md` (statut « Proposée ») : contexte (Web Speech robotique, D2), décision (D1, D3, D9, D11, D13), options écartées (choix de la voix de l'appareil, synthèse dans le navigateur, Opus, Web Audio pour la voix), conséquences (garde, clé sur le poste d'Amrou, poids du dépôt), conditions des deux services (D17, D18). Ligne ajoutée à `docs/adr/README.md`.
- [x] 1.2 Selftest d'abord : `test/tools/voix.js --selftest` (racine temporaire, `essaiDir` dans cette racine, faux `fetch`, `sleep` noté, oxfmt du vrai dépôt avec copie de `.oxfmtrc.json`, selon la spec) avec des cas qui échouent tant que le script n'existe pas : nombres d'appels N + 1, 0, 1, N (lignes 3 à 6), chaque ligne de la table C, extraction R1 à R5 sur une source d'exemple écrite dans le selftest (chaînes, gabarit sans `${}`, gabarit avec `${}` ignoré, `data-say` avec `&quot;`, marqueur `// voix: phrases` sur un tableau et un objet), rejet des chiffres, empreinte stable pour un même texte et différente si `voix.json` change.
- [x] 1.3 `test/tools/voix-phrases.js` (CommonJS) : `async extractPhrases(root) → [{ text, key, file, line }]` (acorn, `ecmaVersion: 'latest'`, `sourceType: 'module'`), `clipHash(config, key)` selon D9 (le selftest vérifie l'exemple `3b8aa8075516`) ; `toSpoken` chargé selon D25, par le chemin relatif au script (`path.join(__dirname, '..', '..', 'js', 'shared', 'lib', 'spoken.js')`), jamais par `root` ; lancé par `node`.
- [x] 1.4 `test/tools/voix.js` : `main({ root, env, fetch, sleep, argv, essaiDir })` exporté (politiques « Messages du script », « Écritures du script » et « Lecture de `voice-clips.js` » : acorn, jamais `import()` ; une phrase par clé distincte), `--root`, chaque ligne de la table C de la spec (états d'entrée, messages, codes), texte envoyé selon la ligne 6b, silence demandé seulement si `VOICE_UNLOCK` est vide ; services complets et à moitié posés (lignes 1 et 2), `--essai` (tables E et V, `path.join(os.tmpdir(), 'voix-essai')`, `ecoute.html`), appels Azure (table A) et Google (table G) par `fetch`, rythme Azure 3,4 s, 3 tentatives et comportement 400 (ligne 7), ligne de succès exacte (ligne 3), sorties 0, 1, 2, contrôle des octets MP3 et de la taille, écriture de `voice-clips.js` suivie d'oxfmt (D23). Le selftest appelle `main` avec un `fetch` injecté qui compte ses appels et rend 200, 400, 401, 429 selon le cas, et un `sleep` injecté qui note les pauses sans attendre ; il ne remplace jamais `globalThis.fetch`.
- [x] 1.5 `package.json` : `"voix": "node test/tools/voix.js"` ; `node test/tools/voix.js --selftest` ajouté à la fin de `selftest`.
- [x] 1.6 `bun run check` vert ; PR 1.
- [x] 1.7 👤 S2 : Amrou a écouté les essais Azure dans cliamp et choisi `fr-FR-EloiseNeural`. Le choix est inscrit au journal.

### Phase 2 : le lecteur et le hors ligne, sans clip (PR 2, `bun run release patch "lecteur de clips de voix"`)

- [x] 2.1 Tests d'abord : `test/tools/fake-voice.js` (sur le modèle de `test/tools/fake-audio.js`) : faux `Audio` (`canPlayType`, `play()` qui rend une promesse réglable, `pause()`, `playbackRate`, `preservesPitch`, événements `playing`, `ended`, `error` déclenchés par le test), faux `fetch` de `voix/*.mp3` (réponse, échec, lenteur), faux `caches` (`open`, `match`, `put` qui peut lever `QuotaExceededError`, `keys`, `delete`), faux `URL.createObjectURL` et `revokeObjectURL`.
- [x] 2.2 `test/voix-lecteur.test.js` : charge le jeu (page de `test/tools/page.js`) ; d'abord **sans** clips : aucun `Audio` créé, aucun `fetch`, aucun accès à `caches`, aucune erreur jsdom (lecteur inerte) ; puis installe `fake-voice.js` et injecte 3 clips et un `VOICE_UNLOCK` de test par `ev('setVoiceClips({…}, "data:audio/mpeg;base64,AAAA")')`, et prouve les lignes 14 à 22, 25, 26 et 28 de la spec. Doit échouer avant 2.4.
- [x] 2.3 Tests du service worker dans `test/update.test.js` (ajouts seulement, aucun test existant modifié) : le texte de `sw.js` contient la règle `voix/` cache d'abord sur `lagon-voix` (ligne 23) et `activate` garde `lagon-voix` (ligne 24) ; `bun run sync` réécrit ces deux morceaux à l'identique.
- [x] 2.4 `js/shared/ui/voice-clips.js` : `export const VOICE_CLIPS = {};`, `export const VOICE_SERVICE = '';`, `export const VOICE_UNLOCK = '';` (forme oxfmt), déclaré dans la slice `shared-ui` de `js/slices.cjs` (avant `voice.js`) ; `js/shared/ui/index.js` réexporte `VOICE_SERVICE` et `voiceOfflineState` (contrat « Réexports ») ; puis `bun run sync`. `test/voix-clips.test.js` est écrit **en entier** dès cette phase (lignes 10 à 13) : sans `voix/voix.json`, il ne vérifie que la forme vide (ligne 10) ; ses vérifications complètes sont prouvées sur une racine temporaire d'exemple (fichiers `js/`, `voix.json`, clips factices).
- [x] 2.5 `js/shared/ui/voice.js` : règle d'inertie (spec, avant la ligne 14) ; dans `playItem`, choix clip ou Web Speech (lignes 14 à 21) ; un seul `HTMLAudioElement` créé au premier besoin ; déverrouillage par `VOICE_UNLOCK` au premier `pointerdown` (ligne 18) ; `setVoiceClips(table, unlock)` lu par les tests seulement (`// oxlint-disable-next-line no-unused-vars -- lu par les tests`) ; motif `^[0-9a-f]{12}$` vérifié avant `fetch`.
- [x] 2.6 Téléchargement de fond (ligne 25) et nettoyage de `lagon-voix`, dans `voice.js` ; `voiceOfflineState()` exporté par `js/shared/ui/index.js` et `emit('voice:offline', état)` après chaque lot.
- [x] 2.7 `test/tools/sync.js` : les trois insertions idempotentes de D24 (constante, bloc entre marqueurs, filtre d'`activate`), puis `bun run sync` deux fois : le second passage ne change aucun octet (test de 2.3). Les expressions déjà testées par `test/update.test.js:60-69` restent identiques.
- [x] 2.8 `js/features/parents/voice-card.js` (déclaré dans la slice `parents` de `js/slices.cjs`, importé par `js/features/parents/parents.js` comme `storage-alert.js` ; importe `VOICE_SERVICE` et `voiceOfflineState` de `../../shared/ui/index.js`, `on` de `../../shared/lib/index.js`) : écoute `parents:cards` et rend la carte des lignes 27 et 28 d'après `voiceOfflineState()` ; ne rend rien tant que `VOICE_SERVICE` est vide.
- [x] 2.9 `bun run typecheck` (tout `js/` en strict : `voice-clips.js`, `voiceOfflineState`, `setVoiceClips` typés selon la spec) puis `bun run check` verts ; PR 2 (zones sensibles : PWA, parents).

### Phase 3 : la belle voix (PR 3, livrée par `bun run release track "une voix plus naturelle"`)

- [x] 3.1 La garde passe en mode complet avec la configuration ; les cas de table vide et de clips absents restent vérifiés dans le banc.
- [x] 3.2 `voix/voix.json` retient Azure `fr-FR-EloiseNeural`, style vide, débit `0%`, format MP3 mono 24 kHz/48 kbit/s. Les trois tables communes ont leurs marqueurs ; l'extraction R1 à R5 couvre les autres littéraux dits.
- [x] 3.3 Les 409 clips distincts et `voice-clips.js` ont été générés par Azure. Taille : 8 312 688 octets, sous le plafond strict de 12 000 000. Le premier essai à `-8%` dépassait l'ancien plafond ; les clips ont été régénérés à `0%`.
- [x] 3.4 `bun run test voix-partout` passe. Un passage direct de la garde a relevé 26 phrases enregistrées sur 173 entendues (15 %) ; les textes variables restent sur Web Speech.
- [x] 3.5 ADR 0007 acceptée avec le service et la voix retenus.
- [x] 3.6 `AGENTS.md`, `conductor/checklist-mini-jeu.md` et cette section du PRD documentent la livraison des clips.
- [x] 3.7 `bun run check` et `bun run verify` passent ; 131 suites et les tests holdout sont verts.
- [ ] 3.8 👤 S6, S7, S8, S10 sur les appareils de la famille, après le merge ordonné par Amrou.

## Preuves

| Ligne du smoke test | Résultat | Niveau | Preuve |
|---|---|---|---|
| S1 | fait (29/11/2026) | test-verified | `bun run voix --selftest` : 122 cas verts, dont la lecture statique d'une table compacte de 369 entrées |
| S2 | fait (29/11/2026) | runtime-verified | Amrou a choisi Eloise après écoute dans cliamp |
| S3 | fait (29/11/2026) | test-verified | `bun run test voix-clips` : 409 phrases et 409 clips valides, chaque écart prouvé sur une racine temporaire |
| S4 | fait (26/11/2026) | test-verified | `bun run test voix-lecteur` : rouge avant le lecteur (`ReferenceError: voiceOfflineState is not defined`), puis 76 vérifications vertes (exit 0) ; depuis la relecture, trois suites (`voix-lecteur`, `voix-lecteur-repli`, `voix-lecteur-cache`) : 34, 22 et 22 vérifications, les mêmes 76 et une vérification « aucune erreur » par suite |
| S5 | fait (26/11/2026) | test-verified | `bun run test update` : 8 vérifications rouges avant `sync.js`, puis 37 vertes (exit 0) ; le texte de `sw.js` et son comportement dans un bac à sable (cache d'abord, `activate` garde `lagon-voix`). Depuis la relecture, ces vérifications vivent dans `test/tools/sw-voice-checks.js`, appelé par `test/update.test.js` (toujours 37) |
| S6 à S8, S10 | à faire | runtime-verified | essai réel sur les appareils de la famille, par Amrou |
| S9 | fait (29/11/2026) | test-verified | un passage direct a relevé 26/173 phrases entendues avec un clip (15 %) ; les quatre fragments de `bun run test voix-partout` passent |

## Journal de décisions

| # | Décision | Décidé par | Pourquoi | Preuve | Résultat |
|---|---|---|---|---|---|
| 1 | Trois PR, `VOICE_CLIPS` vide jusqu'à la phase 3 | spec | rien de visible à moitié | spec D12b | remplacée par 2 |
| 2 | Une seule PR pour toute la track, `bun run release track` une seule fois, à la fin | Amrou (consigne du lancement du 26/11/2026) | une PR par track | consigne du workflow | gardée ; la PR reste en brouillon tant que la phase 3 n'est pas faite |
| 3 | Le selftest vit dans `test/tools/voix-selftest.js`, chargé par `voix.js --selftest` | agent | `voix.js` reste lisible ; la garde réutilise le faux service | `bun run voix --selftest` | à juger à la revue |
| 4 | `main` accepte deux paramètres de plus, facultatifs : `log` (sortie capturée) et `oxfmt` (chemin de l'outil) | agent | le selftest vérifie les messages exacts et la ligne « oxfmt en échec » de la table C sans toucher à la console ni au vrai oxfmt | selftest, cas « oxfmt en échec » | à juger à la revue |
| 5 | `VOICE_UNLOCK` long : oxfmt met la valeur à la ligne suivante (`export const VOICE_UNLOCK =` puis la chaîne) | outil | la largeur de 120 ; l'exemple de la spec était abrégé | selftest, « texte exact du fichier généré » | sans effet : la table est lue par acorn |
| 6 | Sans aucune phrase fixe, le silence n'est pas demandé et `VOICE_UNLOCK` reste vide | agent | la garde exige que `VOICE_UNLOCK` et `VOICE_CLIPS` soient vides ensemble (ligne 12) | `clipsSource`, `generate` | à juger à la revue |
| 7 | Un silence refusé ou de plus de 8 000 caractères compte comme une phrase refusée (sortie 1, table non réécrite) | agent | la garde échouerait sinon sur la table écrite | `generate` | à juger à la revue |
| 8 | À l'essai, un service dont aucune variable n'est posée est ignoré sans message ; l'avertissement « ignoré » ne vaut que pour un service à moitié posé | agent | lecture de la ligne 2 de la spec | selftest, cas de l'essai | à juger à la revue |
| 9 | Le script n'affiche jamais la clé, pas même ses 4 derniers caractères | agent | plus prudent que la spec (« n'affiche que les 4 derniers ») | selftest, « la clé ne paraît jamais dans la sortie » | à juger à la revue |
| 10 | L'élément audio qui sert à demander `canPlayType` devient l'unique élément de la voix | agent | la spec veut un seul élément, et il en faut un pour poser la question | `test/voix-lecteur.test.js`, ligne 18 | à juger à la revue |
| 11 | Le lecteur est aussi inerte sans `fetch` | agent | le clip se charge par `fetch` : le jeu doit marcher partout | `canPlayClips` | à juger à la revue |
| 12 | Arrêt d'un clip : `pause()`, `removeAttribute('src')`, `load()` | agent | vider `src` par `''` ferait charger l'adresse de la page et lèverait une erreur sur Safari | `test/voix-lecteur.test.js`, ligne 20 | à vérifier en S6 |
| 13 | Un `play()` rejeté parce qu'un `play()` plus récent a changé la source n'est pas un refus | agent | le silence de déverrouillage est remplacé par le premier clip dans le même geste : sans cela le lecteur se couperait à tort | `onClipGesture` | à vérifier en S6 |
| 14 | Les trois marqueurs `// voix: phrases` (`WRONG_HINTS`, `HINT_CHEERS`, `PROGRESS_CHEERS`) sont posés dès maintenant | agent | ce sont des commentaires, sans effet tant que `voix/voix.json` n'existe pas ; l'extraction du dépôt donne déjà le vrai compte (225 phrases, 9 780 caractères) | `extractPhrases` sur le dépôt | le reste de 3.2 attend le choix de la voix |
| 15 | `AGENTS.md` n'est pas modifié dans cette livraison | agent | la règle « une phrase fixe ajoutée livre son clip » ne vaut qu'une fois les clips générés (3.6) | plan 3.6 | à faire en phase 3 |
| 16 | `js/shared/ui/voice.js` est découpé : `voice-choice.js` (choix de la voix de l'appareil, fonction pure), `voice-player.js` (lecteur de clips), `voice-cache.js` (téléchargement de fond, `voiceOfflineState`, le type `VoiceOfflineState`) ; `voice.js` garde la file de parole et Web Speech, et réexporte `voiceOfflineState` | agent (relecture du 26/11/2026) | la CI refuse un fichier de plus de 300 lignes et une fonction de plus de 50 ; `speechSynthesis` reste dans `voice.js` seul (garde de voix-partout) ; le lecteur reçoit Web Speech en paramètre, sans cycle d'import | `new-violations` complexité : 23 ajoutées, puis 0 ; `bun run test voix slices modules` | écart avec la spec (elle nomme `voice.js` pour le lecteur et le type) : à juger à la revue |
| 17 | Les outils sont découpés : `voix-service.js` (requêtes et reprises), `voix-essai.js` (essai d'écoute), `voix-garde.js` (`auditClips`), `voix-banc.js` et `voix-selftest-generation.js`, `-service.js`, `-essai.js` (banc et cas du selftest) | agent (relecture) | mêmes seuils ; aucun cas retiré | `bun run voix --selftest` : 119 cas avant et après | gardée |
| 18 | Les identifiants factices du selftest s'appellent `cle-factice` et `jeton-factice`, écrits une seule fois (`FAKE_KEY`, `FAKE_TOKEN` dans `voix-banc.js`) | agent (relecture) | gitleaks prenait `jeton-secret-5678` pour une clé ; renommer plutôt que déclarer une exception dans `.gitleaksignore` | `new-violations` secrets : 2 ajoutées, puis 0 | gardée |
| 19 | Les tests du lecteur sont trois suites sur un banc commun (`test/tools/voice-bench.js`) ; la règle des voix du service worker est vérifiée par `test/tools/sw-voice-checks.js`, dans le processus de `test/update.test.js` | agent (relecture) | mêmes seuils ; une suite à part réécrirait `sw.js` en même temps que `update` (deux suites en parallèle) | 78 et 37 vérifications ; une faute glissée dans le lecteur fait encore échouer les suites | écart avec le plan 2.3 (« dans `test/update.test.js` ») : le fichier appelle le module |
| 20 | Azure `fr-FR-EloiseNeural`, débit `0%`, budget de clips à 12 Mo | Amrou (voix et hausse du budget), agent (débit) | Eloise est le choix d'Amrou ; `0%` garde le débit naturel ; la marge couvre les phrases fixes extraites de tables indirectes | écoute cliamp ; génération Azure ; garde à 8 312 688 octets | retenue |
| 21 | Au-delà de 250 clips, `VOICE_CLIPS` est une chaîne JSON statique passée à `JSON.parse` et lue par acorn dans la garde | agent | une propriété par ligne faisait dépasser la limite de 300 lignes ; pas d'import ni d'exécution de source générée | 122 cas de selftest ; table générée sur 10 lignes ; CI « violations ajoutées » verte | retenue |

## Écarts et non vérifié

- **Écart (26/11/2026) : une PR au lieu de trois.** Consigne d'Amrou pour ce lancement. Les livraisons `release patch` des phases 1 et 2 n'ont pas lieu ; `release track` attend la fin de la phase 3.
- **Relecture du 26/11/2026, points qui restent ouverts :** (1) la track n'est pas terminée, la phase 3 attend la clé et le choix de la voix ; (2) la livraison (`bun run release track`, section du PRD, ADR 0007 « Acceptée », `AGENTS.md`, checklist) se fait à la fin de la phase 3, pas avant : la version 67 dans `version.js` est celle de voix-partout ; (4) la PR est empilée sur voix-partout (PR 109), qui doit être mergée d'abord. La PR reste en brouillon.
- **En attente d'Amrou :** S6 à S8 et S10 sur les appareils de la famille ; la PR reste en brouillon jusque-là.
- Non vérifié : tout ce qui touche un vrai navigateur (S6 à S8, S10). Le lecteur n'est prouvé que dans jsdom avec un faux `Audio`.
- Non vérifié : que les voix Chirp 3 HD de Google acceptent le SSML du silence (`<break time="200ms"/>`) ; si Google le refuse, `bun run voix` sort avec 1 et le dit (décision 7).

- Non vérifié par la rédaction : qu'iOS laisse rejouer le même élément audio sans nouveau geste après le déverrouillage (savoir de la communauté, pas de page officielle) : couvert par S6 et par le repli de la ligne 17.
- Non vérifié : que l'élément audio s'entende quand l'interrupteur de sonnerie est sur silence (rapporté dans le bug WebKit 237322, pas écrit par Apple) : S6.
- Non vérifié : la qualification de Chirp 3 HD au regard de la section 20(d) des conditions Google : S2 et D18.

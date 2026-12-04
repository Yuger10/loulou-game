# cothon dans ce projet

Version : 0.19.0
Appliqué le : 2026-11-26
Profil : petit projet, script, jeu HTML (playbook 9) ; étapes 3 à 5 hors profil (ADR 0006)
Étapes installées : 0, 1, 2
Étapes écartées : 3, 4, 5
Presets cothon (ADR 0011 de cothon) : déclarés dans `.cothon/presets.lock` (oxlint `base`, TypeScript `strict`, oxfmt `base`, lefthook `base`), posés par `scripts/presets.sh` de cothon, plus `oxlint/qualite` (passe séparée) et les scripts `bin/new-violations`, `bin/quality-check`, `bin/prove-identity`, `bin/ci` ; `.cothon/bin/gitleaks.pin` copié de `scripts/gitleaks.pin` de cothon (gitleaks 8.30.1, lu par `quality-check.sh secrets`) ; écarts du projet dans `.oxlintrc.json`, `tsconfig.json` et `.cothon/local/` (détail : `SPEED.md`, section « Presets cothon »).
Commande check : bun run verify
Commande build : aucune
Sortie du build : aucune (PWA servie telle quelle, sans build)
Budget du build : aucun (sans build)
Lighthouse CI : non
A11y statique : non
Barrière qualité : complexite, env, secrets
Budget CI : 400 min
Mode CI : local
Holdout : oui
Méthode de fusion : squash

`Version` = la dernière version de cothon dont toutes les actions du `CHANGELOG.md` sont faites ou en exception. Retour d'expérience envoyé à la session qui maintient cothon le 2026-11-22.

## Actions faites

- `0.1.0-1` : installation selon le playbook, phases 0 à 2 (audit, bun, oxlint, oxfmt, hooks, `AGENTS.md`, CI obligatoire, holdout, garde des zones sensibles). Détail : `docs/factory/AUDIT.md`, `SPEED.md`, ADR 0003 à 0006.
- `0.2.0-1` : section « Ressources protégées » dans `AGENTS.md`, hook `PreToolUse` `.claude/hooks/guard-resources.js` (sortie 2, `--selftest` de 25 cas, testé en conditions réelles ; lecture façon shell depuis la première correction de faux positifs).
- `0.2.0-2` : gabarits `spec.md` et `plan.md` dans `conductor/templates/`, cités par `conductor/workflow.md` (Conductor reste la seule convention de spec).
- `0.2.0-3` : contrat de sortie `0/1/2` sur `check` et `verify` (`test/tools/check.js` lance toutes les étapes et combine ; bloqué l'emporte sur échec) ; `--selftest` sur `check.js`, `run.js`, `sensitive.js` et la garde des ressources, lancés par `bun run selftest` dans `check`.
- `0.3.0-1` : ce fichier.
- `0.3.0-2` : étiquette `agent` posée sur les PR d'agent (#45 à #66), convention `agent-generated: true` et titres `fix:` dans `AGENTS.md`. Le marqueur est dans le gabarit de PR depuis la PR #68.
- `0.3.0-4` : bloc calculé par `measuring-the-factory` en tête de `docs/factory/METRICS.md`.
- `0.18.0-9` : cothon migrate
- `0.19.0-1` : cothon migrate
- `0.19.0-2` : cothon migrate
- `0.19.0-5` : cothon migrate
- `0.19.0-6` : cothon migrate
- `0.19.0-7` : cothon migrate
- `0.19.0-8` : cothon migrate
- `0.19.0-9` : cothon migrate
- `0.19.0-10` : cothon migrate
- `0.19.0-11` : cothon migrate
- `0.19.0-12` : cothon migrate
- `0.19.0-13` : cothon migrate
- `0.19.0-14` : cothon migrate
- `0.19.0-15` : cothon migrate
- `0.19.0-17` : cothon migrate
- `0.19.0-18` : cothon migrate
- `0.19.0-19` : cothon migrate
- `0.19.0-21` : cothon migrate
- `0.19.0-22` : cothon migrate
- `0.19.0-23` : cothon migrate
- `0.19.0-25` : cothon migrate
- `0.19.0-26` : cothon migrate
- `0.19.0-27` : cothon migrate
- `0.19.0-28` : cothon migrate
- `0.19.0-29` : cothon migrate
- `0.19.0-30` : cothon migrate
- `0.19.0-31` : cothon migrate
- `0.19.0-20` : cothon migrate

## Actions 0.4.0 faites

- `0.4.0-1` : `check-docs.sh` recopié (depuis dans `.cothon/bin/`) (sortie 0/1/2, `--selftest`, noms accentués).
- `0.4.0-2` : déjà fait avant la 0.4.0 (`"prepare": "lefthook install"`, hook de l'agent sur `Edit|MultiEdit|Write`). Raison : sous bun, on ne compte pas sur le postinstall de lefthook (lefthook 2.2.2 en a un et figure dans la liste de confiance par défaut de bun, mais aucun hook n'était posé) ; `prepare` le garantit, et `.git/hooks/pre-commit` existe bien (vérifié).
- `0.4.0-3` : `bunfig.toml` avec `minimumReleaseAge = "3d"` ; actions GitHub déjà épinglées par SHA.
- `0.4.0-4` : `.claude/`, `.mcp.json`, `.vscode/` (et `bunfig.toml`, `test/tools/sensitive.js`) dans les zones sensibles du garde, de `AGENTS.md` et de `CODEOWNERS` (PR #68, approuvée par Amrou).
- `0.4.0-5` : cible d'exécution dans `AUDIT.md` (1 bis : « marcher partout »), tableau « règle, cas, décision, raison » dans `SPEED.md`.
- `0.4.0-6` : gabarits `conductor/templates/` en 0.4.0 ; en-tête YAML posé sur la seule spec en cours (`typescript-checkjs`). Les tracks de la saison 3, pas commencées, le recevront à leur démarrage.
- `0.4.0-7` : déjà fait (`bun run release patch|track`, ADR 0005).

## Actions 0.5.0 à 0.7.1

Faites :
- `0.5.0-1` : `.cothon/` dans `.gitignore`. Les hooks `PreCompact` et `SessionStart` du plugin (passation avant `/compact`) agissent à partir de la session qui suit le rechargement de cothon.
- `0.6.0-2` : section « Vérification » dans les 6 ADR. Deux décisions sans check, dites telles quelles : « jamais `any` » (ADR 0003, relecture) et « lancer `release` à chaque livraison » (ADR 0005, risque déjà noté).
- `0.7.0-1` : étapes au format strict ci-dessus (`Étapes installées`, `Étapes écartées`).
- `0.7.1` : rien à faire dans le projet (tableau de bord et hooks de passation, côté cothon).

- `0.6.1-1` : « Require branches to be up to date before merging » activé sur `main` par Amrou (la protection de `main` est une ressource protégée), vérifié : `strict: true`, `ci-ok` toujours obligatoire. Une PR en retard sur `main` se met à jour avant le merge par `gh pr update-branch N` (un commit de fusion, sans push forcé), puis attend son `ci-ok`.

Autres vérifications faites à la mise à jour : `check-docs.sh` identique à celui de cothon 0.7.0 et son `--selftest` ajouté à `bun run selftest` ; gabarits `spec.md` et `plan.md` identiques (à notre en-tête près) ; commande des métriques corrigée (elle pointait vers le cache de cothon 0.3.0) et bloc recalculé.

## Actions 0.8.0 à 0.9.3

Faites :
- `0.8.1-1` : `check-docs.sh` remplacé par la version de cothon 0.8.1 (ADR `ADR-NNN-titre.md` acceptés, liens des blocs de code ignorés) ; `--selftest` et `bun run docs` passent. Aucune exception à retirer : ce projet n'en avait pas sur ces deux points.
- `0.8.3-1` : champ `epic` dans le `metadata.json` des 14 tracks ouverts : « Saison 3 » (ouverture et 5 îles), « Voix » (voix-partout, voix-naturelle), « Mieux apprendre » (aller-plus-loin, erreurs-expliquees, revision-espacee, bilan-parents), « Squishies » (squishy-boites), « Factory » (typescript-checkjs).
- `0.8.0`, `0.8.2`, `0.9.0` à `0.9.3` : rien à faire dans le projet (tableau de bord, côté cothon).

## Actions 0.10.0 et 0.11.0

- `0.10.0-1` : déjà en place, `packageManager` épinglé (`bun@1.4.5`) et `AGENTS.md` interdit npm, yarn et pnpm. Le projet garde bun : budgets tenus (`SPEED.md`).
- `0.10.0-2` : sans objet, le projet n'est pas sous pnpm.
- `0.10.0-3` : `SPEED.md` nomme l'adaptateur déclaré par rôle.
- `0.11.0-1` : `.gitignore` n'ignore plus que `.cothon/handoff.md`.
- `0.11.0-2` : presets déclarés et posés, configs qui les étendent ; preuve d'identité dans `SPEED.md`.

## Actions 0.12.0 et 0.12.1

- `0.12.0-1` : `preset bin/new-violations` ; le job `violations ajoutées` de la CI est dans une PR à part (zone protégée `.github/`, `LEARNINGS.md`), qui attend l'étiquette `human:approved`.
- `0.12.0-2` : contrôles qualité décidés famille par famille dans `SPEED.md` (« Contrôles qualité ») ; `preset bin/quality-check`, `preset oxlint/qualite`, `knip.json`, `.cothon/quality.conf`.
- `0.12.0-3` : sondes dans `.cothon/probes/`, `.cothon/trial.check` ; pas de `.cothon/trial.links` (rien de généré).
- `0.12.1-1` : sans objet, `bin/quality-check` posé directement en 0.12.1.
- `0.12.1-2` : preset `lefthook/base` reposé (`--no-error-on-unmatched-pattern` sur le lint).

## Actions 0.13.0 et 0.13.1

- `0.13.0-1` : `preset bin/ci` posé et lignes `Commande check` à `Barrière qualité` ci-dessus. Le workflow reste `.github/workflows/ci.yml` (exception ci-dessous) : son job `violations ajoutées` appelle `.cothon/bin/ci.sh quality` dans une PR à part (zone protégée `.github/`), qui attend l'étiquette `human:approved`.
- `0.13.0-2` : presets reposés (`presets.sh apply .`), `quality-check.sh rapport` relancé : `sql` sans objet (pas de base), `env` en barrière avec les règles E4 à E9 (0 constat), `secrets` en barrière (gitleaks 8.30.1, 0 constat). Décisions dans `SPEED.md` (« Contrôles qualité »).
- `0.13.0-3` : sans objet, pas de JSX (exception ci-dessous).
- `0.13.1-1` : `presets.sh apply .` : `new-violations.sh` corrigé (la mesure d'un message ne compte plus dans la clé, raccourcir un fichier trop long n'est plus un ajout). Preuve d'identité : `adopt-preset.sh --migrate`, identique.

## Actions 0.16.0 à 0.18.0

- `0.16.0-2` : preset `bin/ci` reposé ; le job `zones sensibles` de `ci.yml` (relancé sur `labeled`/`unlabeled`, attendu par `ci-ok`) appelle `ci.sh review-guard`.
- `0.18.0-2` : `AGENTS.md` interdit de modifier `.codex/` et `.agents/`.
- `0.18.0-3` : `check-docs.sh` actualisé ; il passe (un seul `AGENTS.md`, `CLAUDE.md` = `@AGENTS.md`, pas d'`AGENTS.override.md`).
- `0.18.0-5` : sans objet, ni `make fleet` ni `make board` dans ce fichier, pas de `.github/workflows/cothon.yml`.
- `0.18.0-6` : `.codex/**` et `.agents/**` dans les zones sensibles d'`AGENTS.md`, `CODEOWNERS` et `test/tools/sensitive.js` (job `zones sensibles`).
- `0.18.0-8` : ligne d'interdit du principe 8 dans `AGENTS.md`.
- `0.18.0-10` : `.github/pull_request_template.md` repris du gabarit (consignes du projet en commentaire sous « Preuves », marqueur `agent-generated: true` gardé) ; ligne de PR d'`AGENTS.md` remplacée.
- `0.18.0-11` : réglage `delete_branch_on_merge` activé sur GitHub le 2026-12-01 (relu : `true`) ; branches distantes déjà fusionnées laissées en place.

## Actions 0.19.0

- `0.19.0-16` : seule citation d'un checkout de cothon, la commande des métriques de `docs/factory/METRICS.md`, passée à `<checkout>/plugin/skills/measuring-the-factory/…`.
- `0.19.0-24` : déjà fait, `package.json` appelle `bash .cothon/bin/check-docs.sh` (scripts `docs` et `selftest`) et aucune ancienne copie ne reste. Son `--selftest` quitte `bun run selftest` : depuis `0.19.0-14`, il demande un checkout de cothon et sort 2 ailleurs.

- `0.19.0-3` : clé dédiée `~/.ssh/cothon_sign` du Mac (`git config user.signingkey` du clone) et sa ligne dans `.cothon/allowed_signers` ; `AmrouOUNI` et `Yuger10` (propriétaire du dépôt, `CODEOWNERS`) dans `.cothon/approvers` ; `.cothon/sensitive-paths` repris des zones de `test/tools/sensitive.js` et `CODEOWNERS` ; presets `bin/attest`, `bin/ship`, `bin/proof`, `bin/approval`, `bin/ci-budget` et `bin/forge` (oubliés par `0.19.0-2`, cothon#181) ; script `ci:budget` ; lignes `Budget CI` à `Méthode de fusion` ci-dessus, avec `Holdout : oui` (tests holdout de `test/holdout/`) ; label `ci:full` créé et `ci-budget.sh --apply` lancé le 2026-12-04 (261 min sur 400, 65 % ; variable `COTHON_CI_MODE=full` posée, imposée par le holdout).
- `0.19.0-4` : `.github/workflows/cothon.yml` repris du gabarit (job `proof` tel quel) ; le job `check` y est découpé en `check-lint`, `check-tests`, `check-zones` et `check-violations`, les jobs parallèles de l'ancien `ci.yml`, supprimé, et sa condition `if:`. Fin de l'exception `0.13.0-1` : plus de `ci-ok`, le check requis de `main` est retiré (la fusion passe par `ship.sh`, playbook 5.1).

## Exceptions

| Action | Raison |
|---|---|
| `0.3.0-3` | Pas de script d'orchestration : pas de pipeline automatique dans ce projet (ADR 0006) |
| `0.6.0-1` | L'architecture est déjà décidée et vérifiée : feature slices et modules ES natifs (ADR 0001 et 0002), garde `test/slices.test.js`, `import/no-cycle`. Pas de besoin d'architecture ouvert ; un nouveau besoin passera par une RFC (skill `proposing-architecture`). Décision d'Amrou, 2026-11-22 |
| `0.13.0-3` | Pas de JSX : le jeu écrit son HTML dans des gabarits de chaînes (`js/`), le preset `oxlint/a11y` n'a rien à analyser |
| `0.15.0-1` | Suivi central seul (`cothon board`, `cothon status`) : pas de statut local ni de cible `status` |
| `0.16.0-1` | Pas d'exemples d'architecture dans le projet : pas de `bin/examples-index` |
| `0.17.0-1` | `bin/work-status` non installé ; les specs suivent Conductor, qui garde sa convention : pas de `bin/cothon-tracks` |
| `0.17.0-2` | Le pass (section 6.4) n'est pas activé : pas de runner à adapter |
| `0.18.0-1` | Projet sous Claude Code seulement, pas de Codex : pas de rôles Codex à poser |
| `0.18.0-4`, `.claude/hooks/lint-edited-file.sh` | Hook local gardé : après oxlint, il lance le typecheck du projet (`tsc -p .`, TypeScript 7, ADR 0003, environ 0,1 s), que le hook de cothon n'a pas. À reprendre quand `lint-files.sh` accueillera un ajout local |
| `.claude/settings.json` (hook de lint) | Pointe toujours vers `.claude/hooks/lint-edited-file.sh`, le hook local gardé ci-dessus ; à repointer vers `.cothon/hooks/` quand l'ajout `tsc` sera reporté dans `.cothon/hooks/lint-files.sh` |
| `0.18.0-7` | Projet sous Claude Code seulement : le plugin apporte les rôles de revue |

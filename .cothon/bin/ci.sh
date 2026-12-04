#!/usr/bin/env bash
# CI exigée dès l'init (playbook 4.1) : les étapes que le workflow de CI d'un projet lance.
# Port ci (ADR 0024, contrat : docs/reference/port-ci.md) : ce qui vient du runner de CI (la PR en cours)
# est lu par l'adaptateur déclaré par « CI : <nom> » dans docs/factory/COTHON.md, dans adapters/ci/<nom>/,
# à côté du script (copie de presets.sh) ou dans le paquet de cothon, dont adapters/ci/default nomme le défaut.
# Distribué aux projets par « preset bin/ci » (.cothon/bin/ci.sh). Tout vient de docs/factory/COTHON.md, déclaré à l'init :
#   Commande check : <commande>                  obligatoire
#   Commande build : <commande> | aucune         (B6)
#   Sortie du build : <dossier>                  si build
#   Budget du build : <n> Ko                     si build ; mesuré par du -sk, agnostique
#   Lighthouse CI : oui | non                    oui : lighthouserc.* du projet, @lhci/cli en devDependency épinglée
#   Barrière qualité : <familles> | aucune       familles de quality-check.sh dont seuls les ajouts bloquent
#   CI : <adaptateur>                            facultatif ; sans ligne, l'adaptateur par défaut
# Fichier des déclarations : docs/factory/COTHON.md, ou le chemin de la variable COTHON_MD (spec check-local, D17).
# Usage : bash ci.sh install | check | quality | build | lighthouse | review-guard | pr | info | all
#         bash ci.sh sensitive <base> <tête>
#         bash ci.sh --selftest
# pr : la PR de l'exécution en cours, lue par l'adaptateur ({base, head, labels, approved} ou null), pour attest.sh verify --pr.
# info : l'info de l'adaptateur (full_job, sensitive_defaults…), pour ship.sh ; light_job remplacé par « Job léger : <nom> ».
# review-guard : la liste sensible (comme sensitive) sur le diff de la PR, sans approbation visible (approved) : échec.
# sensitive : chemins du diff <base>...<tête> que la liste sensible attrape, un par ligne (spec check-local, D12).
# Sortie : 0 ok, 1 échec de l'étape, 2 bloqué (déclaration absente ou illisible).
set -uo pipefail

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
HERE="$(dirname "$SELF")"
COTHON_MD="${COTHON_MD:-docs/factory/COTHON.md}"

blocked() { printf 'ci : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
say() { printf 'ci : %s\n' "$1"; }
decl() { sed -n "s/^$1[[:space:]]*:[[:space:]]*//p" "$COTHON_MD" 2>/dev/null | head -1 | sed 's/[[:space:]]*$//'; }
need() { local v; v=$(decl "$1"); [[ -n "$v" ]] || blocked "$COTHON_MD : ligne « $1 : … » absente (déclarée à l'init, playbook 4.1)"; printf '%s' "$v"; }

do_install() {
  local pm; pm=$(jq -r '.packageManager // empty' package.json 2>/dev/null); pm="${pm%%@*}"
  case "$pm" in
    pnpm) corepack enable >/dev/null 2>&1; pnpm install --frozen-lockfile ;;
    bun) command -v bun >/dev/null || blocked "bun absent : ajoute oven-sh/setup-bun (épinglé par SHA) avant ce pas"; bun install --frozen-lockfile ;;
    npm) npm ci ;;
    "") [[ -f package.json ]] && blocked "package.json sans packageManager : déclare l'adaptateur (docs/reference/adaptateurs.md)"; say "pas de package.json : rien à installer" ;;
    *) blocked "gestionnaire non pris en charge : $pm" ;;
  esac
}

do_check() { local c; c=$(need "Commande check") || exit 2; say "check : $c"; bash -c "$c"; }

do_quality() {
  local fams f rc=0 qc nv
  fams=$(need "Barrière qualité") || exit 2
  [[ "$fams" == aucune ]] && { say "barrière qualité : aucune famille déclarée"; return 0; }
  qc="$HERE/quality-check.sh"; nv="$HERE/new-violations.sh"
  [[ -f "$qc" && -f "$nv" ]] || blocked "quality-check.sh ou new-violations.sh absent de $HERE (preset bin/quality-check, bin/new-violations)"
  for f in ${fams//,/ }; do
    say "barrière qualité : $f"
    bash "$nv" -- bash "$qc" "$f" || rc=1
  done
  return "$rc"
}

do_build() {
  local c out budget kb
  c=$(need "Commande build") || exit 2; [[ "$c" == aucune ]] && { say "build : aucun déclaré"; return 0; }
  out=$(need "Sortie du build") || exit 2; budget=$(need "Budget du build") || exit 2
  [[ "$budget" =~ ^([0-9]+)[[:space:]]*Ko$ ]] || blocked "Budget du build illisible : « $budget » (attendu : <n> Ko)"
  budget="${BASH_REMATCH[1]}"
  say "build : $c"; bash -c "$c" || return 1
  [[ -d "$out" ]] || blocked "Sortie du build absente après le build : $out"
  kb=$(du -sk "$out" | cut -f1)
  if (( kb > budget )); then say "budget dépassé : $out pèse $kb Ko, budget $budget Ko"; return 1; fi
  say "budget tenu : $out pèse $kb Ko, budget $budget Ko"
}

do_lighthouse() {
  local v; v=$(decl "Lighthouse CI"); [[ "$v" == oui ]] || { say "Lighthouse CI : non déclaré"; return 0; }
  [[ -x node_modules/.bin/lhci ]] || blocked "Lighthouse CI déclaré mais @lhci/cli absent des dépendances de dev"
  node_modules/.bin/lhci autorun
}

# Adaptateur du port ci : son dossier dans CI_ADAPTER. Nom déclaré, sinon celui du paquet (adapters/ci/default),
# sinon, dans une copie de presets.sh, celui que le lock suit (ligne « adapter/ci/<nom> » de .cothon/presets.lock).
load_ci() {
  local name d
  name=$(decl CI)
  [[ -n "$name" ]] || name=$(head -1 "$HERE/../adapters/ci/default" 2>/dev/null)
  [[ -n "$name" ]] || name=$(sed -n 's|^sha256  *[^ ]*  *adapter/ci/\([^ ]*\) *$|\1|p' "$HERE/../presets.lock" 2>/dev/null | head -1)
  [[ -n "$name" ]] || blocked "aucun adaptateur de CI posé à côté de ci.sh : lance presets.sh apply (ligne « CI : <nom> » de $COTHON_MD si le défaut ne convient pas)"
  [[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || blocked "$COTHON_MD : « CI : $name » n'est pas un nom d'adaptateur"
  CI_ADAPTER=""
  for d in "$HERE/adapters/ci/$name" "$HERE/../adapters/ci/$name"; do
    [[ -f "$d/ci.sh" ]] && { CI_ADAPTER=$(cd "$d" && pwd); break; }
  done
  [[ -n "$CI_ADAPTER" ]] || blocked "adaptateur de CI « $name » introuvable (adapters/ci/$name/ci.sh, posé par presets.sh apply)"
}

do_pr() { load_ci; bash "$CI_ADAPTER/ci.sh" pr || blocked "PR illisible par l'adaptateur de CI ($CI_ADAPTER)"; }

# Ligne « Job léger » des déclarations : remplace light_job de l'adaptateur (cothon : pr-checks, critère 22).
do_info() {
  local info light
  load_ci
  info=$(bash "$CI_ADAPTER/ci.sh" info) || blocked "info illisible par l'adaptateur de CI ($CI_ADAPTER)"
  light=$(decl "Job léger")
  [[ -z "$light" ]] && { printf '%s\n' "$info"; return 0; }
  jq -ce --arg l "$light" '.light_job = $l' <<< "$info" || blocked "info illisible par l'adaptateur de CI ($CI_ADAPTER)"
}

# Défauts sensibles du cœur (spec check-local, D12), en pathspec :(glob) : `**/` en tête vaut aussi à la racine.
SENSITIVE_CORE=('.cothon/**' '**/AGENTS.md' 'tests/holdout/**' '.agents/**' '.mcp.json' '.vscode/**' 'tools/factory/review/**' 'docs/factory/COTHON.md')

# Liste sensible = défauts du cœur + sensitive_defaults de l'adaptateur + .cothon/sensitive-paths lu sur <base> :
# une PR ne se retire jamais elle-même de la liste. Rend les chemins touchés (anciens et nouveaux noms).
do_sensitive() {
  (( $# == 2 )) || blocked "usage : ci.sh sensitive <base> <tête>"
  local info p pats=()
  git rev-parse -q --verify "$1^{commit}" >/dev/null || blocked "base $1 absente du dépôt local"
  git rev-parse -q --verify "$2^{commit}" >/dev/null || blocked "tête $2 absente du dépôt local"
  load_ci
  info=$(bash "$CI_ADAPTER/ci.sh" info) || blocked "info illisible par l'adaptateur de CI ($CI_ADAPTER)"
  for p in "${SENSITIVE_CORE[@]}"; do pats+=(":(glob)$p"); done
  while IFS= read -r p; do [[ -n "$p" ]] && pats+=(":(glob)$p"); done < <(jq -r '.sensitive_defaults[]? | strings' <<< "$info")
  while IFS= read -r p; do
    p=$(sed 's/^[[:space:]]*//; s/[[:space:]]*$//' <<< "$p")
    [[ -z "$p" || "$p" == \#* ]] || pats+=(":(glob)$p")
  done < <(git show "$1:.cothon/sensitive-paths" 2>/dev/null)
  git diff --name-only --no-renames "$1...$2" -- "${pats[@]}" || blocked "diff $1...$2 indisponible"
}

# Garde des zones sensibles (spec check-local, critère 12) : la liste de do_sensitive, lue sur la base de la PR,
# appliquée au diff base...tête ; refuse si l'adaptateur de CI ne voit pas l'approbation (champ approved de pr,
# jamais le port approval). Hors PR, ne fait rien.
do_review_guard() {
  local pr base head sens
  load_ci
  pr=$(bash "$CI_ADAPTER/ci.sh" pr) || blocked "PR illisible par l'adaptateur de CI ($CI_ADAPTER)"
  [[ "$pr" == null ]] && return 0
  # Seul un objet passe : jq 1.6 sort 0 sur une entrée vide, la suite ne peut pas reposer sur lui.
  [[ "$pr" == \{* ]] || blocked "réponse de l'adaptateur de CI qui n'est ni null ni un objet ($CI_ADAPTER)"
  base=$(jq -er '.base | strings | select(test("^[a-f0-9]{40}$"))' <<< "$pr") || blocked "base de PR invalide"
  head=$(jq -er '.head | strings | select(test("^[a-f0-9]{40}$"))' <<< "$pr") || blocked "tête de PR invalide"
  sens=$(do_sensitive "$base" "$head") || exit 2
  [[ -z "$sens" ]] && return 0
  jq -e '.approved | type == "boolean"' <<< "$pr" >/dev/null 2>&1 || blocked "réponse de l'adaptateur de CI sans approved booléen"
  if jq -e '.approved' <<< "$pr" >/dev/null; then
    say "zone sensible approuvée : $(tr '\n' ' ' <<< "$sens" | sed 's/ $//')"
  else
    say "zone sensible modifiée : approbation humaine requise : $(tr '\n' ' ' <<< "$sens" | sed 's/ $//')"
    return 1
  fi
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/ci.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' ci >&2; exit 2; }
  exec bash "$st"
fi

cmd="${1:-}"
case "$cmd" in
  install | check | quality | build | lighthouse | review-guard | pr | info | all) (( $# <= 1 )) || blocked "$cmd n'attend pas d'argument" ;;
  sensitive) ;;
  *) blocked "usage : ci.sh install|check|quality|build|lighthouse|review-guard|pr|info|all | sensitive <base> <tête> | --selftest" ;;
esac
command -v jq >/dev/null || blocked "jq absent"
[[ -f "$COTHON_MD" ]] || blocked "$COTHON_MD absent : cothon n'est pas installé dans ce projet"
if [[ "$cmd" == all ]]; then
  rc=0
  for step in install check quality build lighthouse; do
    bash "$SELF" "$step"; r=$?
    (( r == 2 )) && exit 2
    (( r != 0 )) && rc=1
  done
  exit "$rc"
fi
shift
"do_${cmd//-/_}" "$@"

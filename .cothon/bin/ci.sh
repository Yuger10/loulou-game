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
# Usage : bash ci.sh install | check | quality | build | lighthouse | review-guard | all
#         bash ci.sh --selftest
# Sortie : 0 ok, 1 échec de l'étape, 2 bloqué (déclaration absente ou illisible).
set -uo pipefail

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
HERE="$(dirname "$SELF")"
COTHON_MD=docs/factory/COTHON.md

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

# Vise le diff de la PR depuis son ancêtre commun, même si un fichier est supprimé.
do_review_guard() {
  local pr base head rc=0
  load_ci
  pr=$(bash "$CI_ADAPTER/ci.sh" pr) || blocked "PR illisible par l'adaptateur de CI ($CI_ADAPTER)"
  [[ "$pr" == null ]] && return 0
  # Seul un objet passe : jq 1.6 sort 0 sur une entrée vide, la suite ne peut pas reposer sur lui.
  [[ "$pr" == \{* ]] || blocked "réponse de l'adaptateur de CI qui n'est ni null ni un objet ($CI_ADAPTER)"
  base=$(jq -er '.base | strings | select(test("^[a-f0-9]{40}$"))' <<< "$pr") || blocked "base de PR invalide"
  head=$(jq -er '.head | strings | select(test("^[a-f0-9]{40}$"))' <<< "$pr") || blocked "tête de PR invalide"
  git diff --quiet --no-ext-diff --no-renames "$base...$head" -- AGENTS.md ':(glob)**/AGENTS.md' tools/factory/review/ || rc=$?
  case "$rc" in
    0) return 0 ;;
    1) ;;
    *) blocked "diff de PR indisponible" ;;
  esac
  if jq -e 'any(.labels[]?; . == "human:approved")' <<< "$pr" >/dev/null; then
    say "configuration de revue approuvée"
  else
    say "configuration de revue modifiée : approbation humaine requise"
    return 1
  fi
}

selftest() {
  local t ok=0 rc out base head event template
  t=$(mktemp -d "${TMPDIR:-/tmp}/ci-selftest.XXXXXX") || exit 1
  trap 'rm -rf "$t"' RETURN
  mkdir -p "$t/p/docs/factory" "$t/p/src" && cd "$t/p" || exit 1
  fail() { echo "selftest : $1"; ok=1; }
  printf 'Version : 0.13.0\n' > "$COTHON_MD"
  bash "$SELF" check >/dev/null 2>"$t/err"; rc=$?
  (( rc == 2 )) && grep -q 'Commande check' "$t/err" || fail "check sans déclaration : sortie $rc, attendu 2"
  printf 'Commande check : echo check-ok\nCommande build : mkdir -p dist && head -c 3000 /dev/zero > dist/a.js\nSortie du build : dist\nBudget du build : 100 Ko\nBarrière qualité : aucune\nLighthouse CI : non\n' > "$COTHON_MD"
  out=$(bash "$SELF" check 2>&1); rc=$?
  (( rc == 0 )) && grep -q check-ok <<< "$out" || fail "check : sortie $rc ($out)"
  out=$(bash "$SELF" build 2>&1); rc=$?
  (( rc == 0 )) && grep -q 'budget tenu' <<< "$out" || fail "build sous budget : sortie $rc ($out)"
  sed -i.bak 's/^Budget du build : 100 Ko/Budget du build : 1 Ko/' "$COTHON_MD"
  out=$(bash "$SELF" build 2>&1); rc=$?
  (( rc == 1 )) && grep -q 'budget dépassé' <<< "$out" || fail "build au-dessus du budget : sortie $rc, attendu 1 ($out)"
  sed -i.bak 's/^Budget du build : 1 Ko/Budget du build : beaucoup/' "$COTHON_MD"
  bash "$SELF" build >/dev/null 2>&1; rc=$?
  (( rc == 2 )) || fail "budget illisible : sortie $rc, attendu 2"
  out=$(bash "$SELF" quality 2>&1); rc=$?
  (( rc == 0 )) && grep -q 'aucune famille' <<< "$out" || fail "barrière aucune : sortie $rc"
  sed -i.bak 's/^Barrière qualité : aucune/Barrière qualité : env/' "$COTHON_MD"
  bash "$SELF" quality >/dev/null 2>"$t/err"; rc=$?
  if [[ -f "$HERE/quality-check.sh" ]]; then :; else (( rc == 2 )) || fail "barrière sans quality-check.sh : sortie $rc, attendu 2"; fi
  out=$(bash "$SELF" lighthouse 2>&1); rc=$?
  (( rc == 0 )) && grep -q 'non déclaré' <<< "$out" || fail "lighthouse non déclaré : sortie $rc"
  printf '{ "name": "x" }\n' > package.json
  bash "$SELF" install >/dev/null 2>&1; rc=$?
  (( rc == 2 )) || fail "install sans packageManager : sortie $rc, attendu 2"
  git init -q
  git -c user.name=Test -c user.email=test@example.invalid commit -qm base --allow-empty
  base=$(git rev-parse HEAD)
  printf '# règles\n' > AGENTS.md
  git add AGENTS.md
  git -c user.name=Test -c user.email=test@example.invalid commit -qm juge
  head=$(git rev-parse HEAD)
  # Adaptateur factice du port ci, posé à côté d'une copie du script comme le fait presets.sh (dossier et ligne
  # du lock) : il rend la PR écrite dans FAUSSE_PR, ou null ; FAUX_CODE le fait sortir sans rien écrire.
  mkdir -p "$t/c/bin/adapters/ci/factice"
  cp "$SELF" "$t/c/bin/ci.sh"
  printf '#!/usr/bin/env bash\n[[ "$1" == pr ]] || exit 2\n[[ -n "${FAUX_CODE:-}" ]] && exit "$FAUX_CODE"\nif [[ -n "${FAUSSE_PR:-}" ]]; then cat "$FAUSSE_PR"; else echo null; fi\n' \
    > "$t/c/bin/adapters/ci/factice/ci.sh"
  bash "$t/c/bin/ci.sh" review-guard >/dev/null 2>"$t/err"; rc=$?
  (( rc == 2 )) && grep -q 'aucun adaptateur de CI posé' "$t/err" || fail "copie sans lock : sortie $rc, attendu 2"
  printf 'preset bin/ci\nsha256 0 bin/ci\nsha256 0 adapter/ci/factice\n' > "$t/c/presets.lock"
  event="$t/pr.json"
  jq -n --arg base "$base" --arg head "$head" '{base:$base, head:$head, labels:[]}' > "$event"
  bash "$t/c/bin/ci.sh" review-guard >"$t/out"; rc=$?
  (( rc == 0 )) || fail "hors PR, adaptateur du lock : sortie $rc"
  FAUSSE_PR="$event" bash "$t/c/bin/ci.sh" review-guard >"$t/out"; rc=$?
  (( rc == 1 )) && grep -q 'approbation humaine requise' "$t/out" || fail "AGENTS.md doit déclencher la garde"
  for code in 0 1; do
    FAUX_CODE=$code bash "$t/c/bin/ci.sh" review-guard >/dev/null 2>&1; rc=$?
    (( rc == 2 )) || fail "adaptateur muet qui sort $code : sortie $rc, attendu 2"
  done
  jq '.labels = ["human:approved"]' "$event" > "$event.tmp"
  mv "$event.tmp" "$event"
  FAUSSE_PR="$event" bash "$t/c/bin/ci.sh" review-guard >/dev/null || fail "la garde refuse une PR approuvée"
  jq '.base = "pas-un-sha"' "$event" > "$event.tmp"
  FAUSSE_PR="$event.tmp" bash "$t/c/bin/ci.sh" review-guard >/dev/null 2>&1; rc=$?
  (( rc == 2 )) || fail "base de PR invalide : sortie $rc, attendu 2"
  printf 'CI : absent\n' >> "$COTHON_MD"
  bash "$t/c/bin/ci.sh" review-guard >/dev/null 2>"$t/err"; rc=$?
  (( rc == 2 )) && grep -q '« absent » introuvable' "$t/err" || fail "adaptateur déclaré absent : sortie $rc, attendu 2"
  sed -i.bak 's/^CI : absent$/CI : Faux Nom/' "$COTHON_MD"
  bash "$t/c/bin/ci.sh" review-guard >/dev/null 2>"$t/err"; rc=$?
  (( rc == 2 )) && grep -q "n'est pas un nom d'adaptateur" "$t/err" || fail "nom d'adaptateur invalide : sortie $rc, attendu 2"
  # Déclaration retirée après un changement d'adaptateur : le lock désigne l'adaptateur, pas un dossier resté.
  mkdir -p "$t/c/bin/adapters/ci/ancien" && printf '#!/usr/bin/env bash\nexit 2\n' > "$t/c/bin/adapters/ci/ancien/ci.sh"
  sed -i.bak '/^CI : Faux Nom$/d' "$COTHON_MD"
  FAUSSE_PR="$event" bash "$t/c/bin/ci.sh" review-guard >/dev/null || fail "adaptateur du lock ignoré à côté d'un ancien dossier"
  (( ok == 0 )) && echo "selftest : ok"
  return "$ok"
}

cmd="${1:-}"
case "$cmd" in
  --selftest) selftest; exit $? ;;
  install | check | quality | build | lighthouse | review-guard | all) ;;
  *) blocked "usage : ci.sh install|check|quality|build|lighthouse|review-guard|all | --selftest" ;;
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
"do_${cmd//-/_}"

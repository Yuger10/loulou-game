#!/usr/bin/env bash
# Adaptateur GitHub Actions du port ci (contrat : docs/reference/port-ci.md, ADR 0024).
# Lancé par scripts/ci.sh (copié dans .cothon/bin/ci.sh) depuis le dossier du projet, et par cothon fleet. Lecture seule.
# Le workflow que le projet pose, cothon.yml, fait partie de cet adaptateur.
# Usage : bash ci.sh pr        la PR de l'exécution en cours, ou null
#         bash ci.sh info      où vit le workflow du projet, et ce qui y marque une action non épinglée
#         bash ci.sh --selftest
# Sortie : du JSON sur stdout. Code : 0 lu, 2 bloqué (événement de PR illisible, argument refusé).
set -uo pipefail

blocked() { printf 'ci github-actions : BLOQUÉ : %s\n' "$1" >&2; exit 2; }

# Événement fourni par le runner : GITHUB_EVENT_NAME, et GITHUB_EVENT_PATH, le fichier JSON de l'événement.
pr() {
  [[ "${GITHUB_EVENT_NAME:-}" == pull_request ]] || { echo null; return 0; }
  local payload="${GITHUB_EVENT_PATH:-}"
  [[ -r "$payload" ]] || blocked "payload de PR absent"
  jq -ce '.pull_request | {base: .base.sha, head: .head.sha, labels: [.labels[]?.name]}' "$payload" 2>/dev/null \
    || blocked "payload de PR illisible"
}

info() {
  printf '{"adapter":"github-actions","workflow":".github/workflows/cothon.yml","template":"cothon.yml","unpinned":"SHA_A_EPINGLER"}\n'
}

selftest() {
  local self here t ok=0 out
  self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"; here="$(dirname "$self")"
  t=$(mktemp -d "${TMPDIR:-/tmp}/ci-github-actions.XXXXXX") || exit 1
  trap 'rm -rf "$t"' RETURN
  fail() { echo "selftest : $1"; ok=1; }
  out=$(env -u GITHUB_EVENT_NAME bash "$self" pr) && [[ "$out" == null ]] || fail "hors PR : « $out »"
  out=$(GITHUB_EVENT_NAME=push bash "$self" pr) && [[ "$out" == null ]] || fail "push : « $out »"
  out=$(GITHUB_EVENT_NAME=pull_request_target bash "$self" pr) && [[ "$out" == null ]] || fail "pull_request_target : « $out »"
  printf '{"pull_request":{"base":{"sha":"%s"},"head":{"sha":"%s"},"labels":[{"name":"human:approved"},{"name":"a,b"}]}}\n' \
    "$(printf 'a%.0s' {1..40})" "$(printf 'b%.0s' {1..40})" > "$t/event.json"
  out=$(GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$t/event.json" bash "$self" pr) || fail "PR : sortie $?"
  jq -e '(.base | test("^a{40}$")) and (.head | test("^b{40}$")) and .labels == ["human:approved", "a,b"]' <<< "$out" >/dev/null \
    || fail "PR mal lue : « $out »"
  printf '{"pull_request":{"base":{"sha":"x"},"head":{"sha":"y"}}}\n' > "$t/sans-labels.json"
  out=$(GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$t/sans-labels.json" bash "$self" pr) \
    && jq -e '.labels == []' <<< "$out" >/dev/null || fail "PR sans étiquette : « $out »"
  GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$t/absent.json" bash "$self" pr >/dev/null 2>&1
  (( $? == 2 )) || fail "payload absent non bloqué"
  printf 'pas du json\n' > "$t/faux.json"
  GITHUB_EVENT_NAME=pull_request GITHUB_EVENT_PATH="$t/faux.json" bash "$self" pr >/dev/null 2>&1
  (( $? == 2 )) || fail "payload illisible non bloqué"
  out=$(bash "$self" info) && jq -e '.adapter == "github-actions" and (.workflow | length > 0) and (.unpinned | length > 0)' <<< "$out" >/dev/null \
    || fail "info : « $out »"
  # Le workflow de l'adaptateur relance la garde de revue quand une étiquette change, et ses actions sont épinglées.
  out=$(jq -r .template <<< "$(bash "$self" info)")
  [[ -f "$here/$out" ]] || fail "workflow $out absent de l'adaptateur"
  grep -Fq 'bash .cothon/bin/ci.sh review-guard' "$here/$out" && grep -Eq 'types:.*labeled, unlabeled' "$here/$out" \
    || fail "le workflow ne relance pas la garde après changement d'étiquette"
  grep -Eq 'uses:.*SHA_A_EPINGLER' "$here/$out" && fail "action non épinglée dans le workflow"
  bash "$self" inconnu >/dev/null 2>&1; (( $? == 2 )) || fail "opération inconnue non bloquée"
  (( ok == 0 )) && echo "ci github-actions : selftest ok"
  return "$ok"
}

case "${1:-}" in
  --selftest) selftest; exit $? ;;
  pr | info) (( $# == 1 )) || blocked "$1 n'attend pas d'argument" ;;
  *) blocked "usage : ci.sh pr | info | --selftest" ;;
esac
command -v jq >/dev/null || blocked "jq absent"
"$1"

#!/usr/bin/env bash
# Adaptateur GitHub Actions du port ci (contrat : docs/reference/port-ci.md, ADR 0024).
# Lancé par scripts/ci.sh (copié dans .cothon/bin/ci.sh) depuis le dossier du projet, et par cothon fleet. Lecture seule.
# Le workflow que le projet pose, cothon.yml, fait partie de cet adaptateur.
# Usage : bash ci.sh pr        la PR de l'exécution en cours, ou null ; approved : label human:approved posé
#         bash ci.sh info      où vit le workflow du projet, ce qui y marque une action non épinglée, préfixe
#                              de la CI complète et chemins sensibles propres à l'adaptateur
#         bash ci.sh --selftest
# Sortie : du JSON sur stdout. Code : 0 lu, 2 bloqué (événement de PR illisible, argument refusé).
set -uo pipefail

blocked() { printf 'ci github-actions : BLOQUÉ : %s\n' "$1" >&2; exit 2; }

# Événement fourni par le runner : GITHUB_EVENT_NAME, et GITHUB_EVENT_PATH, le fichier JSON de l'événement.
pr() {
  [[ "${GITHUB_EVENT_NAME:-}" == pull_request ]] || { echo null; return 0; }
  local payload="${GITHUB_EVENT_PATH:-}"
  [[ -r "$payload" ]] || blocked "payload de PR absent"
  jq -ce '.pull_request | [.labels[]?.name] as $l | {base: .base.sha, head: .head.sha, labels: $l, approved: any($l[]; . == "human:approved")}' "$payload" 2>/dev/null \
    || blocked "payload de PR illisible"
}

info() {
  # full_job : préfixe des contrôles de la CI complète (matrice « check (…) ») ; light_job : le job de la preuve ;
  # check_app : l'application dont les check runs comptent (jamais un statut de commit) ; sensitive_defaults : chemins
  # sensibles propres à cet adaptateur (spec check-local, D12).
  printf '{"adapter":"github-actions","workflow":".github/workflows/cothon.yml","template":"cothon.yml","unpinned":"SHA_A_EPINGLER",'
  printf '"full_job":"check","light_job":"proof","check_app":"github-actions","sensitive_defaults":[".github/workflows/**"]}\n'
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/ci-github-actions.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' "ci github-actions" >&2; exit 2; }
  exec bash "$st"
fi
case "${1:-}" in
  pr | info) (( $# == 1 )) || blocked "$1 n'attend pas d'argument" ;;
  *) blocked "usage : ci.sh pr | info | --selftest" ;;
esac
command -v jq >/dev/null || blocked "jq absent"
"$1"

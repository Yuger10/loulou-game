#!/usr/bin/env bash
# Adaptateur git-refs du port proof (contrat : docs/reference/port-proof.md ; forme : adaptateurs.md). Lancé par
# scripts/proof.sh depuis le projet. Usage : bash proof.sh put|get|published|list <genre> … | --selftest
set -uo pipefail

blocked() { printf 'proof git-refs : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
# COTHON_PROOF_AUTH : en-tête HTTP des commandes réseau, par GIT_CONFIG_* (index libre suivant), jamais en argument.
auth=${COTHON_PROOF_AUTH:-}; export -n COTHON_PROOF_AUTH 2>/dev/null
net() {
  local i=${GIT_CONFIG_COUNT:-0}
  [[ -n "$auth" ]] || { git "$@"; return; }
  ( export GIT_CONFIG_COUNT=$((i + 1)) "GIT_CONFIG_KEY_$i=http.extraheader" "GIT_CONFIG_VALUE_$i=AUTHORIZATION: $auth"; exec git "$@" )
}
sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi | awk '{print $1}'; }

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/proof-git-refs.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' "proof git-refs" >&2; exit 2; }
  exec bash "$st"
fi
op=${1:-}; kind=${2:-}; args=(); remote=origin; mode=""
(( $# >= 2 )) && shift 2 || blocked "usage : proof.sh <opération> <genre> [arguments]"
while (( $# )); do
  case "$1" in
    --remote) [[ -n "${2:-}" ]] || blocked "--remote attend un nom"; remote=$2; shift 2 ;;
    --no-fetch|--replace) mode=$1; shift ;;
    *) args+=("$1"); shift ;;
  esac
done
[[ "$kind" =~ ^(attest|ship)$ ]] || blocked "genre refusé : '$kind' (attest ou ship)"
[[ "$op" == list || "${args[0]:-}" =~ ^[0-9a-f]{40}$ ]] || blocked "sha complet attendu"
ref="refs/cothon/$kind/${args[0]:-}"
git rev-parse --git-dir >/dev/null 2>&1 || blocked "pas un dépôt git"

# 0 présent, 2 absent ; remote injoignable : sortie 2.
remote_has() {
  local rc; net ls-remote --exit-code "$remote" "$ref" >/dev/null 2>&1; rc=$?
  (( rc == 0 || rc == 2 )) || blocked "$remote injoignable (git ls-remote, sortie $rc)"
  return "$rc"
}

case "$op" in
  put)
    (( ${#args[@]} == 4 )) && [[ -f "${args[1]}" && -f "${args[2]}" && "$mode" != --no-fetch ]] || blocked "usage : put <genre> <sha> <json> <sig> <date> [--replace]"
    blob=$(git hash-object -w "${args[1]}") && sigb=$(git hash-object -w "${args[2]}") || blocked "objets git impossibles à écrire"
    tree=$(printf '100644 blob %s\t%s.json\n100644 blob %s\t%s.json.sig\n' "$blob" "$kind" "$sigb" "$kind" | git mktree) \
      || blocked "arbre impossible à écrire"
    c=$(GIT_AUTHOR_NAME="cothon $kind" GIT_AUTHOR_EMAIL="$kind@cothon.invalid" GIT_AUTHOR_DATE="${args[3]}" \
      GIT_COMMITTER_NAME="cothon $kind" GIT_COMMITTER_EMAIL="$kind@cothon.invalid" GIT_COMMITTER_DATE="${args[3]}" \
      git commit-tree --no-gpg-sign -m "cothon $kind ${args[0]}" "$tree") || blocked "commit impossible à écrire"
    git update-ref "$ref" "$c" || blocked "référence $ref impossible à écrire"
    # Sans --replace, push sans + : un enregistrement partagé différent n'est jamais remplacé.
    plus=""; [[ "$mode" == --replace ]] && plus=+
    COTHON_ATTEST_INNER=1 net push -q "$remote" "$plus$c:$ref" >&2 || blocked "push de $ref refusé par $remote"
    jq -cn --arg k "$kind" --arg s "${args[0]}" '{kind: $k, sha: $s}' ;;
  get)
    (( ${#args[@]} == 2 )) || blocked "usage : get <genre> <sha> <dossier> [--no-fetch|--replace]"
    if [[ "$mode" == --replace ]] || { [[ -z "$mode" ]] && ! git rev-parse -q --verify "$ref" >/dev/null; }; then
      if remote_has; then net fetch -q --no-tags "$remote" "+$ref:$ref" 2>/dev/null || blocked "$ref de $remote illisible"; fi
    fi
    git rev-parse -q --verify "$ref" >/dev/null || { echo null; exit 0; }
    mkdir -p "${args[1]}" || blocked "dossier ${args[1]} impossible à créer"
    for f in "$kind.json" "$kind.json.sig"; do git cat-file blob "$ref:$f" > "${args[1]}/$f" 2>/dev/null || rm -f "${args[1]}/$f"; done
    jq -cn --arg k "$kind" --arg s "${args[0]}" --arg d "${args[1]}" '{kind: $k, sha: $s, json: "\($d)/\($k).json", sig: "\($d)/\($k).json.sig"}' ;;
  published)
    (( ${#args[@]} == 1 )) || blocked "usage : published <genre> <sha>"
    remote_has || { echo null; exit 0; }
    net fetch -q --no-tags "$remote" "$ref" 2>/dev/null || blocked "$ref de $remote illisible"
    jq -cn --arg j "$(git cat-file blob "FETCH_HEAD:$kind.json" 2>/dev/null | sha256)" \
      --arg s "$(git cat-file blob "FETCH_HEAD:$kind.json.sig" 2>/dev/null | sha256)" '{json_sha256: $j, sig_sha256: $s}' ;;
  list)
    (( ${#args[@]} == 0 )) || blocked "usage : list <genre>"
    recs=$(net ls-remote "$remote" "refs/cothon/$kind/*" 2>/dev/null) || blocked "$remote injoignable (git ls-remote)"
    recs=$(sed -n "s|.*[[:space:]]refs/cothon/$kind/\([0-9a-f]\{40\}\)\$|\1|p" <<< "$recs" | sort)
    if [[ -n "$recs" ]]; then
      net fetch -q --no-tags "$remote" "+refs/cothon/$kind/*:refs/cothon/$kind/*" 2>/dev/null || blocked "enregistrements $kind de $remote illisibles"
    fi
    jq -Rsc 'split("\n") | map(select(. != ""))' <<< "$recs" ;;
  *) blocked "opération inconnue : '$op'" ;;
esac

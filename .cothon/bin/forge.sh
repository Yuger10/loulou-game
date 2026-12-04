#!/usr/bin/env bash
# Port forge (ADR 0024, contrat : docs/reference/port-forge.md) : lance l'adaptateur déclaré par le projet.
# Usage : bash forge.sh [-C <projet>] <opération> [arguments]
#         bash forge.sh --selftest
# Adaptateur : ligne « Forge : <nom> » de <projet>/docs/factory/COTHON.md (ou du fichier de COTHON_MD) ; sans
# ligne, celui que nomme <paquet>/adapters/forge/default (D10), sinon, dans une copie de presets.sh, celui que
# le lock suit (ligne « adapter/forge/<nom> » de .cothon/presets.lock). Il vit à côté de ce script
# (adapters/forge/<nom>/forge.sh, copie de presets.sh), sinon dans <paquet>/adapters/forge/<nom>/forge.sh ;
# sa sortie et son code sont ceux du contrat.
# Code : celui de l'adaptateur ; 2 si l'adaptateur est inconnu ou absent.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
blocked() { printf 'forge : BLOQUÉ : %s\n' "$1" >&2; exit 2; }

# Nom de l'adaptateur déclaré dans <projet>, défaut s'il n'y a pas de ligne.
declared() {
  local md="${COTHON_MD:-docs/factory/COTHON.md}" v
  [[ "$md" == /* ]] || md="$1/$md"
  v=$(sed -n 's/^Forge[[:space:]]*:[[:space:]]*//p' "$md" 2>/dev/null | head -1 | sed 's/[[:space:]]*$//')
  [[ -n "$v" ]] || v=$(head -1 "$here/../adapters/forge/default" 2>/dev/null)
  [[ -n "$v" ]] || v=$(sed -n 's|^sha256  *[^ ]*  *adapter/forge/\([^ ]*\) *$|\1|p' "$here/../presets.lock" 2>/dev/null | head -1)
  printf '%s' "$v"
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/forge.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' forge >&2; exit 2; }
  exec bash "$st"
fi
project="$PWD"
if [[ "${1:-}" == "-C" ]]; then
  (( $# >= 2 )) || blocked "-C attend un dossier"; project="$2"; shift 2
fi
(( $# >= 1 )) || blocked "opération absente (contrat : docs/reference/port-forge.md)"
[[ -d "$project" ]] || blocked "projet introuvable : $project"
name=$(declared "$project")
[[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || blocked "adaptateur de forge invalide : '$name' (docs/factory/COTHON.md, ou lock)"
adapter="$here/adapters/forge/$name/forge.sh"
[[ -f "$adapter" ]] || adapter="$here/../adapters/forge/$name/forge.sh"
[[ -f "$adapter" ]] || blocked "adaptateur de forge '$name' absent (à côté de forge.sh ou dans le paquet)"
cd "$project" || blocked "projet illisible : $project"
exec bash "$adapter" "$@"

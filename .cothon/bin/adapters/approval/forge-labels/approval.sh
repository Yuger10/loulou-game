#!/usr/bin/env bash
# Adaptateur forge-labels du port approval : demande needs-human:sensitive, accord human:approved, forge lue et écrite
# par le seul port forge (COTHON_FORGE). Usage, réponses et sorties : docs/reference/port-approval.md.
set -uo pipefail

APPROVED=human:approved
NEEDS=needs-human:sensitive
blocked() { printf 'approval forge-labels : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
forge() { bash "$COTHON_FORGE" "$@"; }
short() { printf '%s' "${1:0:7}"; }

# Empreinte d'une tête par rapport à une base (spec fusion-fluide, US1) : hachage git du diff complet
# merge-base..tête (-U3, binaire compris, renommages coupés, sans pilote externe), en-têtes @@ compris, sans les lignes
# « index » qui portent les blobs entiers. Les numéros de ligne en font partie : une ligne déplacée vers un autre bloc
# au contexte identique change l'empreinte (git patch-id les ignore). Un décalage venu de la base, avant le patch,
# la change aussi : l'approbation est alors à reposer (échec fermé). Code 1 et la cause sur stdout si incalculable.
patch_fp() {
  local mb tmp fp rc
  mb=$(git merge-base "$1" "$2" 2>/dev/null) || { printf 'git merge-base a échoué'; return 1; }
  tmp=$(mktemp "${TMPDIR:-/tmp}/fp.XXXXXX") || { printf 'mktemp a échoué'; return 1; }
  if ! git -c diff.renames=false diff --no-color --no-ext-diff --no-textconv --binary --full-index -U3 "$mb" "$2" > "$tmp" 2>/dev/null; then
    rm -f "$tmp"; printf 'git diff a échoué'; return 1
  fi
  [[ -s "$tmp" ]] || { rm -f "$tmp"; printf 'diff vide'; return 1; }
  # Chaque étage est lu : un grep en échec donnerait le hachage d'une entrée vide, le même des deux côtés (échec ouvert).
  # hash-object d'abord : sorti tôt, il fait aussi échouer grep (EPIPE).
  fp=$(grep -a -v '^index ' "$tmp" 2>/dev/null | git hash-object --stdin 2>/dev/null
    s=("${PIPESTATUS[@]}"); (( s[1] == 0 )) || exit 3; (( s[0] == 0 )) || exit 2); rc=$?; rm -f "$tmp"
  case $rc in 0) ;; 3) printf 'git hash-object a échoué'; return 1 ;; *) printf 'grep a échoué'; return 1 ;; esac
  [[ "$fp" =~ ^[0-9a-f]{40}$ ]] || { printf 'git hash-object a échoué'; return 1; }
  printf '%s' "$fp"
}

# approval_covers <base> <tête approuvée> <tête> : git seul, ni forge, ni label, ni date. 0 couverte ; 1 et la raison
# sur stdout ; une empreinte incalculable est un refus (échec fermé).
approval_covers() {
  local base=$1 ah=$2 head=$3 fa fh
  git cat-file -e "$ah^{commit}" 2>/dev/null || { printf 'tête approuvée %s absente du dépôt : à reposer' "$(short "$ah")"; return 1; }
  git merge-base --is-ancestor "$ah" "$head" 2>/dev/null \
    || { printf 'tête approuvée %s non ancêtre de la tête %s : à reposer' "$(short "$ah")" "$(short "$head")"; return 1; }
  fa=$(patch_fp "$base" "$ah") || { printf 'empreinte du patch incalculable (%s) : à reposer' "$fa"; return 1; }
  fh=$(patch_fp "$base" "$head") || { printf 'empreinte du patch incalculable (%s) : à reposer' "$fh"; return 1; }
  [[ "$fa" == "$fh" ]] || { printf 'patch modifié depuis la tête approuvée %s : à reposer' "$(short "$ah")"; return 1; }
}

# Approbateurs : le fichier, ou, vide, le propriétaire du dépôt (opération repo), lu au premier besoin seulement.
approvers() {
  local owner
  if [[ -z "$APPROVERS" ]]; then
    APPROVERS=$(grep -v '^[[:space:]]*$' "$AFILE")
    if [[ -z "$APPROVERS" ]]; then
      owner=$(forge repo | jq -r '.owner // empty' 2>/dev/null)
      [[ -n "$owner" ]] || blocked "aucun approbateur et propriétaire du dépôt inconnu (opération repo)"
      APPROVERS=$owner
    fi
  fi
}
is_approver() { approvers; jq -e --arg a "$APPROVERS" '.actor as $x | $a | split("\n") | index([$x]) != null' <<< "$1" >/dev/null; }

# judge <status|verify> <n> <tête> [<approbation de la trace>] [<date limite>] : écarts à la règle dans R, dans
# l'ordre de chaque opération ; LAST reçoit l'événement jugé.
judge() {
  local mode=$1 n=$2 head=$3 appr=${4:-} until=${5:-} events pr href pushes pf lastp derive lat ahp cov
  R=(); LAST=""
  events=$(forge label-events "$n") || blocked "forge injoignable : événements de label illisibles (opération label-events)"
  if [[ "$mode" == status ]]; then
    LAST=$(jq -c --arg l "$APPROVED" '[.[]? | select(.label == $l)] | sort_by(.at, .id) | last // empty' <<< "$events")
    if [[ -z "$LAST" ]]; then R+=("zone sensible : label $APPROVED absent"); return
    elif [[ $(jq -r .event <<< "$LAST") != labeled ]]; then R+=("zone sensible : label $APPROVED retiré ($(jq -r .at <<< "$LAST"))"); return; fi
    is_approver "$LAST" || R+=("label $APPROVED posé par $(jq -r .actor <<< "$LAST"), hors de .cothon/approvers de la base")
    [[ $(jq -r '.viaApp // empty' <<< "$LAST") == "" ]] \
      || R+=("label $APPROVED posé par une application ($(jq -r .viaApp <<< "$LAST")) : l'humain le pose lui-même")
  else
    LAST=$(jq -c --argjson a "$appr" '[.[]? | select(.id == $a.id)] | first // empty' <<< "$events")
    [[ -n "$LAST" ]] || { R+=("approbation $(jq -r .id <<< "$appr") de la trace introuvable sur la forge"); return; }
    jq -e --argjson a "$appr" --arg l "$APPROVED" '.event == "labeled" and .label == $l and .actor == $a.actor and .at == $a.at' <<< "$LAST" >/dev/null \
      || R+=("approbation de la trace différente de l'événement $(jq -r .id <<< "$LAST") de la forge")
    [[ $(jq -r '.viaApp // empty' <<< "$LAST") == "" ]] || R+=("label $APPROVED posé par une application ($(jq -r .viaApp <<< "$LAST"))")
    is_approver "$LAST" || R+=("label $APPROVED posé par $(jq -r .actor <<< "$LAST"), hors de .cothon/approvers de la base")
    jq -e --argjson e "$LAST" --arg l "$APPROVED" --arg m "$until" \
      'any(.[]?; .label == $l and .event == "unlabeled" and .at > $e.at and ($m == "" or .at <= $m))' <<< "$events" >/dev/null \
      && R+=("label $APPROVED retiré après l'approbation, avant la fusion")
  fi
  pr=$(forge pr "$n") || blocked "forge injoignable : PR #$n illisible (opération pr)"
  href=$(jq -er '.head.ref | strings' <<< "$pr" 2>/dev/null) || blocked "branche de la PR #$n illisible (opération pr)"
  pushes=$(forge pushes "$href") || blocked "forge injoignable : pushes de $href illisibles (opération pushes)"
  pf=$(jq -c --arg m "$until" '[.[]? | select($m == "" or .at <= $m)]' <<< "$pushes")
  lastp=$(jq -c 'sort_by(.at) | last // empty' <<< "$pf")
  if [[ -z "$lastp" ]]; then R+=("aucun push connu sur $href : approbation non datable"); return; fi
  [[ $(jq -r .after <<< "$lastp") == "$head" ]] \
    || R+=("dernier push sur $href ($(short "$(jq -r .after <<< "$lastp")")) différent de la tête $(short "$head")")
  AH=$head; PID=""
  if ! jq -e --argjson p "$lastp" '.at > $p.at' <<< "$LAST" >/dev/null; then
    # Label antérieur ou égal au dernier push : approbation dérivée si le patch n'a pas changé (US1.1 à US1.4), sinon la
    # règle d'avant. En verify, seule une trace qui porte approved_head est jugée ainsi (US1.10).
    if [[ "$mode" == verify ]]; then derive=0; jq -e 'has("approved_head")' <<< "$appr" >/dev/null && derive=1; else derive=1; fi
    if (( derive )) && [[ -n "$BASE" ]]; then
      lat=$(jq -r .at <<< "$LAST")
      ahp=$(jq -r --arg t "$lat" '[.[]? | select(.at < $t)] | sort_by(.at) | last | .after // empty' <<< "$pf")
      if [[ -z "$ahp" ]]; then R+=("aucun push sur $href avant l'approbation : à reposer"); return
      elif jq -e --arg t "$lat" 'any(.[]?; .kind == "force_push" and .at > $t)' <<< "$pf" >/dev/null; then
        R+=("push forcé sur $href après l'approbation : à reposer"); return; fi
      if cov=$(approval_covers "$BASE" "$ahp" "$head"); then AH=$ahp
      else R+=("label $APPROVED posé avant le dernier push ($lat ≤ $(jq -r .at <<< "$lastp")) : $cov"); return; fi
    elif [[ "$mode" == status ]]; then R+=("label $APPROVED posé avant le dernier push ($(jq -r .at <<< "$LAST") ≤ $(jq -r .at <<< "$lastp")) : à reposer"); return
    else R+=("label $APPROVED posé avant le dernier push"); return; fi
  fi
  (( ${#R[@]} == 0 )) || return 0
  [[ -n "$BASE" ]] || return 0
  PID=$(patch_fp "$BASE" "$AH") || { R+=("empreinte du patch incalculable ($PID) : à reposer"); return; }
  if [[ "$mode" == verify ]] && jq -e 'has("approved_head")' <<< "$appr" >/dev/null; then
    [[ $(jq -r '.approved_head // ""' <<< "$appr") == "$AH" ]] \
      || R+=("trace : tête approuvée $(short "$(jq -r '.approved_head // ""' <<< "$appr")") différente de celle recalculée $(short "$AH")")
    [[ $(jq -r '.patch_id // ""' <<< "$appr") == "$PID" ]] \
      || R+=("trace : empreinte $(jq -r '.patch_id // ""' <<< "$appr" | cut -c1-12) différente de celle recalculée ${PID:0:12}")
  fi
}

reasons_json() { jq -cn '$ARGS.positional' --args ${R[@]+"${R[@]}"}; }

# Arguments communs du contrat ; toute autre valeur : sortie 2.
num() { [[ "$1" =~ ^[1-9][0-9]{0,9}$ ]] || blocked "numéro de PR refusé : '$1'"; }
sha() { [[ "$1" =~ ^[0-9a-f]{40}$ ]] || blocked "tête refusée : '$1' (sha complet attendu)"; }
# opts <arguments> : --approvers <fichier> (exigé) et, pour verify, --until <date>.
opts() {
  AFILE="" UNTIL="" APPROVERS="" BASE=""
  while (( $# )); do
    case "$1" in
      --approvers) (( $# >= 2 )) || blocked "--approvers attend un fichier"; AFILE=$2; shift 2 ;;
      --until) (( $# >= 2 )) && [[ "$OP" == verify && "$2" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] \
          || blocked "--until refusé : date ISO 8601 UTC attendue, verify seulement"; UNTIL=$2; shift 2 ;;
      --base) (( $# >= 2 )) && [[ "$2" =~ ^[0-9a-f]{40}$ ]] || blocked "--base refusé : sha complet attendu"; BASE=$2; shift 2 ;;
      *) blocked "argument inconnu : $1" ;;
    esac
  done
  [[ -n "$AFILE" && -r "$AFILE" ]] || blocked "--approvers <fichier lisible> exigé"
  (( $(wc -l < "$AFILE") <= 200 )) && awk 'length > 100 { exit 1 }' "$AFILE" || blocked "--approvers : 200 lignes de 100 caractères au plus"
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/approval-forge-labels.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' "approval forge-labels" >&2; exit 2; }
  exec bash "$st"
fi
command -v jq >/dev/null || blocked "jq absent"
[[ -n "${COTHON_FORGE:-}" && -f "$COTHON_FORGE" ]] || blocked "COTHON_FORGE absent : l'adaptateur se lance par approval.sh"
OP="${1:-}"; (( $# )) && shift
case "$OP" in
  info)
    (( $# == 0 )) || blocked "info n'attend pas d'argument"
    jq -cn --arg r "label $NEEDS" --arg g "label $APPROVED" '{adapter: "forge-labels", request: $r, grant: $g}' ;;
  request)
    num "${1:-}"; n=$1; shift
    [[ $# == 0 || ( $# == 1 && "$1" == --dry-run ) ]] || blocked "usage : request <n> [--dry-run]"
    pr=$(forge pr "$n") || blocked "forge injoignable : PR #$n illisible (opération pr)"
    has=$(jq -r --arg l "$NEEDS" '(.labels // []) | index($l) != null' <<< "$pr" 2>/dev/null) || blocked "PR #$n illisible (opération pr)"
    req=true
    if [[ "$has" == true ]]; then req=false
    elif (( ! $# )); then forge label-add "$n" "$NEEDS" >/dev/null || blocked "label $NEEDS non posé (opération label-add)"; fi
    jq -cn --argjson n "$n" --argjson r "$req" '{number: $n, requested: $r}' ;;
  status)
    num "${1:-}"; sha "${2:-}"; n=$1 head=$2; shift 2; opts "$@"
    judge status "$n" "$head"
    if (( ${#R[@]} )); then jq -cn --argjson r "$(reasons_json)" '{approved: false, approval: null, reasons: $r}'
    elif [[ -n "$BASE" ]]; then jq -c --arg ah "$AH" --arg pid "$PID" '{approved: true, approval: {actor, at, id, approved_head: $ah, patch_id: $pid}, reasons: []}' <<< "$LAST"
    else jq -c '{approved: true, approval: {actor, at, id}, reasons: []}' <<< "$LAST"; fi ;;
  verify)
    num "${1:-}"; sha "${2:-}"; n=$1 head=$2
    appr=$(jq -ce 'select(type == "object" and has("id"))' "${3:-/nonexistent}" 2>/dev/null) || blocked "approbation de la trace illisible : ${3:-absente}"
    shift 3; opts "$@"
    [[ -n "$BASE" ]] || ! jq -e 'has("approved_head")' <<< "$appr" >/dev/null || blocked "--base <sha> exigé pour une trace qui porte approved_head"
    judge verify "$n" "$head" "$appr" "$UNTIL"
    jq -cn --argjson r "$(reasons_json)" '{valid: ($r == []), reasons: $r}' ;;
  *) blocked "opération inconnue : ${OP:-aucune} (contrat : docs/reference/port-approval.md)" ;;
esac

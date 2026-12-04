#!/usr/bin/env bash
# Budget de CI d'un projet (spec check-local, critères 27 à 33 ; référence : docs/reference/check-local.md).
# Port forge (ADR 0024, contrat : docs/reference/port-forge.md) : facturation, jobs, tarifs et variable passent par
# forge.sh posé à côté de ce script, ou par le script que nomme COTHON_FORGE (mêmes arguments ; selftests).
# Usage : bash ci-budget.sh [--month AAAA-MM] [--apply] [--json] [--input <fichier>] [<projet>...]
#         bash ci-budget.sh --mode        écart entre les lignes de COTHON.md et la variable, sans relevé
#         bash ci-budget.sh --selftest
# Sans projet : le dépôt courant. Plusieurs projets du même compte : sans facturation, la part du compte est
# la somme de leurs minutes. --input : fixture {repo, billing, usage} à la place de la forge (sans réseau) ;
# la variable passe toujours par la forge.
# Déclarations (docs/factory/COTHON.md, ou COTHON_MD) : Budget CI : <n> min (défaut 400), Quota CI : <n> min
# (défaut 2000), Mode CI : local | complet | strict (défaut local), Holdout : oui | non (défaut non).
# Unité : minute équivalente du runner de base des tarifs ; chaque job est arrondi à la minute supérieure, puis
# multiplié par son tarif. Seuils : 70 % du budget du projet ou du quota du compte, avertissement ; 90 %, mode
# strict (COTHON_CI_MODE=strict-budget, écrit par --apply), sauf avec « Holdout : oui » (la CI complète reste,
# le dépassement est dit). Un strict ou un full posé à la main sans déclaration n'est jamais touché.
# Cache : .cothon/untracked/ci-budget/<AAAA-MM>.json, jobs des runs terminés (ADR 0027).
# Sortie : 0 sous 70 % et mode aligné, 1 seuil de 70 % atteint ou écart de mode, 2 bloqué.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
VAR=COTHON_CI_MODE
DEF_BUDGET=400
DEF_QUOTA=2000
WARN=70
STRICT=90

blocked() { printf 'ci-budget : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
say() { printf 'ci-budget : %s\n' "$1" >&2; }
forge() { bash "${COTHON_FORGE:-$HERE/forge.sh}" "$@"; }
decl() { sed -n "s/^$1[[:space:]]*:[[:space:]]*//p" "${COTHON_MD:-docs/factory/COTHON.md}" 2>/dev/null | head -1 | sed 's/[[:space:]]*$//'; }

# Nombre de minutes d'une ligne « <n> min » ; défaut sans ligne.
minutes_decl() {
  local v; v=$(decl "$1")
  [[ -z "$v" ]] && { printf '%s' "$2"; return 0; }
  [[ "$v" =~ ^([0-9]+)[[:space:]]*min$ ]] || blocked "$1 illisible : « $v » (attendu : <n> min)"
  printf '%s' "${BASH_REMATCH[1]}"
}

# Valeur de la variable voulue par les déclarations : full, strict ou vide (local).
declared_mode() {
  local m h; m=$(decl "Mode CI"); h=$(decl "Holdout")
  case "${h:-non}" in oui) printf full; return 0 ;; non) ;; *) blocked "Holdout illisible : « $h » (oui ou non)" ;; esac
  case "${m:-local}" in
    local) ;; complet) printf full ;; strict) printf strict ;;
    *) blocked "Mode CI illisible : « $m » (local, complet ou strict)" ;;
  esac
}

# Variable courante : full, strict, strict-budget ; vide si absente ou inconnue. Code 2 si illisible.
current_mode() {
  local v; v=$(forge var-get "$VAR" 2>/dev/null) || return 2
  v=$(jq -r 'if type == "string" then . else "" end' <<< "$v" 2>/dev/null) || return 2
  case "$v" in full|strict|strict-budget) printf '%s' "$v" ;; *) ;; esac
}

# Jours du mois AAAA-MM.
month_end() {
  local y=$((10#${1%-*})) m=$((10#${1#*-}))
  case $m in
    2) if (( (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 )); then echo 29; else echo 28; fi ;;
    4|6|9|11) echo 30 ;; *) echo 31 ;;
  esac
}

# Jobs du mois par la forge, avec le cache des runs terminés ; tableau JSON sur stdout.
usage_cached() {
  local cache=".cothon/untracked/ci-budget/$MONTH.json" known new
  mkdir -p "${cache%/*}" || blocked "${cache%/*} impossible à créer"
  [[ -f .cothon/.gitignore ]] || printf '/untracked/\n' > .cothon/.gitignore || blocked ".cothon/.gitignore impossible à écrire"
  [[ -f "$cache" ]] && jq -e 'type == "array"' "$cache" >/dev/null 2>&1 || echo '[]' > "$cache"
  known=$(mktemp) || blocked "mktemp"
  jq -r '.[].run' "$cache" | sort -u > "$known"
  forge ci-usage "$MONTH-01" "$MONTH-$(month_end "$MONTH")" "$known" > "$cache.new" \
    || { rm -f "$known" "$cache.new"; blocked "jobs illisibles (forge ci-usage, sortie $?)"; }
  rm -f "$known"
  jq -e 'type == "array"' "$cache.new" >/dev/null 2>&1 || { rm -f "$cache.new"; blocked "forge ci-usage : JSON inattendu"; }
  # Un run relu remplace ses lignes du cache ; seuls les runs dont tous les jobs ont fini y restent.
  # Les jobs passent par des fichiers : un mois chargé dépasse la taille permise d'un argument.
  jq -c --slurpfile new "$cache.new" '($new[0] | map(.run | split(".")[0]) | unique) as $ids
      | map(select((.run | split(".")[0]) as $i | $ids | index([$i]) | not)) + $new[0]' "$cache" > "$cache.all" \
    || { rm -f "$cache.new"; blocked "cache illisible : $cache"; }
  rm -f "$cache.new"
  jq -c 'group_by(.run) | map(select(all(.[]; .conclusion != null))) | add // []' "$cache.all" > "$cache.tmp" \
    && mv "$cache.tmp" "$cache" || blocked "cache impossible à écrire : $cache"
  cat "$cache.all"; rm -f "$cache.all"
}

# Relevé d'un projet, depuis son dossier : un objet JSON sur stdout.
measure() {
  local budget quota rates repo declared tmp rc
  budget=$(minutes_decl "Budget CI" "$DEF_BUDGET") || exit 2
  quota=$(minutes_decl "Quota CI" "$DEF_QUOTA") || exit 2
  declared=$(declared_mode) || exit 2
  rates=$(forge rates) || blocked "tarifs illisibles (forge rates, sortie $?)"
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/ci-budget.XXXXXX") || blocked "mktemp"
  if [[ -n "$INPUT" ]]; then
    jq -c '.billing' "$INPUT" > "$tmp/billing" && jq -c '.usage // []' "$INPUT" > "$tmp/usage" \
      && repo=$(jq -r '.repo // empty' "$INPUT") || { rm -rf "$tmp"; blocked "fixture illisible : $INPUT"; }
  else
    forge billing "${MONTH%-*}" "${MONTH#*-}" > "$tmp/billing" || { rm -rf "$tmp"; blocked "facturation : forge en échec (sortie $?)"; }
    [[ -s "$tmp/billing" ]] || echo null > "$tmp/billing"
    usage_cached > "$tmp/usage" || { rm -rf "$tmp"; exit 2; }
    repo=""
  fi
  jq -cn --argjson rates "$rates" --slurpfile b "$tmp/billing" --slurpfile u "$tmp/usage" \
    --arg repo "$repo" --arg dir "$PWD" --argjson budget "$budget" --argjson quota "$quota" --arg declared "$declared" '
    ($b[0]) as $billing | ($u[0]) as $usage |
    def price($tbl; $x): first($tbl[] | select(.match as $m | ($x // "") | test($m; "i")) | .price) // null;
    def mins: if .conclusion == "skipped" or .started == null or .completed == null then 0
      else ([((.completed | fromdateiso8601) - (.started | fromdateiso8601)) / 60 | ceil, 0] | max) end;
    def r1: . * 10 | round / 10;
    ($usage | map(. + {p: price($rates.runners; .runner)}) | map(. + {eq: (mins * ((.p // $rates.base) / $rates.base))})) as $jobs
    | ($jobs | map(.eq) | add // 0) as $jobmin
    | (if $billing == null then null
       else $billing | map(.quantity * ((price($rates.skus; .sku) // $rates.base) / $rates.base)) end) as $beq
    | (if $billing == null then null else [$billing, $beq] | transpose | map(select(.[0].self) | .[1]) | add // 0 end) as $bself
    | {dir: $dir,
       repo: (if $repo != "" then $repo else (($usage[0].repo // ($billing // [] | map(select(.self)) | .[0].repo)) // ($dir | split("/") | last)) end),
       source: (if $billing == null then "jobs" else "facturation" end),
       rates_date: $rates.date, budget: $budget, quota: $quota, declared: $declared,
       minutes: ((if $billing == null then $jobmin else $bself end) | r1),
       billing_account: (if $billing == null then null else ($beq | add // 0 | r1) end),
       billing_rows: ($billing // []),
       workflows: ($jobs | group_by(.workflow) | map({workflow: .[0].workflow, minutes: (map(.eq) | add | r1),
         jobs: (group_by(.job) | map({job: .[0].job, minutes: (map(.eq) | add | r1)}))})),
       unknown_runners: ($jobs | map(select(.p == null and (.runner // "") != "") | .runner) | unique)}'; rc=$?
  rm -rf "$tmp"
  (( rc == 0 )) || blocked "relevé impossible à calculer"
}

# Mode d'un projet, depuis son dossier : aligne (ou dit) la variable ; écrit l'objet mode sur stdout.
mode_of() {
  local declared=$1 level=$2 cur rc=0 target action gap=""
  cur=$(current_mode) || rc=$?
  if (( rc )); then
    (( APPLY )) && blocked "variable $VAR illisible (forge var-get) : lance --apply avec un jeton qui a la permission « Variables »"
    jq -cn --arg d "$declared" '{declared: $d, current: null, target: null, action: "illisible", gap: null}'
    return 0
  fi
  if [[ "$cur" == strict && "$declared" != strict ]]; then
    gap="$VAR=strict posé à la main sans « Mode CI : strict » : jamais retiré ni remplacé ; déclare-le ou retire la variable"
    target=strict
  elif [[ "$cur" == full && "$declared" != full ]]; then
    gap="$VAR=full posé à la main sans « Mode CI : complet » : jamais retiré ni remplacé ; déclare-le (la façon durable) ou retire la variable"
    target=full
  elif [[ -n "$level" ]] && (( level >= STRICT )) && [[ "$declared" != strict ]] && [[ "$(decl Holdout)" != oui ]]; then
    # Holdout : la CI complète reste, la couche gagne sur le budget (D21) ; le dépassement est seulement dit.
    target=strict-budget
  else
    target=$declared
  fi
  action=aligné
  if [[ "$target" != "$cur" ]]; then
    if (( APPLY )); then
      forge var-set "$VAR" "${target:--}" >/dev/null || blocked "$VAR non écrite (forge var-set, sortie $?)"
      action=écrit
    else
      action=à-appliquer
    fi
  fi
  jq -cn --arg d "$declared" --arg c "$cur" --arg t "$target" --arg a "$action" --arg g "$gap" \
    --argjson h "$([[ "$(decl Holdout)" == oui ]] && echo true || echo false)" \
    '{declared: $d, current: $c, target: $t, action: $a, gap: (if $g == "" then null else $g end), holdout: $h}'
}

do_mode() {
  local declared cur rc=0 want
  declared=$(declared_mode) || exit 2
  cur=$(current_mode) || blocked "variable $VAR illisible (forge var-get)"
  if [[ "$cur" == "$declared" || ( "$cur" == strict-budget && "$declared" != strict ) ]]; then
    printf 'mode CI : aligné (%s)\n' "${cur:-local}"; return 0
  fi
  want=${declared:-absente}
  if [[ "$cur" == strict || ( "$cur" == full && "$declared" != full ) ]]; then printf 'mode CI : %s=%s posé à la main, déclaré %s\n' "$VAR" "$cur" "${declared:-local}"
  else printf 'mode CI : %s=%s, attendu %s (ci-budget.sh --apply)\n' "$VAR" "${cur:-absente}" "$want"; fi
  return 1
}

text() {
  jq -r --argjson warn "$WARN" --argjson strict "$STRICT" '
    def m: tostring + " min";
    "ci-budget : mois \(.month)",
    (.projects[] |
      "\(.repo) : \(.minutes | m) sur \(.budget) (\(.pct) %), source : \(if .source == "jobs" then "jobs (facturation inaccessible)" else "facturation" end), tarifs du \(.rates_date)",
      (.workflows[] | "  \(.workflow) : \(.minutes | m)", (.jobs[] | "    \(.job) : \(.minutes | m)")),
      (if (.unknown_runners | length) > 0 then "  tarif inconnu, compté au tarif de base : \(.unknown_runners | join(", "))" else empty end),
      "  mode : déclaré \(if .mode.declared == "" then "local" else .mode.declared end), variable \(if .mode.action == "illisible" then "illisible (forge var-get)" elif .mode.current == "" then "absente" else .mode.current end)"
        + (if .mode.action == "écrit" then ", COTHON_CI_MODE=\(if .mode.target == "" then "retirée" else .mode.target end) écrite"
           elif .mode.action == "à-appliquer" then ", à appliquer par --apply : COTHON_CI_MODE=\(if .mode.target == "" then "retirée" else .mode.target end)"
           else "" end),
      (if .mode.gap then "  écart : \(.mode.gap)" else empty end),
      (if .level >= $strict and .mode.holdout then "  seuil de \($strict) % atteint : Holdout : oui, la CI complète reste (jamais de mode strict) ; budget dépassé, à revoir par l'\''humain"
       elif .level >= $strict then "  seuil de \($strict) % atteint : mode strict (COTHON_CI_MODE=strict-budget)" + (if .mode.action == "écrit" or .mode.target == "strict-budget" and .mode.current == "strict-budget" then "" else ", à poser par --apply" end)
       elif .level >= $warn then "  avertissement : seuil de \($warn) % atteint" else empty end)),
    (.account | if .minutes == null then "compte : inconnu (quota \(.quota) min)"
      else "compte : \(.minutes) sur \(.quota) min (\(.pct) %), source : \(if .source == "projets" then "somme des projets listés" else "facturation" end)" end)' <<< "$1"
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/ci-budget.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' ci-budget >&2; exit 2; }
  exec bash "$st"
fi
command -v jq >/dev/null || blocked "jq absent"
MONTH=$(date -u +%Y-%m); APPLY=0; JSON=0; INPUT=""; MODE=0; projects=()
while (( $# )); do
  case "$1" in
    --month) (( $# >= 2 )) || blocked "--month attend AAAA-MM"; MONTH=$2; shift 2 ;;
    --apply) APPLY=1; shift ;;
    --json) JSON=1; shift ;;
    --input) (( $# >= 2 )) || blocked "--input attend un fichier"; INPUT=$2; shift 2 ;;
    --mode) MODE=1; shift ;;
    -h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    -*) blocked "option inconnue '$1'" ;;
    *) projects+=("$1"); shift ;;
  esac
done
[[ "$MONTH" =~ ^[0-9]{4}-(0[1-9]|1[0-2])$ ]] || blocked "mois invalide '$MONTH' (AAAA-MM)"
(( APPLY )) && [[ "$MONTH" != "$(date -u +%Y-%m)" ]] && blocked "--apply ne vaut que pour le mois en cours"
if [[ -n "$INPUT" ]]; then
  [[ "$INPUT" == /* ]] || INPUT="$PWD/$INPUT"
  [[ -r "$INPUT" ]] || blocked "fixture illisible : $INPUT"
  (( ${#projects[@]} <= 1 )) || blocked "--input vaut pour un seul projet"
fi
(( ${#projects[@]} )) || projects=("$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
for i in "${!projects[@]}"; do
  [[ -d "${projects[$i]}" ]] || blocked "projet introuvable : ${projects[$i]}"
  projects[$i]=$(cd "${projects[$i]}" && pwd)
done

if (( MODE )); then
  rc=0
  for p in "${projects[@]}"; do (cd "$p" && do_mode) || rc=$?; done
  exit "$rc"
fi

measures=()
for p in "${projects[@]}"; do
  m=$(cd "$p" && measure) || exit 2
  measures+=("$m")
done
all=$(printf '%s\n' "${measures[@]}" | jq -cs .)
# Compte : la facturation si chaque projet l'a (lignes uniques), sinon la somme des projets s'il y en a plusieurs.
account=$(jq -c '
  def r1: . * 10 | round / 10;
  (.[0].quota) as $q
  | if all(.[]; .source == "facturation") then {minutes: (.[0].billing_account), source: "facturation"}
    elif length > 1 then {minutes: (map(.minutes) | add | r1), source: "projets"}
    else {minutes: null, source: null} end
  | . + {quota: $q, pct: (if .minutes == null then null else (.minutes * 100 / $q | floor) end)}' <<< "$all")
result='[]'; rc=0
for i in "${!projects[@]}"; do
  m=$(jq -c --argjson a "$account" '.['"$i"'] | . + {pct: (.minutes * 100 / .budget | floor)}
    | . + {level: ([.pct, ($a.pct // 0)] | max)} | del(.billing_rows, .billing_account)' <<< "$all")
  level=$(jq -r '.level' <<< "$m")
  mode=$(cd "${projects[$i]}" && mode_of "$(jq -r '.declared' <<< "$m")" "$level") || exit 2
  m=$(jq -c --argjson mode "$mode" '. + {mode: $mode} | del(.declared)' <<< "$m")
  (( level >= WARN )) && rc=1
  [[ $(jq -r '.mode.gap // empty' <<< "$m") ]] && rc=1
  result=$(jq -c --argjson m "$m" '. + [$m]' <<< "$result")
done
out=$(jq -cn --arg month "$MONTH" --argjson p "$result" --argjson a "$account" --argjson rc "$rc" \
  '{month: $month, projects: $p, account: $a, exit: $rc}')
if (( JSON )); then jq . <<< "$out"; else text "$out"; fi
exit "$rc"

#!/usr/bin/env bash
# Lit les specs Cothon (adaptateur periple du port tracking) et détecte les conventions de suivi (--sources).
set -euo pipefail

header() {
  awk 'NR == 1 && $0 != "---" { exit } NR > 1 && /^---[[:space:]]*$/ { print data; exit } NR > 1 { data = data $0 "\n" }' "$1"
}
field() {
  sed -nE "s/^$1:[[:space:]]*//p" | head -1 | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]+$//'
}
tasks() {
  [[ -r "$1" ]] || return 0
  awk '
    /^[[:space:]]*(\140\140\140|~~~)/ {
      s=$0; sub(/^[[:space:]]*/, "", s); marker=substr(s,1,1)
      if (fence == "") fence=marker
      else if (marker == fence && s ~ /^(\140\140\140+|~~~+)[[:space:]]*$/) fence=""
      next
    }
    fence == "" && /^[[:space:]]*- \[[ x~]\][[:space:]]/ {
      sub(/^[[:space:]]*- \[/,""); print
    }' "$1"
}
read_work() {
  local project="$1" d id source meta status title epic dependencies updated plan
  local path humans criteria key
  for d in "$project"/docs/specs/*; do
    [[ -d "$d" && -r "$d/spec.md" ]] || continue
    id=${d##*/}; path=${d#"$project"/}
    source=spec
    meta=$(header "$d/spec.md")
    status=$(field status <<< "$meta")
    title=$(sed -n 's/^# //p' "$d/spec.md" | head -1)
    [[ -n "$title" ]] || title="$id"
    epic=$(field epic <<< "$meta")
    dependencies=$(field depends_on <<< "$meta")
    criteria=$(for key in impact complexity urgency confidence; do field "$key" <<< "$meta"; done | paste -sd , -)
    humans=$(awk -F '|' '
      function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
      FNR == NR && NF >= 7 && $3 ~ /👤/ { pending[trim($2)] = 1; next }
      FNR != NR && NF >= 5 && trim($3) ~ /^(pass|fail)$/ { delete pending[trim($2)] }
      END { for (id in pending) n++; print n+0 }' "$d/spec.md" "$d/plan.md" 2>/dev/null) || humans=0
    updated=$(git -C "$project" log -1 --format=%cI -- "$path" 2>/dev/null) || updated=""
    plan=$(tasks "$d/plan.md")
    jq -cn --arg id "$id" --arg source "$source" --arg title "$title" --arg status "$status" \
      --arg criteria "$criteria" --arg epic "$epic" --arg deps "$dependencies" --arg plan "$plan" --arg path "$path" \
      --arg updated "$updated" --argjson humans "$humans" '
      def nullable: if . == "" then null else . end;
      def trim: gsub("^\\s+|\\s+$"; "");
      def rating: if test("^[1-5]$") then tonumber else null end;
      ($criteria | split(",") | map(rating)) as $ratings |
      ($plan | split("\n") | map(select(length > 0))) as $lines |
      {id:$id, source:$source, title:$title, raw_status:$status,
       state:(if $status == "faite" then "done"
       elif ($lines|length) == 0 then "unknown"
       elif $status == "brouillon" then "spec"
       elif $status != "validée" then "unknown"
       elif any($lines[]; startswith("x") or startswith("~")) then "in_progress" else "todo" end),
       progress:(if ($lines|length) == 0 or ($status | IN("brouillon","validée","faite") | not) then null else
         {done:([$lines[] | select(startswith("x"))]|length),
          doing:([$lines[] | select(startswith("~"))]|length), total:($lines|length)} end),
       current:([$lines[] | select(startswith("~")) | .[2:] | trim][0]),
       next:([$lines[] | select(startswith(" ")) | .[2:] | trim][0]),
       blocked_by:($deps | [capture("^\\[(?<names>[^]]*)\\]$")? | .names | split(",")[] | trim | select(length > 0)]),
       criteria:{impact:$ratings[0],complexity:$ratings[1],urgency:$ratings[2],confidence:$ratings[3]},
       priority:(if any($ratings[]; . != null) then
         (2 * ($ratings[0] // 3) + (6 - ($ratings[1] // 3)) + ($ratings[2] // 3) + ($ratings[3] // 3)) else null end),
       epic:($epic|nullable), human_pending:$humans, path:$path, updated_at:($updated|nullable)}'
  done
}
# Première ligne `<clé> :` de COTHON.md, espaces de bord retirés ; rien si le fichier manque ou est illisible.
cothon_line() {
  local f="$1/docs/factory/COTHON.md"
  [[ -f "$f" ]] || return 0
  sed -nE "s/^$2[[:space:]]*:[[:space:]]*//p" "$f" 2>/dev/null | head -1 | sed -E 's/[[:space:]]+$//' || true
}
# Ligne `Suivi :` de COTHON.md (port-tracking.md) : seul periple est écrit, un autre nom donne un avis.
suivi() {
  local v
  [[ ${PERIPLE_SANS_AVIS:-} != 1 ]] || return 0
  v=$(cothon_line "$1" Suivi)
  [[ -n "$v" && "$v" != periple ]] || return 0
  if [[ "$v" =~ ^[a-z0-9][a-z0-9-]*$ && "$v" != illisible ]]; then v="« $v » déclaré dans docs/factory/COTHON.md, adaptateur non écrit"
  else v="déclaré illisible dans docs/factory/COTHON.md"; fi
  printf 'work-status : %ssuivi %s : periple lu à sa place\n' "${where:-}" "$v" >&2
}
# --sources (port-tracking.md) : conventions de suivi présentes, par leur seul dossier, et lignes Suivi de COTHON.md.
sources() {
  local pair found=""
  for pair in periple:docs/specs conductor:conductor speckit:.specify kiro:.kiro; do
    [[ ! -d "$1/${pair#*:}" ]] || found+="${pair%%:*} "
  done
  jq -cn --arg declared "$(cothon_line "$1" Suivi)" --arg kept "$(cothon_line "$1" 'Suivi gardé')" --arg found "$found" '
    def forme: if . == "" then null elif test("^[a-z0-9][a-z0-9-]*$") then . else "illisible" end;
    {declared:($declared|forme), read:"periple", kept:($kept|forme), found:($found|split(" ")|map(select(length > 0)))}'
}
status_json() {
  suivi "$1"
  read_work "$1" | jq -s '
    (map(select(.source == "spec" and .state == "done") | .id)) as $done |
    map(.dependencies = .blocked_by | .blocked_by -= $done |
        if .state != "done" and (.blocked_by|length) > 0 then .state = "blocked" else . end)
    | sort_by((if .state | IN("todo","in_progress") then 0 elif .state == "blocked" then 1
                elif .state == "done" then 3 else 2 end), -(.priority // 0), .id, .source)'
}
render() {
  jq -r --arg mode "$1" '
    def state_label: .state as $s | {spec:"en spec",todo:"à faire",in_progress:"en cours",
        blocked:"bloqué",done:"fait",unknown:"statut inconnu"}[$s];
    def count: if .progress == null then "?" else "\(.progress.done)/\(.progress.total)" end;
    def score: if .priority == null then "?" else (.priority | tostring) end;
    if $mode == "index" then
      "# Travaux\n\nGénéré par `scripts/work-status.sh --write-index`.\n\n| Travail | État | Priorité / 25 | Avancement | Dépendances ouvertes |\n|---|---|---:|---|---|",
      (.[] | (.id + "/spec.md") as $link |
       "| [\(.title | gsub("[|]"; "&#124;") | gsub("\\["; "&#91;") | gsub("\\]"; "&#93;"))](\($link)) | \(state_label) | \(score) | \(count) | \(.blocked_by|join(", ")|gsub("[|]";"&#124;")) |")
    else .[] | select($mode != "priority" or (.state | IN("todo","in_progress"))) | "\(.title) · \(state_label) · \(count)" +
      (if .priority then " · priorité \(score)/25" else "" end) +
      (if .current then " · \(.current)" else "" end) +
      (if .state == "blocked" then " · attend \(.blocked_by|join(", "))" else "" end) +
      (if .source == "spec" and .state == "done" and .progress != null and .progress.done != .progress.total
        then " · tâches ouvertes dans un travail terminé" else "" end)
    end'
}

mode=text
case "${1:-}" in
  --json|--priority|--write-index|--check|--sources|--fleet|--selftest) mode="${1#--}"; shift ;;
esac
if [[ "$mode" == selftest ]]; then
  # L'autotest est tenu dans le checkout de cothon, hors du paquet installé.
  st="$(cd "$(dirname "$0")"/../../.. 2>/dev/null && pwd)/scripts/test/work-status.test.sh"
  [[ -f "$st" ]] || { printf '%s : --selftest demande un checkout de cothon (autotest absent : %s)\n' work-status "$st" >&2; exit 2; }
  exec bash "$st"
fi
if [[ "$mode" == fleet ]]; then
  list=${COTHON_PROJECTS:-$HOME/.config/cothon/projets.txt}
  [[ -r "$list" ]] || { printf 'Liste de la flotte introuvable : %s\n' "$list" >&2; exit 2; }
  rc=0
  # check-docs.sh vient de l'appelant (la CLI cothon) : periple ne lit pas le reste du paquet par un chemin.
  docs_check=${COTHON_DOCS_CHECK:-}
  while IFS= read -r p || [[ -n "$p" ]]; do
    p=$(sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/ \[[^]]{1,30}\]$//; s/^\? +//' <<< "$p")
    [[ -n "$p" && "$p" != \#* ]] || continue
    p="${p/#\~/$HOME}"
    printf '\n%s\n' "$p"
    if [[ -d "$p" ]]; then
      where="$p : "
      status_json "$p" | render text
      if [[ ! -f "$p/AGENTS.md" ]]; then :
      elif [[ -n "$docs_check" && -f "$docs_check" ]]; then
        count=$(cd "$p" && bash "$docs_check" --unchecked-rules | awk 'END { print NR }')
        printf 'Règles sans check dans AGENTS.md : %s\n' "$count"
      else
        printf 'Règles sans check dans AGENTS.md : inconnu (COTHON_DOCS_CHECK absent)\n'
      fi
    else
      printf 'Projet introuvable\n'; rc=1
    fi
  done < "$list"
  exit "$rc"
fi
project=${1:-.}
[[ $# -le 1 && -d "$project" ]] || { printf 'Usage : %s [--json|--priority|--write-index|--check|--sources] [projet]\n' "$0" >&2; exit 2; }
case "$mode" in
  json) status_json "$project" ;;
  sources) sources "$project" ;;
  text|priority) status_json "$project" | render "$mode" ;;
  write-index|check)
    index="$project/docs/specs/README.md"
    content=$(status_json "$project" | render index)
    if [[ "$mode" == check ]]; then
      diff -u "$index" <(printf '%s\n' "$content")
    else
      (
        folder=$(dirname "$index")
        # Un lien symbolique écrirait l'index hors du projet : mêmes refus que cothon-specs.sh, avant toute écriture.
        [[ ! -L "$project/docs" && ! -L "$folder" && ! -L "$index" ]] \
          || { printf 'Index invalide : docs, docs/specs ou README.md est un lien symbolique : %s\n' "$index" >&2; exit 2; }
        mkdir -p "$folder"
        [[ ! -d "$index" ]] || { printf 'Index invalide : %s\n' "$index" >&2; exit 2; }
        tmp=$(mktemp "$folder/.work-index.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        printf '%s\n' "$content" > "$tmp"
        mv -f "$tmp" "$index"
      )
    fi ;;
esac

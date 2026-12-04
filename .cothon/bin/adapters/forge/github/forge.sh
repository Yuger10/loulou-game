#!/usr/bin/env bash
# Adaptateur GitHub du port forge (contrat : docs/reference/port-forge.md, ADR 0024), par la CLI gh.
# Lancé par scripts/forge.sh depuis le dossier du projet. Lecture seule, sauf pr-create, status-set, var-set,
# label-add, merge, issue-create et ci-dispatch. API REST seulement pour les opérations de ship (GraphQL est refusé dans une session cloud).
# Usage : bash forge.sh prs <open|closed|all> <limite> <champs,…>
#         bash forge.sh issues <étiquette> <limite>
#         bash forge.sh repo
#         bash forge.sh info
#         bash forge.sh pr-create <base> <branche> <titre> <fichier du corps>
#         bash forge.sh status-set <sha> <contexte> <état> <description>
#         bash forge.sh var-get <nom> | var-set <nom> <valeur|->
#         bash forge.sh billing <année> <mois> | ci-usage <depuis> <jusqu'à> [<runs connus>] | rates
#         bash forge.sh pr <n> | label-events <n> | pushes <branche>
#         bash forge.sh label-add <n> <label> | merge <n> <merge|squash|rebase> <tête>
#         bash forge.sh pr-for-branch <branche>
#         bash forge.sh --selftest
#         bash forge.sh commit-checks <sha> | issues-search <titre> [<label>] | issue-create <titre> <fichier> <label>
#         bash forge.sh ci-dispatch <workflow> <branche>
# Sortie : du JSON sur stdout. Code : 0 lu (ou PR ouverte), 2 bloqué (gh absent ou en échec, argument refusé).
set -uo pipefail

FIELDS="number title url body author state isDraft createdAt updatedAt mergedAt closedAt labels files reviews reviewDecision checks headRefName"
blocked() { printf 'forge github : BLOQUÉ : %s\n' "$1" >&2; exit 2; }

prs() {
  (( $# == 3 )) || blocked "prs attend <état> <limite> <champs>"
  [[ "$1" =~ ^(open|closed|all)$ ]] || blocked "état inconnu '$1'"
  [[ "$2" =~ ^[1-9][0-9]*$ ]] || blocked "limite invalide '$2'"
  local f gh_fields=() checks=false
  IFS=, read -ra want <<< "$3"
  (( ${#want[@]} )) || blocked "aucun champ demandé"
  for f in "${want[@]}"; do
    [[ " $FIELDS " == *" $f "* ]] || blocked "champ hors contrat '$f'"
    if [[ "$f" == checks ]]; then checks=true; gh_fields+=(statusCheckRollup); else gh_fields+=("$f"); fi
  done
  local data
  data=$(IFS=,; gh pr list --state "$1" --limit "$2" --json "${gh_fields[*]}") || blocked "gh pr list a échoué"
  # checks : état agrégé des contrôles de la PR (green, red, running, none).
  jq -c --argjson checks "$checks" '
    def agg: [.statusCheckRollup[]? | [.conclusion, .state, .status] | map(select(. != null and . != ""))] as $c |
      if ($c | length) == 0 then "none"
      elif any($c[]; any(.[]; IN("FAILURE", "ERROR", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED"))) then "red"
      elif any($c[]; any(.[]; IN("PENDING", "QUEUED", "IN_PROGRESS", "EXPECTED", "WAITING"))) then "running"
      else "green" end;
    map(if $checks then .checks = agg else . end | del(.statusCheckRollup))' <<< "$data" || blocked "JSON de gh inattendu"
}

issues() {
  (( $# == 2 )) || blocked "issues attend <étiquette> <limite>"
  [[ "$2" =~ ^[1-9][0-9]*$ ]] || blocked "limite invalide '$2'"
  gh issue list --state open --label "$1" --limit "$2" --json number,title,url || blocked "gh issue list a échoué"
}

# propriétaire/dépôt du remote origin s'il est sur github.com (alias SSH compris) ; échec sinon.
origin_slug() {
  local url; url=$(git remote get-url origin 2>/dev/null)
  [[ "${url%/}" =~ github\.com[:/]([^/]+/[^/]+)$ ]] || return 1
  printf '%s' "${BASH_REMATCH[1]%.git}"
}

# Réglages du dépôt : null si le remote origin n'est pas sur github.com, 10 s au plus.
repo() {
  local slug v
  slug=$(origin_slug) || { echo '{"deleteBranchOnMerge":null,"owner":null}'; return 0; }
  # macOS n'a pas timeout ; un tableau vide sous set -u casse bash 3.2 : pas de tableau.
  if command -v timeout >/dev/null 2>&1; then v=$(timeout 10 gh api "repos/$slug" --jq .delete_branch_on_merge 2>/dev/null)
  else v=$(gh api "repos/$slug" --jq .delete_branch_on_merge 2>/dev/null); fi || blocked "gh api a échoué"
  [[ "$v" == true || "$v" == false ]] || v=null
  jq -cn --argjson v "$v" --arg o "${slug%%/*}" '{deleteBranchOnMerge: $v, owner: $o}'
}

# Ouvre une PR de <branche> vers <base> ; rend {number, url}.
pr_create() {
  (( $# == 4 )) || blocked "pr-create attend <base> <branche> <titre> <fichier du corps>"
  [[ -r "$4" ]] || blocked "corps illisible : $4"
  local url slug
  # Dépôt d'origin nommé : sans --repo, gh choisirait un remote upstream (fork) s'il y en a un.
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  url=$(gh pr create --repo "$slug" --base "$1" --head "$2" --title "$3" --body-file "$4") || blocked "gh pr create a échoué"
  url=$(tail -1 <<< "$url")
  [[ "$url" =~ /pull/([0-9]+)$ ]] || blocked "URL de PR inattendue : $url"
  jq -cn --argjson n "${BASH_REMATCH[1]}" --arg u "$url" '{number: $n, url: $u}'
}

# Statut de commit (API REST des statuts, hors Actions) ; rend {state, context}.
status_set() {
  (( $# == 4 )) || blocked "status-set attend <sha> <contexte> <état> <description>"
  [[ "$1" =~ ^[0-9a-f]{40}$ ]] || blocked "sha invalide '$1'"
  [[ "$2" =~ ^[A-Za-z0-9._/-]+$ ]] || blocked "contexte invalide '$2'"
  [[ "$3" =~ ^(success|failure|error|pending)$ ]] || blocked "état inconnu '$3'"
  (( ${#4} <= 140 )) || blocked "description de plus de 140 caractères"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  gh api -X POST "repos/$slug/statuses/$1" -f "state=$3" -f "context=$2" -f "description=$4" \
    --jq '{state, context}' || blocked "gh api statuses a échoué"
}

# Tarifs des runners (spec check-local, D7), lus le 2026-12-03 sur
# docs.github.com/en/billing/concepts/product-billing/github-actions : dollars la minute ; base = Linux 2 cœurs.
# runners : motif du premier label du job ; skus : motif du SKU de la facturation. Le premier motif qui
# correspond gagne (casse ignorée) ; self-hosted ne coûte rien.
RATES='{"date":"2026-12-03","source":"https://docs.github.com/en/billing/concepts/product-billing/github-actions","base":0.006,
"runners":[{"match":"^self-hosted$","price":0},{"match":"^ubuntu-slim","price":0.002},{"match":"^(ubuntu|linux)","price":0.006},
{"match":"^windows","price":0.01},{"match":"^macos","price":0.062}],
"skus":[{"match":"slim|1.?core","price":0.002},{"match":"macos","price":0.062},{"match":"windows","price":0.01},{"match":"linux","price":0.006}]}'

# Variable de dépôt (API des variables d'Actions) : sa valeur en chaîne JSON, null si absente (404).
var_get() {
  (( $# == 1 )) && [[ "$1" =~ ^[A-Z][A-Z0-9_]*$ ]] || blocked "var-get attend <nom> (majuscules, chiffres, _)"
  local slug v err
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  err=$(mktemp) || blocked "mktemp"
  if v=$(gh api "repos/$slug/actions/variables/$1" --jq .value 2>"$err"); then
    rm -f "$err"; jq -cn --arg v "$v" '$v'; return 0
  fi
  grep -q 'HTTP 404' "$err" && { rm -f "$err"; echo null; return 0; }
  cat "$err" >&2; rm -f "$err"; blocked "gh api variables a échoué"
}

# Pose (PATCH, POST si absente) ou supprime (« - ») une variable de dépôt ; rend {name, value}.
var_set() {
  (( $# == 2 )) && [[ "$1" =~ ^[A-Z][A-Z0-9_]*$ ]] || blocked "var-set attend <nom> <valeur|->"
  [[ "$2" =~ ^[A-Za-z0-9._-]+$ ]] || blocked "valeur refusée '$2'"
  local slug err
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  err=$(mktemp) || blocked "mktemp"
  if [[ "$2" == - ]]; then
    gh api -X DELETE "repos/$slug/actions/variables/$1" >/dev/null 2>"$err" || grep -q 'HTTP 404' "$err"       || { cat "$err" >&2; rm -f "$err"; blocked "gh api variables (DELETE) a échoué"; }
  elif ! gh api -X PATCH "repos/$slug/actions/variables/$1" -f "name=$1" -f "value=$2" >/dev/null 2>"$err"; then
    grep -q 'HTTP 404' "$err" && gh api -X POST "repos/$slug/actions/variables" -f "name=$1" -f "value=$2" >/dev/null 2>"$err"       || { cat "$err" >&2; rm -f "$err"; blocked "gh api variables a échoué"; }
  fi
  rm -f "$err"
  jq -cn --arg n "$1" --arg v "$2" '{name: $n, value: $v}'
}

# Usage d'Actions du compte qui possède le dépôt, en minutes par dépôt et SKU ; null si la facturation est
# illisible (jeton sans la permission « Plan », session bornée au dépôt) : le consommateur se replie.
billing() {
  (( $# == 2 )) && [[ "$1" =~ ^[0-9]{4}$ && "$2" =~ ^(0?[1-9]|1[0-2])$ ]] || blocked "billing attend <année> <mois>"
  local slug owner data=""
  slug=$(origin_slug) || { echo null; return 0; }
  owner=${slug%%/*}
  local err code
  err=$(mktemp) || blocked "mktemp"
  # Refusée (le plus souvent un jeton sans le scope user : 404) : null, la raison et la commande sur stderr ;
  # la commande ouvre une connexion interactive, à lancer par l'humain, jamais ici.
  data=$(gh api "users/$owner/settings/billing/usage?year=$1&month=$((10#$2))" 2>/dev/null) \
    || data=$(gh api "organizations/$owner/settings/billing/usage?year=$1&month=$((10#$2))" 2> "$err") \
    || { code=$(grep -oE 'HTTP [0-9]+' "$err" | head -1); printf 'forge github : facturation illisible (%s) ; si le jeton n'"'"'a pas le scope user, « gh auth refresh -h github.com -s user » permettrait de la lire (à lancer par l'"'"'humain)\n' \
           "${code:-refusée}" >&2
         rm -f "$err"; echo null; return 0; }
  rm -f "$err"
  jq -c --arg slug "$slug" '[.usageItems[]? | select((.product // "" | ascii_downcase) == "actions"
      and (.unitType // "" | ascii_downcase | test("minute")))]
    | group_by([.repositoryName, .sku])
    | map({repo: .[0].repositoryName, sku: .[0].sku, quantity: (map(.quantity) | add), unit: "minutes",
           self: (.[0].repositoryName == $slug or .[0].repositoryName == ($slug | split("/")[1]))})' <<< "$data"     || { echo null; return 0; }
}

# Jobs des runs créés entre <depuis> et <jusqu'à> (AAAA-MM-JJ), tous essais compris. Un run « <id>.<essai> »
# listé dans <runs connus> et terminé n'est pas relu. Un job qui n'a jamais eu de runner a started null.
# Les runs à lire le sont en parallèle, COTHON_FORGE_JOBS à la fois (8 par défaut), et rendus dans l'ordre de la liste.
ci_usage() {
  (( $# == 2 || $# == 3 )) || blocked "ci-usage attend <depuis> <jusqu'à> [<runs connus>]"
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && "$2" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || blocked "dates attendues en AAAA-MM-JJ"
  local slug known="${3:-}" id err runs d n=0 par="${COTHON_FORGE_JOBS:-8}" i xrc
  [[ -z "$known" || -r "$known" ]] || blocked "runs connus illisibles : $known"
  [[ "$par" =~ ^[1-9][0-9]*$ ]] || blocked "COTHON_FORGE_JOBS invalide '$par'"
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  runs=$(gh api --paginate "repos/$slug/actions/runs?created=$1..$2&per_page=100" \
    --jq '.workflow_runs[] | [.id, .run_attempt, .name, .status] | @tsv') || blocked "gh api actions/runs a échoué"
  d=$(mktemp -d "${TMPDIR:-/tmp}/forge-usage.XXXXXX") || blocked "mktemp"
  # Une ligne par run à lire : <n> <id> <clé> <workflow>, lue par chaque tâche dans ce fichier (noms à espaces).
  # Runs connus et terminés écartés en un seul awk (pas un processus par run).
  [[ -n "$known" ]] || known=/dev/null
  printf '%s\n' "$runs" | awk -F'\t' 'FILENAME == ARGV[1] { k[$0] = 1; next }
    $1 != "" { key = $1 "." $2; if ($4 == "completed" && (key in k)) next; print ++n "\t" $1 "\t" key "\t" $3 }' \
    "$known" - > "$d/runs" || { rm -rf "$d"; blocked "liste des runs illisible"; }
  n=$(awk 'END { print NR }' "$d/runs")
  if (( n )); then
    # Chaque tâche écrit <n>.json (par un fichier temporaire, renommé au succès) ou <n>.ko avec l'erreur de gh.
    # shellcheck disable=SC2016
    seq 1 "$n" | xargs -P "$par" -I{} bash -c 'set -o pipefail
      IFS=$'"'"'\t'"'"' read -r _ id key name < <(sed -n "$1p" "$2/runs")
      if gh api --paginate "repos/$3/actions/runs/$id/jobs?filter=all&per_page=100" \
        --jq ".jobs[] | {name, labels, runner_name, started_at, completed_at, conclusion}" 2> "$2/$1.err" \
        | jq -c --arg k "$key" --arg r "$3" --arg w "$name" \
          "{run: \$k, repo: \$r, workflow: \$w, job: .name, runner: (.labels[0] // \"\"),
            started: (if (.runner_name // \"\") == \"\" then null else .started_at end), completed: .completed_at,
            conclusion}" > "$2/$1.tmp"
      then mv "$2/$1.tmp" "$2/$1.json"
      else printf "%s\t%s\n" "$id" "$(head -1 "$2/$1.err")" > "$2/$1.ko"; fi' _ {} "$d" "$slug"
    xrc=$?
    for (( i = 1; i <= n; i++ )); do
      if [[ -f "$d/$i.ko" ]]; then
        IFS=$'\t' read -r id err < "$d/$i.ko"; rm -rf "$d"
        blocked "gh api jobs du run $id a échoué${err:+ : $err}"
      fi
    done
    for (( i = 1; i <= n; i++ )); do
      [[ -f "$d/$i.json" ]] || { id=$(sed -n "${i}p" "$d/runs" | cut -f2); rm -rf "$d"; blocked "jobs du run $id non lus (xargs, sortie $xrc)"; }
    done
    (( xrc == 0 )) || { rm -rf "$d"; blocked "jobs des runs non lus (xargs, sortie $xrc)"; }
  fi
  # Un seul cat pour tous les résultats, dans l'ordre de la liste (seq 1 0 du BSD compte à rebours : n nul à part).
  (( n )) || { rm -rf "$d"; echo '[]'; return 0; }
  # Noms relatifs, depuis $d : un TMPDIR à espace, « | » ou « & » ne casse ni sed ni xargs.
  (cd "$d" && seq 1 "$n" | sed 's/$/.json/' | xargs cat) | jq -cs . || { rm -rf "$d"; blocked "JSON de gh inattendu"; }
  rm -rf "$d"
}

# Contrôles et statuts d'un commit : [{name, app, state, at, id, workflow}], state parmi green, red, running, skipped
# (sauté, neutre ou périmé : jamais vert) ; app : l'application du check run, null pour un statut de commit (qu'un
# jeton peut poser) ; workflow : chemin du workflow dont le check run est un job (l'id d'un job Actions est celui de
# son check run : un appel actions/runs par tête, puis un appel jobs par run de workflow), null sinon ou pour un
# statut. details_url et check_suite ne prouvent rien : un check run créé par l'API les choisit. Un contrôle relancé
# (même workflow, même nom, même application) n'est rendu qu'une fois : le run le plus récent, par completed_at (at)
# puis id, un run en cours (at nul) étant le plus récent. Jamais dédupliqués : un check run sans workflow, et un
# groupe dont un at dépasse maintenant plus 5 min (date suspecte) ; tous leurs runs restent. Partagé par pr
# (checkRuns) et commit-checks.
check_runs() {
  local slug=$1 sha=$2 d runs id path ok=1
  d=$(mktemp -d) || blocked "mktemp"
  gh api "repos/$slug/commits/$sha/check-runs?per_page=100" > "$d/r" || { rm -rf "$d"; blocked "gh api check-runs a échoué"; }
  gh api "repos/$slug/commits/$sha/status" > "$d/s" || { rm -rf "$d"; blocked "gh api status a échoué"; }
  # Jobs des runs de workflow de la tête, {id, path} ; échec fermé : une liste illisible n'en rattache aucun, donc
  # aucun check run n'est dédupliqué (avis sur stderr, sortie inchangée).
  : > "$d/j"
  if gh api --paginate "repos/$slug/actions/runs?head_sha=$sha&per_page=100" > "$d/w" 2>/dev/null \
    && runs=$(jq -r '.workflow_runs[]? | select((.id | type) == "number" and (.path | type) == "string" and .path != "")
      | "\(.id)\t\(.path)"' "$d/w" 2>/dev/null); then
    while IFS=$'\t' read -r id path; do
      [[ -n "$id" ]] || continue
      gh api --paginate "repos/$slug/actions/runs/$id/jobs?filter=all&per_page=100" > "$d/jr" 2>/dev/null \
        && jq -c --arg p "$path" '.jobs[]? | select(.id | type == "number") | {id, path: $p}' "$d/jr" >> "$d/j" 2>/dev/null \
        || { ok=0; break; }
    done <<< "$runs"
  else
    ok=0
  fi
  if (( ! ok )); then
    : > "$d/j"
    echo "forge github : liste des runs de workflow illisible : contrôles relancés non dédupliqués" >&2
  fi
  jq -cn --slurpfile R "$d/r" --slurpfile S "$d/s" --slurpfile J "$d/j" '$R[0] as $r | $S[0] as $s |
    ($J | map({key: (.id | tostring), value: .path}) | from_entries) as $job |
    (now + 300) as $lim |
    def wf: $job[(.id // 0 | tostring)] // null;
    def suspect: .at != null and ((try (.at | fromdateiso8601) catch 1e18) > $lim);
    ([$r.check_runs[]? | {name, app: (.app.slug // null), state: (if .status != "completed" then "running"
        elif .conclusion == "success" then "green"
        elif (.conclusion | IN("skipped", "neutral", "stale")) then "skipped" else "red" end),
        at: (if .status != "completed" then null else .completed_at end), id: (.id // 0), workflow: wf}]
      | to_entries | map(.value + {i: .key})
      | map(select(.workflow == null)) + [map(select(.workflow != null)) | group_by([.workflow, .name, .app])[]
        | if any(.[]; suspect) then .[] else max_by([(.at // "9999-12-31T23:59:59Z"), .id]) end]
      | sort_by(.i) | map(del(.i)))
    + [$s.statuses[]? | {name: .context, app: null, state: (if .state == "success" then "green"
        elif .state == "pending" then "running" else "red" end), at: (.updated_at // null), id: (.id // 0), workflow: null}]' \
    || { rm -rf "$d"; blocked "JSON de gh inattendu"; }
  rm -rf "$d"
}

num() { [[ "${1:-}" =~ ^[1-9][0-9]*$ ]] || blocked "numéro de PR invalide '${1:-}'"; }

# Une PR (spec check-local, contrats) : labels en chaînes ; checkRuns : contrôles et statuts de la tête, chacun
# green, red, running ou skipped (sauté, neutre : jamais vert) ; checks : l'état agrégé, comme prs.
pr() {
  (( $# == 1 )) || blocked "pr attend <n>"; num "$1"
  local slug head
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  # Réponses passées à jq par des fichiers : un corps de PR peut dépasser la limite d'un argument.
  PR_TMP=$(mktemp -d) || blocked "mktemp"
  trap 'rm -rf "$PR_TMP"' EXIT
  local d=$PR_TMP
  gh api "repos/$slug/pulls/$1" > "$d/p" || blocked "gh api pulls/$1 a échoué"
  head=$(jq -er '.head.sha | select(test("^[0-9a-f]{40}$"))' "$d/p") || blocked "tête de la PR $1 illisible"
  check_runs "$slug" "$head" > "$d/c" || exit 2
  jq -cn --slurpfile P "$d/p" --slurpfile C "$d/c" '$P[0] as $p | $C[0] as $cr
    | {number: $p.number, state: (if $p.merged then "MERGED" elif $p.state == "open" then "OPEN" else "CLOSED" end),
       isDraft: ($p.draft // false), base: {ref: $p.base.ref, sha: $p.base.sha}, head: {ref: $p.head.ref, sha: $p.head.sha},
       labels: [$p.labels[]?.name],
       checks: (if ($cr | length) == 0 then "none" elif any($cr[]; .state == "red") then "red"
         elif any($cr[]; .state == "running") then "running" else "green" end),
       checkRuns: $cr, mergedAt: $p.merged_at, mergeCommit: (if $p.merged then $p.merge_commit_sha else null end)}' \
    || blocked "JSON de gh inattendu"
}

# Événements labeled et unlabeled de la PR, toutes pages ; viaApp : l'application qui a agi, ou null (D14).
label_events() {
  (( $# == 1 )) || blocked "label-events attend <n>"; num "$1"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  { gh api --paginate "repos/$slug/issues/$1/events?per_page=100" || blocked "gh api events a échoué"; } \
    | jq -cs 'add // [] | map(select(.event == "labeled" or .event == "unlabeled")
        | {event, label: .label.name, actor: .actor.login, viaApp: (.performed_via_github_app.slug // null), at: .created_at, id})' \
    || blocked "JSON de gh inattendu"
}

# Pushes sur une branche, par l'API d'activité (horodatage serveur, D15) : push, force_push et création de la
# branche, qui porte son premier push.
pushes() {
  (( $# == 1 )) && [[ "$1" =~ ^[A-Za-z0-9._/-]+$ ]] || blocked "pushes attend <branche>"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  { gh api --paginate "repos/$slug/activity?ref=refs/heads/$1&per_page=100" || blocked "gh api activity a échoué"; } \
    | jq -cs 'add // [] | map(select(.activity_type | IN("push", "force_push", "branch_creation"))
        | {kind: .activity_type, before, after, actor: .actor.login, at: .timestamp})' \
    || blocked "JSON de gh inattendu"
}

# PR ouverte de la branche (spec check-local, critère 8) : {number}, ou null ; branche du dépôt d'origin.
# Sans PR ouverte : null et sortie 0 (jq sans -e, qui faisait de null une erreur).
pr_for_branch() {
  (( $# == 1 )) && [[ "$1" =~ ^[A-Za-z0-9._/-]+$ ]] || blocked "pr-for-branch attend <branche>"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  { gh api "repos/$slug/pulls?head=${slug%%/*}:$1&state=open&per_page=1" || blocked "gh api pulls a échoué"; } \
    | jq -c 'if type == "array" then (.[0] // null | if . == null then null else {number} end) else error end' || blocked "JSON de gh inattendu"
}

# Pose un label sur la PR ; rend {number, label}.
label_add() {
  (( $# == 2 )) || blocked "label-add attend <n> <label>"; num "$1"
  [[ "$2" =~ ^[A-Za-z0-9._:/-]+$ ]] || blocked "label invalide '$2'"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  gh api -X POST "repos/$slug/issues/$1/labels" -f "labels[]=$2" >/dev/null || blocked "gh api labels a échoué"
  jq -cn --argjson n "$1" --arg l "$2" '{number: $n, label: $l}'
}

# Fusionne la PR si sa tête est encore <tête> (la forge refuse sinon) ; ne supprime pas la branche ; rend {sha}.
merge() {
  (( $# == 3 )) || blocked "merge attend <n> <méthode> <tête>"; num "$1"
  [[ "$2" =~ ^(merge|squash|rebase)$ ]] || blocked "méthode inconnue '$2'"
  [[ "$3" =~ ^[0-9a-f]{40}$ ]] || blocked "tête invalide '$3'"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  { gh api -X PUT "repos/$slug/pulls/$1/merge" -f "merge_method=$2" -f "sha=$3" || blocked "gh api merge a échoué (tête déplacée, PR non fusionnable)"; } \
    | jq -ce '{sha} | select(.sha | test("^[0-9a-f]{40}$"))' || blocked "sha de fusion illisible"
}

# Contrôles d'un commit (spec check-local, critère 24 : porte de release).
commit_checks() {
  (( $# == 1 )) && [[ "$1" =~ ^[0-9a-f]{40}$ ]] || blocked "commit-checks attend <sha complet>"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  check_runs "$slug" "$1"
}

# Issues (pas les PR) dont le titre est exactement <titre>, tous états : [{number, title, state, url}]. Avec <label>,
# la liste des issues du label (lue sans délai) ; sans, la recherche, dont l'index peut avoir du retard.
issues_search() {
  (( $# == 1 || $# == 2 )) && [[ -n "$1" ]] || blocked "issues-search attend <titre> [<label>]"
  [[ $# == 1 || "$2" =~ ^[A-Za-z0-9._:/-]+$ ]] || blocked "label invalide '${2:-}'"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  if (( $# == 2 )); then
    { gh api --paginate "repos/$slug/issues?state=all&labels=$2&per_page=100" || blocked "gh api issues a échoué"; } | jq -cs 'add // []'
  else
    { gh api -X GET search/issues -f "q=repo:$slug is:issue in:title \"$1\"" -f per_page=100 || blocked "gh api search a échoué"; } | jq -c '.items // []'
  fi | jq -c --arg t "$1" 'map(select(.title == $t and (has("pull_request") | not)) | {number, title, state, url: .html_url})' \
    || blocked "JSON de gh inattendu"
}

# Ouvre une issue : titre, corps lu dans <fichier>, label ; rend {number, url}.
issue_create() {
  (( $# == 3 )) && [[ -n "$1" ]] || blocked "issue-create attend <titre> <fichier> <label>"
  [[ -r "$2" ]] || blocked "corps illisible : $2"
  [[ "$3" =~ ^[A-Za-z0-9._:/-]+$ ]] || blocked "label invalide '$3'"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  { gh api -X POST "repos/$slug/issues" -f "title=$1" -F "body=@$2" -f "labels[]=$3" || blocked "gh api issues (POST) a échoué"; } \
    | jq -ce '{number, url: .html_url} | select(.number | numbers)' || blocked "réponse de gh inattendue"
}

# Lance un workflow à la main (workflow_dispatch) sur une branche ; rend {workflow, ref}.
ci_dispatch() {
  (( $# == 2 )) || blocked "ci-dispatch attend <workflow> <branche>"
  [[ "$1" =~ ^[A-Za-z0-9._-]+\.ya?ml$ ]] || blocked "workflow invalide '$1' (nom de fichier .yml)"
  [[ "$2" =~ ^[A-Za-z0-9._/-]+$ ]] || blocked "branche invalide '$2'"
  local slug
  slug=$(origin_slug) || blocked "le remote origin n'est pas sur github.com"
  gh api -X POST "repos/$slug/actions/workflows/$1/dispatches" -f "ref=$2" >/dev/null || blocked "gh api dispatches a échoué"
  jq -cn --arg w "$1" --arg r "$2" '{workflow: $w, ref: $r}'
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/forge-github.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' "forge github" >&2; exit 2; }
  exec bash "$st"
fi
case "${1:-}" in
  prs|issues|repo|pr-create|status-set|var-get|var-set|billing|ci-usage|pr|label-events|pushes|label-add|merge|pr-for-branch|commit-checks|issues-search|issue-create|ci-dispatch) command -v gh >/dev/null || blocked "gh absent"; command -v jq >/dev/null || blocked "jq absent"
    op="${1//-/_}"; shift; "$op" "$@" ;;
  rates) (( $# == 1 )) || blocked "rates ne prend pas d'argument"; jq -c . <<< "$RATES" ;;
  info) echo '{"adapter":"github","tool":"gh","pr_view_command":"gh pr view {n} --web","clone_url":"https://github.com/{repo}.git"}' ;;
  *) blocked "opération inconnue '${1:-}'" ;;
esac

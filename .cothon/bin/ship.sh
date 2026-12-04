#!/usr/bin/env bash
# Fusion d'une PR, porte de déploiement et audit (spec check-local, critères 14 à 20). Référence : usage, conditions,
# déclarations, fichiers lus sur la base et sorties dans docs/reference/check-local.md.
# Ports, par les scripts posés à côté : forge.sh (ou COTHON_FORGE), ci.sh, proof.sh (ou COTHON_PROOF, liste de l'audit) ;
# approval.sh (ou COTHON_APPROVAL ; contrat : docs/reference/port-approval.md) ;
# attest.sh vérifie la preuve et signe, publie et relit la trace, aucun autre script ne les lit ni ne les écrit.
# Usage : bash ship.sh <n> [--dry-run] | verify <sha> [--base <ref>] [--no-fetch] | --audit [<depuis>] [--last <n>]
#         [--open-issue] | --selftest. Sortie : 0 fait ou en règle, 1 refusée ou hors règle, 2 bloqué.
set -uo pipefail

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
HERE="$(dirname "$SELF")"
CLEAN=()
SHIP_REL=""
trap '(( ${#CLEAN[@]} )) && rm -rf "${CLEAN[@]}"' EXIT
COTHON_MD="${COTHON_MD:-docs/factory/COTHON.md}"
FULL_LABEL=ci:full
AUDIT_LABEL=cothon:audit
AUDIT_DEFAULT=20

blocked() { printf 'ship : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
say() { printf 'ship : %s\n' "$1" >&2; }
forge() { bash "${COTHON_FORGE:-$HERE/forge.sh}" "$@"; }
attest() { bash "$HERE/attest.sh" "$@"; }
proof() { bash "${COTHON_PROOF:-$HERE/proof.sh}" "$@"; }
approval() { bash "${COTHON_APPROVAL:-$HERE/approval.sh}" "$@"; }
# Voisins exigés : attest.sh, ci.sh, les ports proof et approval.
neighbours() {
  local r; for r in attest.sh ci.sh; do [[ -f "$HERE/$r" ]] || blocked "$r absent de $HERE (preset bin/${r%.sh})"; done
  [[ -f "${COTHON_PROOF:-$HERE/proof.sh}" ]] || blocked "proof.sh absent de $HERE (preset bin/proof)"
  [[ -f "${COTHON_APPROVAL:-$HERE/approval.sh}" ]] || blocked "approval.sh absent de $HERE (preset bin/approval)"
}
# approval_json <forme> <opération> [arguments] : « Forme exigée » de docs/reference/port-approval.md, sinon sortie 2.
AJQ='def D: test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$");
  def R: (.reasons | type == "array" and all(.[]; type == "string" and length <= 1024));'
F_INFO='type == "object" and keys == ["adapter", "grant", "request"] and all(.[]; type == "string" and length > 0 and length <= 200)'
F_REQUEST='type == "object" and keys == ["number", "requested"] and .number == $n and (.requested | type == "boolean")'
F_STATUS='type == "object" and keys == ["approval", "approved", "reasons"] and R and ((.approved == true and .reasons == []
  and (.approval | type == "object" and keys == ["actor", "approved_head", "at", "id", "patch_id"] and (.actor | type == "string" and length > 0 and length <= 100)
  and (.at | type == "string" and D) and (.id | type | IN("string", "number"))
  and (.approved_head | type == "string" and test("^[0-9a-f]{40}$")) and (.patch_id | type == "string" and test("^[0-9a-f]{40}$")))) or (.approved == false and (.reasons | length > 0) and .approval == null))'
F_VERIFY='type == "object" and keys == ["reasons", "valid"] and R and ((.valid == true and .reasons == []) or (.valid == false and (.reasons | length > 0)))'
approval_json() {
  local f=$1 op=$2 out rc n=0; shift
  [[ "${2:-}" =~ ^[1-9][0-9]{0,9}$ ]] && n=$2
  out=$(approval "$@"); rc=$?
  (( rc == 0 )) && (( $(printf '%s' "$out" | wc -c) <= 65536 )) \
    && out=$(jq -ces --argjson n "$n" "$AJQ select(length == 1 and (.[0] | $f)) | .[0]" <<< "$out" 2>/dev/null) \
    || blocked "$op du port approval illisible ou bloquée (sortie $rc)"
  printf '%s' "$out"
}
decl() { sed -n "s/^$1[[:space:]]*:[[:space:]]*//p" "$COTHON_MD" 2>/dev/null | head -1 | sed 's/[[:space:]]*$//'; }
short() { printf '%s' "${1:0:7}"; }

# Lignes d'un fichier de la base, sans commentaire ni ligne vide.
base_lines() { git show "$1:$2" 2>/dev/null | sed 's/[[:space:]]*#.*$//; s/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$'; }

# Branche par défaut d'origin. Sans origin/HEAD (worktree, clone partiel) : lue sur origin, sans rien écrire en local.
default_branch() {
  local defb
  defb=$(git symbolic-ref -q --short refs/remotes/origin/HEAD) \
    || defb=$(git ls-remote --symref origin HEAD 2>/dev/null | sed -n 's|^ref: refs/heads/\([^[:space:]]*\)[[:space:]]*HEAD$|\1|p') \
    || :
  [[ -n "$defb" ]] || blocked "branche par défaut d'origin inconnue (origin/HEAD absent, origin injoignable)"
  printf '%s' "${defb#origin/}"
}

# rel_in_repo : dossier de ce script relatif au dépôt jugé, ou rien (paquet installé ailleurs, qui tourne tel quel).
rel_in_repo() {
  local top
  top=$(git rev-parse --show-toplevel) || return 0
  case "$HERE/" in "$top"/*) printf '%s' "${HERE#"$top"/}" ;; esac
}

# extract_scripts <commit> <dossier> : git archive du dossier et de ce qu'il lit à côté, qui devient HERE ; un fichier
# non suivi posé à côté des scripts du checkout n'est jamais exécuté.
extract_scripts() {
  local c=$1 dir=$2 up a paths root
  up=$(dirname "$dir"); paths=("$dir")
  for a in adapters presets.lock .claude-plugin/plugin.json; do
    [[ "$up" == . ]] || a="$up/$a"
    git cat-file -e "$c:$a" 2>/dev/null && paths+=("$a")
  done
  root=$(mktemp -d "${TMPDIR:-/tmp}/ship-scripts.XXXXXX") || blocked "mktemp"
  CLEAN+=("$root")
  git archive "$c" "${paths[@]}" | tar -x -C "$root" || blocked "scripts de $(short "$(git rev-parse "$c")") impossibles à extraire"
  HERE="$root/$dir"
}

# on_base <arguments> : la fusion ne tourne que depuis la base, scripts extraits (check-local.md, « Fusion par ship »).
on_base() {
  local rel defb tip cmd r env=""
  rel=$(rel_in_repo); [[ -n "$rel" ]] || return 0
  defb=$(default_branch) || exit 2
  git fetch -q --no-tags origin "+refs/heads/$defb:refs/remotes/origin/$defb" 2>/dev/null || blocked "git fetch de $defb impossible"
  tip="refs/remotes/origin/$defb"
  for r in ship.sh attest.sh ci.sh proof.sh approval.sh; do
    git cat-file -e "$tip:$rel/$r" 2>/dev/null || blocked "amorçage : $rel/$r absent de origin/$defb : ship ne tourne que depuis la base, il ne peut pas encore servir (fusion à la main par l'humain)"
  done
  # COTHON_MD hors du défaut : repris devant ship.sh, qui sinon cherche le défaut.
  [[ "$COTHON_MD" == docs/factory/COTHON.md ]] || env="COTHON_MD=$(printf '%q' "$COTHON_MD") "
  cmd="git fetch origin && git switch --detach origin/$defb && ${env}bash $rel/ship.sh $*"
  [[ $(git rev-parse HEAD) == $(git rev-parse "$tip") ]] \
    || blocked "ship ne tourne que depuis un checkout propre de la base : HEAD ($(short "$(git rev-parse HEAD)")) n'est pas origin/$defb ($(short "$(git rev-parse "$tip")")) ; lance : $cmd"
  [[ -z "$(git status --porcelain --untracked-files=no)" ]] \
    || blocked "checkout de la base modifié (fichiers suivis) : ship ne juge qu'avec le code de la base ; remets-le propre, puis lance : $cmd"
  git ls-files --error-unmatch -- "$COTHON_MD" >/dev/null 2>&1 \
    || blocked "COTHON_MD ($COTHON_MD) hors du dépôt ou non suivi : la fusion ne lit que les déclarations de la base"
  SHIP_REL="$rel/ship.sh"
  extract_scripts "$tip" "$rel"
}

# verify_scripts <commit> <commande> : porte et audit jugés par le ship.sh du premier parent et ses voisins
# (check-local.md, « Porte de déploiement ») ; paquet installé hors du dépôt : ses propres voisins.
verify_scripts() {
  local c=$1 what=$2 blob rel me env=""
  blob=$(git hash-object "$SELF") || blocked "ship.sh illisible"
  rel=$(git ls-tree -r --full-tree "$c^1" | awk -v b="$blob" '$2 == "blob" && $3 == b && $4 ~ /(^|\/)ship\.sh$/ { print $4; exit }')
  if [[ -n "$rel" ]]; then
    SHIP_REL=$rel
    extract_scripts "$c^1" "$(dirname "$rel")"
    return 0
  fi
  me=$(rel_in_repo)
  # COTHON_MD hors du défaut : repris devant l'ancien ship.sh, qui sinon cherche le défaut.
  [[ "$COTHON_MD" == docs/factory/COTHON.md ]] || env="COTHON_MD=$(printf '%q' "$COTHON_MD") "
  [[ -z "$me" ]] || blocked "ce ship.sh n'est pas celui du premier parent de $c ; lance : git show \"$c^1:$me/ship.sh\" > \"\${TMPDIR:-/tmp}/ship-porte.sh\" && ${env}bash \"\${TMPDIR:-/tmp}/ship-porte.sh\" $what"
  say "ship.sh hors du dépôt jugé, absent du premier parent : il juge avec ses propres scripts ($HERE)"
}

# full_state <contrôles [{name, state}]> <préfixe> : CI complète = les contrôles du préfixe, au moins un non sauté,
# tous les non sautés verts ; tous sautés : non verte. FULLSTATE reçoit green, absent ou red ; FULLDESC le dit.
full_state() {
  local runs
  runs=$(jq -c --arg p "$2" '[.[]? | select(.name | startswith($p))]' <<< "$1")
  if [[ -z "$2" || $(jq length <<< "$runs") == 0 ]]; then FULLSTATE=absent; FULLDESC="aucun contrôle « $2… » sur la tête"
  elif ! jq -e 'any(.[]; .state != "skipped")' <<< "$runs" >/dev/null; then FULLSTATE=absent; FULLDESC="contrôles « $2… » tous sautés sur la tête"
  elif jq -e 'all(.[]; .state == "green" or .state == "skipped")' <<< "$runs" >/dev/null; then FULLSTATE=green; FULLDESC=verte
  else FULLSTATE=red; FULLDESC=$(jq -r 'map(select(.state != "green" and .state != "skipped") | "\(.name) \(.state)") | join(", ")' <<< "$runs"); fi
}

# light_state <contrôles> <nom> : condition 5 de check-local.md ; rend la raison du refus, ou rien.
light_state() {
  local runs
  runs=$(jq -c --arg p "$2" '[.[]? | select(.name | startswith($p))] as $r
    | [$r[] | select((.state == "skipped" and (.name as $n | any($r[]; .name == $n and .state == "green"))) | not)]' <<< "$1")
  if [[ $(jq length <<< "$runs") == 0 ]]; then printf 'job léger %s absent de la tête' "$2"
  elif ! jq -e 'all(.[]; .state == "green")' <<< "$runs" >/dev/null; then
    printf 'job léger %s non vert sur la tête : %s' "$2" "$(jq -r 'map(select(.state != "green") | "\(.name) \(.state)") | join(", ")' <<< "$runs")"
  fi
}

# ci_runs <PR> <info> : check runs de la tête faits par check_app, un par workflow et nom (les sautés écartés quand un
# vert du même workflow et nom existe, puis le plus récent : at, puis id ; en cours, at nul) ; échec fermé, tous restent si un run n'a ni workflow ni id ou date de plus de 5 min dans le
# futur (check-local.md, condition 3).
ci_runs() {
  local app
  app=$(jq -r '.check_app // empty' <<< "$2")
  [[ -n "$app" ]] || blocked "check_app absent de l'info de l'adaptateur de CI : aucun contrôle ne peut compter"
  jq -c --arg a "$app" '(now + 300) as $lim
    | def sur: (.workflow | type == "string" and . != "") and .id != null
        and (.at == null or ((try (.at | fromdateiso8601) catch 1e18) <= $lim));
    [.checkRuns[]? | select(.app == $a)] | to_entries | map(.value + {i: .key}) | [group_by([.workflow, .name])[]
    | if any(.[]; .state == "green") then map(select(.state != "skipped")) else . end
    | if length > 1 and all(.[]; sur) then max_by([(.at // "9999-12-31T23:59:59Z"), .id]) else .[] end]
    | sort_by(.i) | map(del(.i))' <<< "$1"
}

# mode_complet : 1 si la CI complète juge chaque PR (check-local.md, condition 3 : var-get, sinon déclarations).
mode_complet() {
  local v
  if v=$(forge var-get COTHON_CI_MODE 2>/dev/null) && jq -e 'type == "string" or type == "null"' <<< "$v" >/dev/null 2>&1; then
    [[ $(jq -r '. // ""' <<< "$v") == full ]] && echo 1 || echo 0
  elif [[ "$(decl 'Mode CI')" == complet || "$(decl Holdout)" == oui ]]; then echo 1
  else echo 0; fi
}

do_ship() {
  local n="" dry=0 pr state draft bref href head defb base info full fullstate fulldesc labels has_full
  local vout vrc cause signer proof complet light sens approval method ainfo req st
  local reasons=() rq=() merged msha tmp rec r runs ah sa extra
  while (( $# )); do
    case "$1" in
      --dry-run) dry=1; shift ;;
      *) [[ -z "$n" && "$1" =~ ^[1-9][0-9]*$ ]] || blocked "usage : ship.sh <n> [--dry-run] | verify <sha> | --audit [<depuis>] [--last <n>] [--open-issue]"; n=$1; shift ;;
    esac
  done
  [[ -n "$n" ]] || blocked "usage : ship.sh <n> [--dry-run] | verify <sha> | --audit [<depuis>] [--last <n>] [--open-issue]"
  neighbours
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/ship.XXXXXX") || blocked "mktemp"
  CLEAN+=("$tmp")

  pr=$(forge pr "$n") || blocked "forge injoignable : PR #$n illisible (opération pr)"
  jq -e 'type == "object"' <<< "$pr" >/dev/null 2>&1 || blocked "PR #$n illisible : réponse de la forge inattendue"
  state=$(jq -r '.state' <<< "$pr"); draft=$(jq -r '.isDraft' <<< "$pr")
  bref=$(jq -r '.base.ref' <<< "$pr"); href=$(jq -r '.head.ref' <<< "$pr")
  head=$(jq -er '.head.sha | strings | select(test("^[0-9a-f]{40}$"))' <<< "$pr") || blocked "tête de la PR #$n illisible"
  labels=$(jq -c '.labels // []' <<< "$pr")

  # 1. Ouverte, pas brouillon, base = branche par défaut.
  defb=$(default_branch) || exit 2
  [[ "$state" == OPEN ]] || reasons+=("PR non ouverte (état $state)")
  [[ "$draft" == false ]] || reasons+=("PR en brouillon")
  [[ "$bref" == "$defb" ]] || reasons+=("base $bref : la PR doit viser la branche par défaut $defb")

  # 2. À jour : la base est ancêtre de la tête, après git fetch.
  git fetch -q --no-tags origin "+refs/heads/$defb:refs/remotes/origin/$defb" 2>/dev/null || blocked "git fetch de $defb impossible"
  git fetch -q --no-tags origin "refs/heads/$href" 2>/dev/null || :
  git cat-file -e "$head^{commit}" 2>/dev/null || blocked "tête $head absente après git fetch (branche $href)"
  base="refs/remotes/origin/$defb"
  git merge-base --is-ancestor "$base" "$head" \
    || reasons+=("en retard sur la base : $defb ($(short "$(git rev-parse "$base")")) n'est pas ancêtre de la tête ; intègre $defb puis repousse")

  # CI complète sur la tête : tous les contrôles dont le nom commence par full_job, au moins un, tous verts.
  info=$(bash "$HERE/ci.sh" info) || blocked "info de l'adaptateur de CI illisible (ci.sh info)"
  full=$(jq -r '.full_job // empty' <<< "$info")
  [[ -n "$full" ]] || blocked "full_job absent de l'info de l'adaptateur de CI"
  runs=$(ci_runs "$pr" "$info") || exit 2
  full_state "$runs" "$full"; fullstate=$FULLSTATE; fulldesc=$FULLDESC
  has_full=$(jq -r --arg l "$FULL_LABEL" 'index($l) != null' <<< "$labels")
  complet=$(mode_complet)

  # Job léger vert sur la tête (preuve vérifiée en CI, garde des zones sensibles) ; en mode complet, la CI complète
  # juge chaque PR et le job léger d'un projet est sauté.
  light=$(decl 'Job léger'); [[ -n "$light" ]] || light=$(jq -r '.light_job // empty' <<< "$info")
  [[ -n "$light" ]] || blocked "light_job absent de l'info de l'adaptateur de CI"
  if (( ! complet )); then
    r=$(light_state "$runs" "$light"); [[ -z "$r" ]] || reasons+=("$r")
  fi

  # 3. Preuve valide pour la tête, ou CI complète verte en mode complet (ou avec le label ci:full).
  vout=$(attest verify "$head" --base "$base" --on-origin 2>"$tmp/verr"); vrc=$?
  case "$vrc" in
    0) signer=$(sed -n 's/.*signée par \([^ ]*\) .*/\1/p' <<< "$vout")
       proof=$(jq -cn --arg s "$signer" '{kind: "attest", result: "pass", signer: $s}') ;;
    1) cause=$(sed -n 's/^attest : REFUSÉ : //p' "$tmp/verr" | tail -1)
       if [[ "$fullstate" == green ]] && (( complet )) || [[ "$fullstate" == green && "$has_full" == true ]]; then
         proof='{"kind":"ci","result":"green","signer":null}'
         say "preuve : ${cause:-absente} ; CI complète verte sur la tête, elle la remplace"
       else
         reasons+=("${cause:-preuve absente ou invalide pour la tête}")
         if [[ "$fullstate" == green ]]; then reasons+=("CI complète verte, mais ni « Mode CI : complet » ni label $FULL_LABEL : elle ne remplace pas la preuve")
         else reasons+=("CI complète non verte sur la tête : $fulldesc"); fi
       fi ;;
    *) cat "$tmp/verr" >&2; blocked "vérification de la preuve bloquée (attest.sh verify, sortie $vrc)" ;;
  esac
  # 4. Label ci:full : la CI complète doit être verte, en plus de la preuve.
  [[ "$has_full" == true && "$fullstate" != green ]] && reasons+=("label $FULL_LABEL : CI complète non verte sur la tête : $fulldesc")

  # 5. Zone sensible, liste lue sur la base : approbation demandée, puis jugée par le port approval, avec les
  # approbateurs de la base.
  sens=$(bash "$HERE/ci.sh" sensitive "$base" "$head") || blocked "liste sensible illisible (ci.sh sensitive)"
  approval=null
  if [[ -n "$sens" ]]; then
    say "zone sensible ($(( $(wc -l <<< "$sens") )) chemin(s)) : $(tr '\n' ' ' <<< "$sens" | sed 's/ $//')"
    ainfo=$(approval_json "$F_INFO" info) || exit 2
    req=$(jq -r .request <<< "$ainfo")
    rq=("$n"); (( dry )) && rq+=(--dry-run)
    r=$(approval_json "$F_REQUEST" request "${rq[@]}") || exit 2
    if [[ $(jq -r .requested <<< "$r") == true ]]; then
      if (( dry )); then say "--dry-run : demanderait l'approbation ($req)"; else say "approbation demandée ($req)"; fi
    fi
    base_lines "$base" .cothon/approvers > "$tmp/approvers"
    st=$(approval_json "$F_STATUS" status "$n" "$head" --approvers "$tmp/approvers" --base "$(git rev-parse "$base")") || exit 2
    while IFS= read -r r; do reasons+=("$r"); done < <(jq -r '.reasons[] | gsub("\n"; " ")' <<< "$st")
    approval=$(jq -c .approval <<< "$st")
    # Zone élargie depuis l'approbation (US1.5) : un chemin sensible de la tête que la tête approuvée n'avait pas, liste
    # lue sur la base de chacune, n'a pas été vu par l'humain.
    ah=$(jq -r '.approved_head // empty' <<< "$approval")
    if [[ -n "$ah" && "$ah" != "$head" ]]; then
      sa=$(bash "$HERE/ci.sh" sensitive "$(git merge-base "$base" "$ah")" "$ah") || blocked "liste sensible illisible (ci.sh sensitive)"
      extra=$(comm -13 <(sort <<< "$sa") <(sort <<< "$sens") | grep -v '^$' | tr '\n' ' ' | sed 's/ $//')
      [[ -z "$extra" ]] || reasons+=("zone sensible élargie depuis l'approbation ($extra) : à reposer")
    fi
  fi

  if (( ${#reasons[@]} )); then
    for r in "${reasons[@]}"; do printf 'ship : REFUSÉ : %s\n' "$r" >&2; done
    exit 1
  fi
  # La trace doit pouvoir être signée : sans clé, rien n'est fusionné.
  signer=$(attest signer 2>"$tmp/serr") || { cat "$tmp/serr" >&2; blocked "trace de fusion non signable : rien n'est fusionné"; }
  method=$(decl 'Méthode de fusion'); method=${method:-merge}
  [[ "$method" =~ ^(merge|squash|rebase)$ ]] || blocked "Méthode de fusion illisible : « $method » (merge, squash ou rebase)"
  if (( dry )); then
    say "--dry-run : PR #$n fusionnable par $method à $(short "$head") ; trace signée par $signer ; rien n'est écrit"
    exit 0
  fi

  # 6. Fusion à la tête vérifiée : la forge refuse si elle a bougé.
  merged=$(forge merge "$n" "$method" "$head") || blocked "fusion refusée par la forge (tête déplacée, PR non fusionnable)"
  msha=$(jq -er '.sha | strings | select(test("^[0-9a-f]{40}$"))' <<< "$merged") || blocked "sha de fusion illisible"
  say "PR #$n fusionnée par $method : $msha"
  # L'arbre fusionné doit être celui de la tête prouvée : sinon, ni trace ni statut, l'audit le verra.
  git fetch -q --no-tags origin "+refs/heads/$defb:refs/remotes/origin/$defb" 2>/dev/null || :
  if ! git cat-file -e "$msha^{commit}" 2>/dev/null; then
    blocked "PR #$n fusionnée ($msha), commit de fusion absent après git fetch : arbre non vérifié, aucune trace"
  fi
  if [[ $(git rev-parse "$msha^{tree}") != $(git rev-parse "$head^{tree}") ]]; then
    printf 'ship : REFUSÉ : PR #%s fusionnée (%s) mais la forge a produit un arbre différent de celui de la tête %s : aucune trace, à examiner (revert ou nouvelle fusion)\n' "$n" "$msha" "$(short "$head")" >&2
    exit 1
  fi

  # 7. Trace signée, puis statut.
  rec="$tmp/ship.json"
  jq -cnS --argjson n "$n" --arg b "$defb" --arg m "$msha" --arg h "$head" --arg t "$(git rev-parse "$head^{tree}")" \
    --argjson proof "$proof" --arg cf "$([[ "$fullstate" == green ]] && echo green || echo absent)" \
    --arg sens "$sens" --argjson ap "$approval" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{format: 1, kind: "ship", pr: $n, base_ref: $b, merge_sha: $m, head_sha: $h, tree: $t, proof: $proof,
      ci_full: $cf, sensitive: ($sens | split("\n") | map(select(. != ""))), approval: $ap, merged_at: $at}' > "$rec" \
    || blocked "trace impossible à écrire ; PR #$n déjà fusionnée ($msha)"
  attest publish-ref ship "$msha" "$rec" \
    || blocked "PR #$n fusionnée ($msha), trace ship de $msha non publiée, à publier"
  forge status-set "$msha" cothon/ship success "$(printf 'fusion par ship, %s' "$signer" | cut -c1-140)" >/dev/null \
    || say "statut cothon/ship non posé sur $msha (opération status-set)"

  # Branche supprimée par le réglage du dépôt, jamais par ship ; budget après la fusion, jamais avant.
  [[ "$(forge repo 2>/dev/null | jq -r '.deleteBranchOnMerge' 2>/dev/null)" == false ]] \
    && say "branche $href non supprimée : le réglage du dépôt est désactivé (ship ne la supprime pas)"
  if [[ -f "$HERE/ci-budget.sh" ]]; then
    bash "$HERE/ci-budget.sh" --apply >&2 || say "budget de CI : ci-budget.sh --apply n'est pas passé (non bloquant)"
  fi
  # Audit des derniers commits de la branche par défaut (critère 19), non bloquant.
  ( do_audit --last "$AUDIT_DEFAULT" ) >&2 || say "audit de $defb : commits hors règle ou audit bloqué, voir ci-dessus (non bloquant)"
}

# verify <sha> : porte de déploiement (critères 18 et 20) ; trace relue par attest.sh, puis tout ce qu'elle affirme
# revérifié sur la forge et dans git (check-local.md) : la signature ne remplace aucune vérification.
do_verify() {
  local sha="${1:-}" base="" fetch=1 pass=() json out2 n head pr p2 kind out rc signer info sens appr merged vt va v
  local reasons=() r bases b
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || blocked "usage : ship.sh verify <sha complet> [--base <ref>] [--no-fetch]"
  shift
  while (( $# )); do
    case "$1" in
      --base) (( $# >= 2 )) || blocked "--base attend une référence"; base=$2; shift 2 ;;
      --no-fetch) fetch=0; pass+=(--no-fetch); shift ;;
      *) blocked "argument inconnu : $1" ;;
    esac
  done
  [[ -n "$base" ]] || base="refs/remotes/origin/$(default_branch)" || exit 2
  neighbours
  have() { git cat-file -e "$1^{commit}" 2>/dev/null || { (( fetch )) && git fetch -q --no-tags origin "$1" 2>/dev/null && git cat-file -e "$1^{commit}" 2>/dev/null; }; }
  have "$sha" || blocked "commit $sha absent du dépôt local"
  git rev-parse -q --verify "$sha^1" >/dev/null || blocked "commit $sha sans premier parent : aucune base pour le juger"
  # Signataires lus sur le premier parent (l'état d'avant la fusion), et aussi sur --base quand elle est autre.
  bases=("$sha^1")
  [[ $(git rev-parse -q --verify "$base^{commit}" 2>/dev/null) == $(git rev-parse "$sha^1") ]] || bases+=("$base")
  json=$(attest read-ref ship "$sha" ${pass[@]+"${pass[@]}"} --base "$sha^1") || exit $?
  if (( ${#bases[@]} > 1 )); then attest read-ref ship "$sha" --no-fetch --base "$base" >/dev/null || exit $?; fi
  jq -e --arg s "$sha" '.merge_sha == $s' <<< "$json" >/dev/null || { printf 'ship : REFUSÉ : trace d'"'"'un autre commit que %s\n' "$sha" >&2; exit 1; }
  jq -e --arg t "$(git rev-parse "$sha^{tree}")" '.tree == $t' <<< "$json" >/dev/null \
    || { printf 'ship : REFUSÉ : arbre de la trace différent de celui de %s\n' "$sha" >&2; exit 1; }
  n=$(jq -r '.pr' <<< "$json"); head=$(jq -r '.head_sha' <<< "$json")
  [[ "$n" =~ ^[1-9][0-9]*$ && "$head" =~ ^[0-9a-f]{40}$ ]] || { printf 'ship : REFUSÉ : trace sans pr ni head_sha lisibles\n' >&2; exit 1; }

  # PR fusionnée par ce commit, selon la forge.
  pr=$(forge pr "$n") || blocked "forge injoignable : PR #$n illisible (opération pr)"
  jq -e 'type == "object"' <<< "$pr" >/dev/null 2>&1 || blocked "PR #$n illisible : réponse de la forge inattendue"
  [[ $(jq -r .state <<< "$pr") == MERGED ]] || reasons+=("PR #$n non fusionnée selon la forge (état $(jq -r .state <<< "$pr"))")
  [[ $(jq -r '.mergeCommit // ""' <<< "$pr") == "$sha" ]] \
    || reasons+=("commit de fusion de la PR #$n selon la forge : $(jq -r '.mergeCommit // "aucun"' <<< "$pr"), pas $sha")
  [[ $(jq -r '.head.sha' <<< "$pr") == "$head" ]] \
    || reasons+=("tête de la PR #$n selon la forge : $(short "$(jq -r '.head.sha' <<< "$pr")"), la trace dit $(short "$head")")

  # Tête : second parent (merge), sinon même arbre (squash, rebase).
  if ! have "$head"; then
    reasons+=("tête $head absente du dépôt local")
  else
    # Toujours le même arbre que la tête prouvée ; pour un merge commit, la tête est aussi le second parent.
    [[ $(git rev-parse "$sha^{tree}") == $(git rev-parse "$head^{tree}") ]] \
      || reasons+=("arbre de $(short "$sha") différent de celui de la tête $(short "$head")")
    if p2=$(git rev-parse -q --verify "$sha^2"); then
      [[ "$p2" == "$head" ]] || reasons+=("second parent de $(short "$sha") ($(short "$p2")) différent de la tête $(short "$head")")
    fi

    # Preuve de la tête, ou CI complète verte selon la forge.
    kind=$(jq -r '.proof.kind // empty' <<< "$json")
    case "$kind" in
      attest)
        out=$(attest verify "$head" ${pass[@]+"${pass[@]}"} --base "$sha^1" 2>&1); rc=$?
        if (( rc == 0 && ${#bases[@]} > 1 )); then out2=$(attest verify "$head" --no-fetch --base "$base" 2>&1) || { rc=$?; out=$out2; }; fi
        case "$rc" in
          0) signer=$(sed -n 's/.*signée par \([^ ]*\) .*/\1/p' <<< "$out")
             [[ "$signer" == "$(jq -r '.proof.signer // ""' <<< "$json")" ]] \
               || reasons+=("preuve de la tête signée par $signer, la trace dit $(jq -r '.proof.signer // "personne"' <<< "$json")") ;;
          1) reasons+=("preuve de la tête : $(sed -n 's/^attest : REFUSÉ : //p' <<< "$out" | tail -1)") ;;
          *) printf '%s\n' "$out" >&2; blocked "vérification de la preuve de la tête bloquée (attest.sh verify, sortie $rc)" ;;
        esac ;;
      ci)
        info=$(bash "$HERE/ci.sh" info) || blocked "info de l'adaptateur de CI illisible (ci.sh info)"
        runs=$(ci_runs "$pr" "$info") || exit 2
        full_state "$runs" "$(jq -r '.full_job // empty' <<< "$info")"
        [[ "$FULLSTATE" == green ]] || reasons+=("CI complète de la tête non verte selon la forge : $FULLDESC") ;;
      *) reasons+=("preuve de la trace illisible (proof.kind « $kind »)") ;;
    esac

    # Approbation, si la fusion touche la zone sensible (liste lue sur le premier parent).
    sens=$(bash "$HERE/ci.sh" sensitive "$sha^1" "$head") || blocked "liste sensible illisible (ci.sh sensitive)"
    if [[ -n "$sens" ]]; then
      appr=$(jq -c '.approval // null' <<< "$json")
      if [[ "$appr" == null ]]; then
        reasons+=("zone sensible touchée ($(( $(wc -l <<< "$sens") )) chemin(s)) sans approbation dans la trace")
      else
        # Rejugée par le port approval, approbateurs du premier parent, pushes et retraits jusqu'à la fusion.
        vt=$(mktemp -d "${TMPDIR:-/tmp}/ship-verify.XXXXXX") || blocked "mktemp"; CLEAN+=("$vt")
        printf '%s\n' "$appr" > "$vt/approval.json"
        base_lines "$sha^1" .cothon/approvers > "$vt/approvers"
        merged=$(jq -r '.mergedAt // ""' <<< "$pr")
        va=(verify "$n" "$head" "$vt/approval.json" --approvers "$vt/approvers" --base "$(git rev-parse "$sha^1")")
        [[ -n "$merged" ]] && va+=(--until "$merged")
        v=$(approval_json "$F_VERIFY" "${va[@]}") || exit 2
        while IFS= read -r r; do reasons+=("$r"); done < <(jq -r '.reasons[] | gsub("\n"; " ")' <<< "$v")
        rm -rf "$vt"
      fi
    fi
  fi

  if (( ${#reasons[@]} )); then
    for r in "${reasons[@]}"; do printf 'ship : REFUSÉ : %s\n' "$r" >&2; done
    exit 1
  fi
  printf 'ship : trace valide et fusion vérifiée pour %s (PR #%s)\n' "$sha" "$n"
}

# Issue « fusion hors règle : <sha> », une seule par sha : le titre est cherché d'abord (issues-search).
open_issue() {
  local c=$1 cause=$2 title="fusion hors règle : $1" found f
  found=$(forge issues-search "$title" "$AUDIT_LABEL") || blocked "issues illisibles (opération issues-search)"
  if [[ $(jq 'length' <<< "$found" 2>/dev/null) != 0 ]]; then
    say "issue déjà ouverte pour $(short "$c") : #$(jq -r '.[0].number' <<< "$found")"; return 0
  fi
  f=$(mktemp "${TMPDIR:-/tmp}/ship-issue.XXXXXX") || blocked "mktemp"
  printf 'Le commit `%s` de la branche par défaut n'"'"'a pas de trace de fusion valide (`ship.sh verify`) : %s.\n\nPush direct, fusion par le bouton de la forge, ou preuve refusée. Ce commit ne doit pas être déployé (porte de déploiement). À examiner par l'"'"'humain : revert, ou fusion refaite par ship.\n' "$c" "$cause" > "$f"
  forge issue-create "$title" "$f" "$AUDIT_LABEL" >/dev/null || { rm -f "$f"; blocked "issue non ouverte pour $c (opération issue-create)"; }
  rm -f "$f"
  say "issue ouverte : $title"
}

# --audit [<depuis>] [--last <n>] [--open-issue] (critère 19, check-local.md) : commits sans trace valide sur stdout.
do_audit() {
  local since="" last=0 open=0 defb tip recs all=() list=() c i idx=-1 s bad=0 blk=0 cause out rc r p adir
  adir=$(mktemp -d "${TMPDIR:-/tmp}/ship-audit.XXXXXX") || blocked "mktemp"; CLEAN+=("$adir")
  while (( $# )); do
    case "$1" in
      --last) [[ "${2:-}" =~ ^[1-9][0-9]*$ ]] || blocked "--last attend un nombre"; last=$2; shift 2 ;;
      --open-issue) open=1; shift ;;
      -*) blocked "usage : ship.sh --audit [<depuis>] [--last <n>] [--open-issue]" ;;
      *) [[ -z "$since" ]] || blocked "usage : ship.sh --audit [<depuis>] [--last <n>] [--open-issue]"; since=$1; shift ;;
    esac
  done
  neighbours
  defb=$(default_branch) || exit 2
  git fetch -q --no-tags origin "+refs/heads/$defb:refs/remotes/origin/$defb" 2>/dev/null || blocked "git fetch de $defb impossible"
  tip="refs/remotes/origin/$defb"
  recs=$(proof list ship) || blocked "traces ship d'origin illisibles (port proof, sortie $?)"
  recs=$(jq -r '.[] | strings | select(test("^[0-9a-f]{40}$"))' <<< "$recs") || blocked "liste des traces ship illisible (port proof)"
  while IFS= read -r c; do all+=("$c"); done < <(git rev-list --first-parent "$tip")
  if [[ -n "$since" ]]; then
    s=$(git rev-parse -q --verify "$since^{commit}") || blocked "commit $since introuvable"
    for i in "${!all[@]}"; do [[ "${all[$i]}" == "$s" ]] && { idx=$i; break; }; done
    (( idx >= 0 )) || blocked "$since n'est pas un commit de premier parent de $defb"
  else
    for i in "${!all[@]}"; do grep -qxF "${all[$i]}" <<< "$recs" && idx=$i; done
    if (( idx < 0 )); then
      idx=$(( ${#all[@]} < AUDIT_DEFAULT ? ${#all[@]} - 1 : AUDIT_DEFAULT - 1 ))
      say "aucune trace ship sur origin : audit des $(( idx + 1 )) derniers commits de $defb"
    fi
  fi
  list=("${all[@]:0:idx+1}")
  (( last && last < ${#list[@]} )) && list=("${list[@]:0:last}")
  for c in "${list[@]}"; do
    if ! grep -qxF "$c" <<< "$recs"; then
      cause="aucune trace ship : push direct ou fusion hors de ship"
    else
      # Chaque commit est jugé par le ship.sh de son premier parent (même procédure que la porte), s'il y en a un.
      p=${SHIP_REL:-.cothon/bin/ship.sh}
      if git cat-file -e "$c^1:$p" 2>/dev/null; then
        git show "$c^1:$p" > "$adir/ship.sh" || blocked "ship.sh du premier parent de $(short "$c") illisible"
        out=$(bash "$adir/ship.sh" verify "$c" --base "$tip" 2>&1); rc=$?
      else
        out=$( do_verify "$c" --base "$tip" 2>&1 ); rc=$?
      fi
      case "$rc" in
        0) continue ;;
        1) cause=$(sed -n 's/^ship : REFUSÉ : //p' <<< "$out" | paste -sd ';' - | sed 's/;/ ; /g') ;;
        *) printf '%s\n' "$out" >&2; say "vérification bloquée pour $(short "$c")"; blk=1; continue ;;
      esac
    fi
    bad=$((bad + 1))
    printf 'ship : HORS RÈGLE : %s %s : %s\n' "$(short "$c")" "$(git log -1 --format=%s "$c" | cut -c1-60)" "$cause"
    (( open )) && open_issue "$c" "$cause"
  done
  say "audit de $defb : ${#list[@]} commit(s) vérifié(s), $bad hors règle"
  (( blk )) && blocked "audit incomplet : vérification bloquée pour au moins un commit"
  (( bad == 0 ))
  exit $?
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/ship.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' ship >&2; exit 2; }
  exec bash "$st"
fi
command -v jq >/dev/null || blocked "jq absent"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || blocked "pas un dépôt git"
cd "$(git rev-parse --show-toplevel)" || blocked "racine du dépôt inaccessible"
[[ -f "$COTHON_MD" ]] || blocked "$COTHON_MD absent : cothon n'est pas installé dans ce projet"
# COTHON_FORGE, COTHON_PROOF et COTHON_APPROVAL remplacent les ports forge, proof et approval pour les selftests, dont
# l'origine est un dépôt local. Ailleurs, un faux port ferait passer n'importe quoi : avertissement, et rien d'autre
# qu'un --dry-run de fusion.
[[ -z "${COTHON_PROOF:-}" ]] || say "AVERTISSEMENT : COTHON_PROOF ($COTHON_PROOF) remplace le port proof ; réservé aux selftests"
[[ -z "${COTHON_APPROVAL:-}" ]] || say "AVERTISSEMENT : COTHON_APPROVAL ($COTHON_APPROVAL) remplace le port approval ; réservé aux selftests"
if [[ -n "${COTHON_FORGE:-}${COTHON_PROOF:-}${COTHON_APPROVAL:-}" ]]; then
  [[ -z "${COTHON_FORGE:-}" ]] || say "AVERTISSEMENT : COTHON_FORGE ($COTHON_FORGE) remplace le port forge ; réservé aux selftests"
  url=$(git remote get-url origin 2>/dev/null)
  if ! [[ -n "$url" && ( -d "$url" || "$url" == file://* ) ]]; then
    [[ "${1:-}" != verify && "${1:-}" != --audit && " $* " == *" --dry-run "* ]] \
      || blocked "COTHON_FORGE, COTHON_PROOF ou COTHON_APPROVAL hors d'un selftest (origin ${url:-absent} n'est pas un dépôt local) : ship ne fusionne pas, n'écrit aucune trace et ne juge pas ; --dry-run seulement"
  fi
fi
case "${1:-}" in
  verify)
    # Porte de déploiement : jugée par les scripts du premier parent du commit, jamais par les siens.
    [[ "${2:-}" =~ ^[0-9a-f]{40}$ ]] || blocked "usage : ship.sh verify <sha complet> [--base <ref>] [--no-fetch]"
    git cat-file -e "$2^{commit}" 2>/dev/null || [[ " $* " == *" --no-fetch "* ]] || git fetch -q --no-tags origin "$2" 2>/dev/null || :
    git cat-file -e "$2^{commit}" 2>/dev/null || blocked "commit $2 absent du dépôt local"
    git cat-file -e "$2^1" 2>/dev/null || blocked "commit $2 sans premier parent : aucune base pour le juger"
    verify_scripts "$2" "verify $2"
    shift; do_verify "$@" ;;
  *)
    if [[ "${1:-}" == --audit ]]; then
      # Audit : même procédure que la porte, jugé par le ship.sh du premier parent de la tête de la branche par défaut.
      defb=$(default_branch) || exit 2
      git fetch -q --no-tags origin "+refs/heads/$defb:refs/remotes/origin/$defb" 2>/dev/null || blocked "git fetch de $defb impossible"
      git cat-file -e "refs/remotes/origin/$defb^1" 2>/dev/null || blocked "origin/$defb sans premier parent : aucune base pour l'audit"
      verify_scripts "refs/remotes/origin/$defb" "$*"
      shift; do_audit "$@"
    else on_base "$@"; do_ship "$@"; fi ;;
esac

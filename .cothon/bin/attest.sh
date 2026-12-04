#!/usr/bin/env bash
# Preuve signée du check local (spec check-local, critères 1 à 9 ; référence : docs/reference/check-local.md).
# Port forge (ADR 0024, contrat : docs/reference/port-forge.md) : statut du commit et PR de la branche passent par
# forge.sh posé à côté de ce script, ou par le script que nomme COTHON_FORGE (mêmes arguments, même contrat ; selftests).
# Port approval (contrat : docs/reference/port-approval.md) : approval.sh, à côté, ou COTHON_APPROVAL (selftests).
# Port ci (contrat : docs/reference/port-ci.md) : le check et la PR en cours passent par ci.sh, à côté de lui.
# Port proof (contrat : docs/reference/port-proof.md) : stockage par proof.sh, à côté, ou COTHON_PROOF (selftests).
# Usage : bash attest.sh record [<remote> [<url>]]   lancé par le hook pre-push (références poussées sur stdin)
#         bash attest.sh push [--force]              pousse la branche avec sa preuve, pose le statut, puis
#                                                    demande l'approbation sur sa PR si elle touche la zone sensible
#         bash attest.sh pr <n>|--sha <sha>|--branch <b> [--force] [--dry-run]
#                                                    prouve une PR sans changer de branche : worktree temporaire
#                                                    détaché, check, preuve publiée, statut posé, worktree retiré
#         bash attest.sh clean [--apply]             retire les worktrees cothon-pr-* orphelins, liste (--apply :
#                                                    supprime par git branch -d) les branches fusionnées par commit de fusion
#         bash attest.sh status <sha>                pose le statut seul, d'après la preuve locale
#         bash attest.sh verify <sha> [--base <ref>] [--no-fetch] [--on-origin]
#         bash attest.sh verify --pr [--no-fetch]    base et tête lues par ci.sh pr
#         bash attest.sh signer                      principal de la clé de signature
#         bash attest.sh publish-ref ship <sha> <fichier>          signe et publie la trace de ship.sh
#         bash attest.sh read-ref <attest|ship> <sha> [--base <ref>] [--no-fetch]   relit un enregistrement signé
#         bash attest.sh install-hook                pose .git/hooks/pre-push (projet sans gestionnaire de hooks)
#         bash attest.sh --selftest
# Déclarations : docs/factory/COTHON.md, ou le fichier de COTHON_MD (lu par ci.sh). Clé : COTHON_ATTEST_KEY
# (chemin d'une clé privée), sinon COTHON_ATTEST_KEY_DATA (son contenu, pour un environnement sans fichier : écrit
# dans un fichier temporaire 0600, supprimé à la sortie, jamais affiché), sinon git config user.signingkey ;
# signataires : .cothon/allowed_signers (namespaces : cothon-attest pour une preuve, cothon-ship pour une trace).
# État local : .cothon/untracked/attest/<tree>.json, un enregistrement par arbre vérifié (ADR 0027).
# Sortie : 0 fait ou valide, 1 preuve absente, invalide ou check en échec, 2 bloqué.
set -uo pipefail
# Sans terminal ni question : aucune opération ne lit stdin sauf record (références poussées par le hook).

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
HERE="$(dirname "$SELF")"
NS=cothon-attest
CONTEXT=cothon/attest
STATE=.cothon/untracked/attest
SIGNERS=.cothon/allowed_signers
KEYTMP=""
# Fichier de la clé passée par contenu : supprimé à toute sortie (une interruption passe par exit, donc par EXIT).
key_cleanup() { [[ -z "$KEYTMP" ]] || rm -rf "$KEYTMP"; KEYTMP=""; }
ZERO=0000000000000000000000000000000000000000

blocked() { printf 'attest : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
refuse() { printf 'attest : REFUSÉ : %s\n' "$1" >&2; exit 1; }
say() { printf 'attest : %s\n' "$1" >&2; }
forge() { bash "${COTHON_FORGE:-$HERE/forge.sh}" "$@"; }
# COTHON_PROOF_AUTH : retirée de l'environnement, passée au seul port, trace coupée. Code non nul : bloqué.
[[ -n "${COTHON_PROOF_AUTH+x}" ]] && export -n COTHON_PROOF_AUTH
proof() {
  local x=0 rc; [[ $- == *x* ]] && x=1; { set +x; } 2>/dev/null
  COTHON_PROOF_AUTH=${COTHON_PROOF_AUTH:-} bash "${COTHON_PROOF:-$HERE/proof.sh}" "$@"; rc=$?
  (( x )) && set -x; return "$rc"
}
need_proof() { [[ -f "${COTHON_PROOF:-$HERE/proof.sh}" ]] || blocked "proof.sh absent de $HERE (preset bin/proof)"; }
approval() { bash "${COTHON_APPROVAL:-$HERE/approval.sh}" "$@"; }
# approval_json <forme> <opération> [arguments] : « Forme exigée » de docs/reference/port-approval.md, sinon sortie 2.
F_INFO='type == "object" and keys == ["adapter", "grant", "request"] and all(.[]; type == "string" and length > 0 and length <= 200)'
F_REQUEST='type == "object" and keys == ["number", "requested"] and .number == $n and (.requested | type == "boolean")'
approval_json() {
  local f=$1 op=$2 out rc n=0; shift
  [[ -f "${COTHON_APPROVAL:-$HERE/approval.sh}" ]] || blocked "approval.sh absent de $HERE (preset bin/approval)"
  [[ "${2:-}" =~ ^[1-9][0-9]{0,9}$ ]] && n=$2
  out=$(approval "$@"); rc=$?
  (( rc == 0 )) && (( $(printf '%s' "$out" | wc -c) <= 65536 )) \
    && out=$(jq -ces --argjson n "$n" "select(length == 1 and (.[0] | $f)) | .[0]" <<< "$out" 2>/dev/null) \
    || blocked "$op du port approval illisible ou bloquée (sortie $rc)"
  printf '%s' "$out"
}
sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi | awk '{print $1}'; }

# Variables posées par git dans un hook : la commande check ne doit pas les hériter (ses tests créent des dépôts).
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_QUARANTINE_PATH GIT_OBJECT_DIRECTORY

version() {
  local v
  v=$(sed -n 's/^cothon[[:space:]][[:space:]]*\([^[:space:]]*\).*/\1/p' "$HERE/../presets.lock" 2>/dev/null | head -1)
  [[ -n "$v" ]] || v=$(jq -r '.version // empty' "$HERE/../.claude-plugin/plugin.json" 2>/dev/null)
  printf '%s' "${v:-inconnue}"
}

# Outils du check, au premier niveau de tools (critère 4).
tools_json() {
  local g j s pm
  g=$(git --version 2>/dev/null | awk '{print $3}')
  j=$(jq --version 2>/dev/null)
  s=$(ssh -V 2>&1 | sed -n 's/^\(OpenSSH_[^ ,]*\).*/\1/p')
  pm=$(jq -r '.packageManager // empty' package.json 2>/dev/null)
  jq -cn --arg c "$(version)" --arg b "$BASH_VERSION" --arg g "$g" --arg j "$j" --arg s "$s" \
    --arg o "$(uname -sr)" --arg pm "$pm" \
    '{cothon: $c, bash: $b, git: $g, jq: $j, ssh_keygen: (if $s == "" then null else $s end), os: $o,
      package_manager: (if $pm == "" then null else $pm end)}'
}

UNSIGNED="preuve non signée : la PR demandera ci:full ou une attestation depuis une machine avec clé"
NOKEY="aucune clé de signature lisible : pose COTHON_ATTEST_KEY=<chemin d'une clé privée ssh> (ou COTHON_ATTEST_KEY_DATA=<son contenu>, ou git config user.signingkey), puis ajoute sa clé publique à $SIGNERS par une PR sensible"

# Écrit COTHON_ATTEST_KEY_DATA dans $KEYTMP/key (0600), une fois, puis retire la variable de l'environnement : ni
# le check du projet ni un autre processus ne la reçoivent. Trace (set -x) coupée le temps de lire le contenu.
key_data() {
  local x=0 rc=0 d=-d
  [[ $- == *x* ]] && x=1
  { set +x; } 2>/dev/null
  # Plus exportée : tr, base64, head et fold, lancés ci-dessous, ne la reçoivent pas dans leur environnement.
  [[ -n "${COTHON_ATTEST_KEY_DATA+x}" ]] && export -n COTHON_ATTEST_KEY_DATA
  if [[ -z "${COTHON_ATTEST_KEY:-}" && -z "$KEYTMP" && -n "${COTHON_ATTEST_KEY_DATA:-}" ]]; then
    if KEYTMP=$(umask 077 && mktemp -d "${TMPDIR:-/tmp}/attest-key.XXXXXX"); then
      trap key_cleanup EXIT; trap 'exit 130' INT TERM HUP
      # Contenu par printf et des tubes (jamais dans la liste des processus). Trois formes : le fichier avec ses lignes
      # -----BEGIN/END, tel quel ; sinon du base64 (une ou plusieurs lignes) : le fichier entier encodé, décodé, ou le
      # corps d'une clé OpenSSH sans son armure (décodé, il commence par openssh-key-v1), réécrit avec elle. Une clé
      # OpenSSH dont les sauts de ligne ont été perdus (armure et corps sur une ligne) est ramenée à son corps. Code 3 :
      # contenu illisible. base64 -D sur un macOS ancien.
      base64 -d </dev/null >/dev/null 2>&1 || d=-D
      (
        umask 077
        # Armure assemblée : écrite en clair, elle déclenche le scanner de secrets des projets qui posent ce script.
        k='OPENSSH PRIVATE KEY'; o="-----BEGIN $k-----" c="-----END $k-----"
        if [[ "$COTHON_ATTEST_KEY_DATA" == *"$o"*"$c"* && "$COTHON_ATTEST_KEY_DATA" != *$'\n'* ]]; then
          COTHON_ATTEST_KEY_DATA=${COTHON_ATTEST_KEY_DATA#*"$o"}; COTHON_ATTEST_KEY_DATA=${COTHON_ATTEST_KEY_DATA%%"$c"*}
        fi
        if [[ "$COTHON_ATTEST_KEY_DATA" == *-----BEGIN* ]]; then
          printf '%s\n' "${COTHON_ATTEST_KEY_DATA%$'\n'}" > "$KEYTMP/key" || exit 1
        elif [[ "$COTHON_ATTEST_KEY_DATA" =~ ^[A-Za-z0-9+/=[:space:]]+$ ]]; then
          printf '%s' "$COTHON_ATTEST_KEY_DATA" | tr -d ' \t\r\n' | base64 "$d" > "$KEYTMP/raw" 2>/dev/null || exit 3
          if [[ "$(head -c 10 "$KEYTMP/raw")" == -----BEGIN ]]; then
            mv "$KEYTMP/raw" "$KEYTMP/key" || exit 1
          elif [[ "$(head -c 14 "$KEYTMP/raw")" == openssh-key-v1 ]]; then
            { echo "$o"
              printf '%s' "$COTHON_ATTEST_KEY_DATA" | tr -d ' \t\r\n' | fold -w 70; echo
              echo "$c"; } > "$KEYTMP/key" || exit 1
          else
            exit 3
          fi
        else
          exit 3
        fi
      ) || rc=$?
      rm -f "$KEYTMP/raw"
      (( rc == 0 )) || key_cleanup
    else
      KEYTMP=""; rc=1
    fi
  fi
  unset COTHON_ATTEST_KEY_DATA
  (( x )) && set -x
  (( rc == 3 )) && blocked "COTHON_ATTEST_KEY_DATA illisible : ni une clé privée OpenSSH (avec ou sans ses lignes -----BEGIN/END), ni son base64 (contenu non affiché)"
  return "$rc"
}

# Vrai si une clé de signature est utilisable (ssh-keygen présent, clé privée lisible) ; KEY reçoit son chemin.
# Ordre : COTHON_ATTEST_KEY (chemin), COTHON_ATTEST_KEY_DATA (contenu), git config user.signingkey.
find_key() {
  local k
  command -v ssh-keygen >/dev/null || return 1
  key_data || return 1
  k="${COTHON_ATTEST_KEY:-}"
  [[ -z "$k" && -n "$KEYTMP" ]] && k="$KEYTMP/key"
  [[ -n "$k" ]] || k=$(git config user.signingkey 2>/dev/null)
  [[ "$k" == *.pub && -r "${k%.pub}" ]] && k="${k%.pub}"
  [[ -n "$k" && -f "$k" && -r "$k" ]] || return 1
  KEY="$k"
}

# load_key <attest|ship> : clé de signature KEY (privée), PUB (contenu de la clé publique) et SIGNER (principal de
# allowed_signers). Une clé présente mais hors allowed_signers, ou dont la ligne n'a pas le namespace cothon-<genre>,
# est une erreur de configuration : sortie 2 (une clé d'agent, cothon-attest seulement, ne signe pas de trace de fusion).
load_key() {
  local pubfile k ns="cothon-$1" line nss
  find_key || { command -v ssh-keygen >/dev/null || blocked "ssh-keygen absent (OpenSSH) : installe openssh-client"; blocked "$NOKEY"; }
  k="$KEY"
  pubfile="$k.pub"
  if [[ -r "$pubfile" ]]; then PUB=$(head -1 "$pubfile"); else PUB=$(ssh-keygen -y -f "$k" </dev/null 2>/dev/null); fi
  [[ -n "$PUB" ]] || blocked "clé publique illisible pour $k"
  [[ -r "$SIGNERS" ]] || blocked "$SIGNERS absent : ajoute la ligne de ta clé publique par une PR sensible"
  # « <principal>\t<namespaces> » (namespaces vide : option absente, tous permis, comme ssh-keygen).
  line=$(awk -v t="$(awk '{print $1}' <<< "$PUB")" -v b="$(awk '{print $2}' <<< "$PUB")" '
    /^[[:space:]]*(#|$)/ { next }
    { for (i = 2; i < NF; i++) if ($i == t && $(i + 1) == b) {
        split($1, p, ","); n = ""
        for (j = 2; j < i; j++) if ($j ~ /^namespaces="/) { n = $j; sub(/^namespaces="/, "", n); sub(/".*$/, "", n) }
        print p[1] "\t" n; exit } }' "$SIGNERS")
  SIGNER=${line%%$'\t'*}; nss=${line#*$'\t'}
  [[ -n "$SIGNER" ]] || blocked "la clé $k n'est pas dans $SIGNERS : ajoute sa ligne (principal namespaces=\"$NS,cothon-ship\" clé) par une PR sensible"
  [[ -z "$nss" || ",$nss," == *",$ns,"* ]] \
    || blocked "la clé de $SIGNER n'a pas le namespace $ns dans $SIGNERS (namespaces=\"$nss\") : elle ne signe pas de $(noun "$1")"
}

state_dir() {
  mkdir -p "$STATE" || blocked "$STATE impossible à créer"
  [[ -f .cothon/.gitignore ]] || printf '/untracked/\n' > .cothon/.gitignore || blocked ".cothon/.gitignore impossible à écrire"
}

clean_tree() { [[ -z "$(git status --porcelain --untracked-files=all 2>/dev/null)" ]]; }

# Lance ou réutilise le check pour l'arbre de HEAD ; écrit l'enregistrement en cas de succès. Rend 0, 1 ou 2.
run_check() {
  local tree rec start rc dur check
  tree=$(git rev-parse 'HEAD^{tree}') || blocked "arbre de HEAD illisible"
  rec="$STATE/$tree.json"
  if [[ -f "$rec" ]] && jq -e '.exit == 0' "$rec" >/dev/null 2>&1; then
    say "check déjà réussi pour l'arbre $tree : réutilisé"
    return 0
  fi
  [[ -f "$HERE/ci.sh" ]] || blocked "ci.sh absent de $HERE (preset bin/ci)"
  start=$(date +%s)
  bash "$HERE/ci.sh" check >&2; rc=$?
  dur=$(( $(date +%s) - start ))
  case "$rc" in
    0) ;;
    2) blocked "check bloqué (ci.sh check, sortie 2)" ;;
    *) say "check en échec (sortie $rc) : push annulé, rien n'est publié"; return 1 ;;
  esac
  check=$(sed -n 's/^Commande check[[:space:]]*:[[:space:]]*//p' "${COTHON_MD:-docs/factory/COTHON.md}" 2>/dev/null | head -1 | sed 's/[[:space:]]*$//')
  jq -cnS --arg tree "$tree" --arg check "$check" \
    --argjson d "$dur" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson tools "$(tools_json)" \
    '{tree: $tree, check: $check, exit: 0, duration_s: $d, finished_at: $at, tools: $tools}' > "$rec.tmp" \
    && mv "$rec.tmp" "$rec" || blocked "enregistrement $rec impossible à écrire"
  return 0
}

# Charge utile pour <sha> depuis l'enregistrement de son arbre (clés triées, JSON compact).
payload() {
  local sha=$1 tree; tree=$(git rev-parse "$sha^{tree}")
  jq -cS --arg sha "$sha" --arg signer "$SIGNER" \
    '{format: 1, kind: "attest", sha: $sha, tree: .tree, result: "pass", check: .check, exit: .exit,
      duration_s: .duration_s, finished_at: .finished_at, signer: $signer, tools: .tools}' "$STATE/$tree.json"
}

# Preuve attest, trace ship : rangées par le port proof ; check_ref seul en vérifie la signature.
noun() { if [[ $1 == attest ]]; then printf preuve; else printf 'trace %s' "$1"; fi; }

# build_ref <genre> <json> : signe (-n cothon-<genre>) avec KEY ; rend le dossier de <genre>.json et de sa .sig.
build_ref() {
  local kind=$1 json=$2 tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/attest.XXXXXX") || blocked "mktemp"
  cp "$json" "$tmp/$kind.json" || blocked "charge utile impossible à écrire"
  ssh-keygen -Y sign -f "$KEY" -n "cothon-$kind" "$tmp/$kind.json" >/dev/null 2>"$tmp/err" \
    || { cat "$tmp/err" >&2; rm -rf "$tmp"; blocked "signature impossible avec $KEY"; }
  rm -f "$tmp/err"; printf '%s' "$tmp"
}

# publish_ref <remote> <genre> <sha> <dossier> <date> <force> [<soft>] : put ; mêmes octets déjà publiés : rien,
# get --replace. Remplacement sur --force seul. soft=1 (hook) : stockage injoignable ou refus, avis et sortie 0.
publish_ref() {
  local remote=$1 kind=$2 sha=$3 dir=$4 at=$5 force=$6 soft=${7:-0} n pub rc rep=""
  [[ "$force" == 1 ]] && rep=1
  n=$(noun "$kind"); need_proof
  trap "rm -rf '$dir'; key_cleanup" EXIT
  pub=$(proof published "$kind" "$sha" --remote "$remote"); rc=$?
  if (( rc == 0 )) && [[ "$pub" != null ]]; then
    if [[ "$(jq -r .json_sha256 <<< "$pub")" == "$(sha256 < "$dir/$kind.json")" ]]; then
      say "même $n déjà sur $remote pour $sha : rien à pousser"
      proof get "$kind" "$sha" "$dir/r" --replace --remote "$remote" >/dev/null || blocked "$n de $sha illisible sur $remote"
      return 0
    fi
    [[ "$force" == 1 ]] || { [[ "$kind" == attest ]] && blocked "une autre preuve existe déjà sur $remote pour $sha : push annulé ; --force la remplace (attest.sh push --force)"
      blocked "une autre $n existe déjà sur $remote pour $sha : rien n'est remplacé"; }
  elif (( rc )); then
    (( soft )) || blocked "$remote injoignable ($n de $sha non lue, port proof, sortie $rc)"
  fi
  if ! proof put "$kind" "$sha" "$dir/$kind.json" "$dir/$kind.json.sig" "$at" --remote "$remote" ${rep:+--replace} >/dev/null; then
    (( soft )) && { say "$n de $sha non publiée sur $remote ; $UNSIGNED"; return 0; }
    blocked "$n de $sha refusée par $remote (port proof)"
  fi
  say "$n publiée pour $sha sur $remote ($SIGNER)"
}

# Signe et publie la preuve de <sha>, datée de la fin du check.
publish() {
  local remote=$1 sha=$2 force=$3 soft=${4:-0} tmp dir
  tmp=$(mktemp "${TMPDIR:-/tmp}/attest-payload.XXXXXX") || blocked "mktemp"
  payload "$sha" > "$tmp" || { rm -f "$tmp"; blocked "charge utile impossible à écrire"; }
  dir=$(build_ref attest "$tmp") || { rm -f "$tmp"; exit 2; }
  rm -f "$tmp"
  publish_ref "$remote" attest "$sha" "$dir" "$(jq -r .finished_at "$dir/attest.json")" "$force" "$soft"
  rm -rf "$dir"
}

# rec_get <genre> <sha> <fetch 0|1> <dossier> [<raison si absent>] : get dans <dossier> ; absent, incomplet ou
# trop grand (json 65 536 octets, sig 8 192) : refus avant toute lecture.
rec_get() {
  local kind=$1 sha=$2 fetch=$3 dir=$4 n out
  n=$(noun "$kind"); need_proof
  if (( fetch )); then out=$(proof get "$kind" "$sha" "$dir"); else out=$(proof get "$kind" "$sha" "$dir" --no-fetch); fi \
    || blocked "$n de $sha illisible (port proof, sortie $?)"
  [[ "$out" != null ]] || { [[ -n "${5:-}" ]] && refuse "$5"; (( fetch )) && refuse "$n absente : $sha n'existe pas sur origin"
    refuse "$n absente : $sha (non récupérée, --no-fetch)"; }
  [[ -f "$dir/$kind.json" && -f "$dir/$kind.json.sig" ]] || refuse "$n illisible : $sha sans $kind.json et $kind.json.sig"
  (( $(wc -c < "$dir/$kind.json") <= 65536 && $(wc -c < "$dir/$kind.json.sig") <= 8192 )) || refuse "$n illisible : $sha trop grande"
}

# on_origin <genre> <sha> <dossier> : la copie locale est sur origin, aux mêmes octets (celle que la CI verra).
on_origin() {
  local kind=$1 sha=$2 dir=$3 n pub
  n=$(noun "$kind")
  pub=$(proof published "$kind" "$sha") || blocked "origin injoignable (port proof, sortie $?)"
  [[ "$pub" != null ]] || refuse "$n absente d'origin : $sha n'existe qu'en local (attest.sh push la publie)"
  [[ "$(jq -r '.json_sha256 + " " + .sig_sha256' <<< "$pub")" == "$(sha256 < "$dir/$kind.json") $(sha256 < "$dir/$kind.json.sig")" ]] \
    || refuse "$n de origin différente de la $n locale ($sha)"
}

# check_ref <genre> <base> <dossier> : signature (-n cothon-<genre>) contre allowed_signers de <base>, format 1 et
# genre ; PRINCIPAL reçoit le signataire.
check_ref() {
  local kind=$1 base=$2 tmp=$3 n p
  n=$(noun "$kind")
  git show "$base:$SIGNERS" > "$tmp/signers" 2>/dev/null || blocked "$SIGNERS absent de la base $base"
  command -v ssh-keygen >/dev/null || blocked "ssh-keygen absent (OpenSSH) : installe openssh-client"
  PRINCIPAL=""
  while IFS= read -r p; do
    [[ -z "$p" ]] && continue
    ssh-keygen -Y verify -f "$tmp/signers" -I "$p" -n "cothon-$kind" -s "$tmp/$kind.json.sig" < "$tmp/$kind.json" >/dev/null 2>&1 \
      && { PRINCIPAL=$p; break; }
  done < <(ssh-keygen -Y find-principals -s "$tmp/$kind.json.sig" -f "$tmp/signers" 2>/dev/null)
  [[ -n "$PRINCIPAL" ]] || refuse "signature invalide, ou signataire absent de $SIGNERS de la base $base"
  jq -e '.format == 1' "$tmp/$kind.json" >/dev/null 2>&1 || refuse "format de $n inconnu (attendu 1)"
  jq -e --arg k "$kind" '.kind == $k' "$tmp/$kind.json" >/dev/null || refuse "$n d'un autre genre que $kind"
}

# Hook pre-push : stdin « <réf locale> <sha local> <réf distante> <sha distant> » par référence poussée.
# Check rouge : sortie 1, push annulé. Clé absente ou preuve refusée par le réseau : avis, push autorisé (0).
# Clé hors allowed_signers, ou autre preuve déjà publiée pour ce commit : sortie 2.
do_record() {
  local remote="${1:-origin}" head line lref lsha found=0 force=0
  [[ "${COTHON_ATTEST_INNER:-}" == 1 ]] && return 0
  head=$(git rev-parse HEAD 2>/dev/null) || blocked "HEAD illisible"
  if [[ -t 0 ]]; then
    found=1
  else
    while read -r lref lsha _ _; do
      [[ -z "$lref" || "$lsha" == "$ZERO" ]] && continue
      [[ "$lsha" == "$head" ]] && found=1
    done
  fi
  (( found )) || { say "push d'une autre référence que HEAD : passe sans preuve"; return 0; }
  state_dir
  if ! clean_tree; then
    say "arbre de travail sale (fichiers suivis ou non suivis) : passe sans preuve"
    [[ "$(git status --porcelain --untracked-files=all)" == "?? .cothon/.gitignore" ]] && say "commite .cothon/.gitignore (ligne /untracked/)"
    return 0
  fi
  # Sans clé, le check tourne quand même : rouge, le push est annulé ; vert, il part sans preuve (avis).
  if ! find_key; then
    run_check || return 1
    say "$NOKEY"; say "$UNSIGNED"
    return 0
  fi
  load_key attest
  run_check || return 1
  publish "$remote" "$head" "$force" 1
}

# Branche par défaut d'origin (sans « origin/ »), ou code 1.
origin_default() {
  local defb
  defb=$(git symbolic-ref -q --short refs/remotes/origin/HEAD) \
    || defb=$(git ls-remote --symref origin HEAD 2>/dev/null | sed -n 's|^ref: refs/heads/\([^[:space:]]*\)[[:space:]]*HEAD$|\1|p') \
    || :
  [[ -n "$defb" ]] || return 1
  printf '%s' "${defb#origin/}"
}

# Zone sensible (critères 8 et 12) : liste de ci.sh sensitive, lue sur la branche par défaut d'origin ; si la branche
# y touche, approbation demandée sur sa PR ouverte (forge pr-for-branch, puis request du port approval). Sans PR,
# rien, et il le dit.
request_approval() {
  local branch=$1 head=$2 defb base sens pr n req
  defb=$(origin_default) || blocked "branche par défaut d'origin inconnue : zone sensible non calculée"
  git fetch -q --no-tags origin "+refs/heads/$defb:refs/remotes/origin/$defb" 2>/dev/null || say "git fetch de $defb impossible : base locale"
  base="refs/remotes/origin/$defb"
  sens=$(bash "$HERE/ci.sh" sensitive "$base" "$head") || blocked "liste sensible illisible (ci.sh sensitive)"
  [[ -n "$sens" ]] || return 0
  say "zone sensible : $(tr '\n' ' ' <<< "$sens" | sed 's/ $//')"
  req=$(approval_json "$F_INFO" info) || exit 2
  req=$(jq -r .request <<< "$req")
  pr=$(forge pr-for-branch "$branch") || blocked "PR de $branch illisible (forge pr-for-branch)"
  if [[ "$pr" == null || -z "$pr" ]]; then
    say "aucune PR ouverte pour $branch : approbation non demandée ($req) ; ship la demandera"
    return 0
  fi
  n=$(jq -er '.number | numbers' <<< "$pr") || blocked "réponse de pr-for-branch illisible : $pr"
  approval_json "$F_REQUEST" request "$n" >/dev/null || exit 2
  say "approbation demandée sur la PR #$n ($req)"
}

do_push() {
  local force=0 branch head
  [[ "${1:-}" == --force ]] && { force=1; shift; }
  (( $# == 0 )) || blocked "usage : attest.sh push [--force]"
  branch=$(git symbolic-ref -q --short HEAD) || blocked "HEAD détachée : place-toi sur une branche"
  head=$(git rev-parse HEAD) || blocked "HEAD illisible"
  state_dir
  clean_tree || refuse "arbre de travail sale : commite ou range tes changements (fichiers non suivis compris)"
  load_key attest
  run_check || exit 1
  publish origin "$head" "$force"
  COTHON_ATTEST_INNER=1 git push -q origin "HEAD:refs/heads/$branch" >&2 || blocked "push de $branch refusé par origin"
  set_status "$head"
  request_approval "$branch" "$head"
}

# Tue un processus et ses descendants (pgrep -P : Linux et macOS).
kill_tree() {
  local c
  for c in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$c"; done
  kill "$1" 2>/dev/null || :
}

# Un worktree de preuve est vivant tant que le processus de son nom l'est.
pid_alive() { kill -0 "$1" 2>/dev/null || ps -p "$1" >/dev/null 2>&1; }

# pr <n> | --sha <sha> | --branch <b> [--force] [--dry-run] : prouve une PR sans changer le checkout (spec fusion-fluide, US2).
# La PR se lit par le port forge, la preuve se range par le port proof ; le travail se fait dans un worktree
# temporaire détaché, jeté à toute sortie. Appels git sans hook : un hook pre-push en échec ne bloque rien.
do_pr() {
  local n="" sha="" branch="" force=0 dry=0 nsel=0 pj state ref label tree rec top wt="" child=0 rc reused pub
  while (( $# )); do
    case "$1" in
      --force) force=1; shift ;;
      --dry-run) dry=1; shift ;;
      --sha) (( $# >= 2 )) || blocked "--sha attend un sha complet"; sha=$2; nsel=$((nsel + 1)); shift 2 ;;
      --branch) (( $# >= 2 )) || blocked "--branch attend un nom de branche"; branch=$2; nsel=$((nsel + 1)); shift 2 ;;
      -*) blocked "option inconnue : $1" ;;
      *) n=$1; nsel=$((nsel + 1)); shift ;;
    esac
  done
  (( nsel == 1 )) || blocked "usage : attest.sh pr <n> | --sha <sha> | --branch <b> [--force] [--dry-run] (un seul des trois)"
  git remote get-url origin >/dev/null 2>&1 || blocked "pas de remote origin"
  top=$(pwd -P)
  if [[ -n "$n" ]]; then
    [[ "$n" =~ ^[1-9][0-9]*$ ]] || blocked "numéro de PR invalide : $n"
    pj=$(forge pr "$n") || blocked "PR #$n illisible (forge pr)"
    state=$(jq -er '.state | strings' <<< "$pj" 2>/dev/null) || blocked "réponse de forge pr illisible pour #$n"
    [[ "$state" == OPEN ]] || blocked "PR #$n non ouverte ($state)"
    branch=$(jq -er '.head.ref | strings' <<< "$pj" 2>/dev/null) || blocked "branche de la PR #$n illisible"
    sha=$(jq -er '.head.sha | strings | select(test("^[0-9a-f]{40}$"))' <<< "$pj" 2>/dev/null) || blocked "tête de la PR #$n invalide"
    label="#$n"
  fi
  if [[ -n "$branch" ]]; then
    [[ "$branch" != -* ]] && git check-ref-format --branch "$branch" >/dev/null 2>&1 || blocked "nom de branche refusé : $branch"
    git -c core.hooksPath=/dev/null fetch -q --no-tags origin "+refs/heads/$branch:refs/remotes/origin/$branch" >/dev/null 2>&1 \
      || { [[ -n "$n" ]] && blocked "tête de la PR #$n absente d'origin (branche $branch : PR d'un fork ?)"; blocked "git fetch de $branch impossible"; }
    [[ -n "$sha" ]] || sha=$(git rev-parse -q --verify "refs/remotes/origin/$branch^{commit}") || blocked "origin/$branch illisible"
  else
    [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || blocked "--sha attend un sha complet (40 caractères hexadécimaux)"
    git -c core.hooksPath=/dev/null fetch -q --no-tags origin >/dev/null 2>&1 || say "git fetch origin impossible : commits locaux seuls"
  fi
  git cat-file -e "$sha^{commit}" 2>/dev/null || blocked "commit $sha absent après git fetch"
  tree=$(git rev-parse "$sha^{tree}") || blocked "arbre de $sha illisible"
  state_dir
  STATE="$top/$STATE"
  rec="$STATE/$tree.json"
  reused=0; [[ -f "$rec" ]] && jq -e '.exit == 0' "$rec" >/dev/null 2>&1 && reused=1
  load_key attest
  if (( dry )); then
    need_proof
    pub=$(proof published attest "$sha" --remote origin) || blocked "origin injoignable (port proof, sortie $?)"
    printf 'PR : %s\nbranche : %s\ntête : %s\narbre : %s\ncheck : %s\npreuve : %s\n' "${label:-aucune}" "${branch:--}" "$sha" "$tree" \
      "$( (( reused )) && echo "réutilisé" || echo "à lancer")" "$([[ "$pub" != null ]] && echo "déjà publiée" || echo "non publiée")"
    return 0
  fi
  # Le worktree et son enfant sont retirés à toute sortie : succès, refus, blocage, INT, TERM, HUP.
  pr_cleanup() {
    trap - EXIT
    (( child )) && kill_tree "$child"
    if [[ -n "$wt" ]]; then
      git -C "$top" worktree remove --force "$wt" >/dev/null 2>&1 || :
      rm -rf "$wt"
      git -C "$top" worktree prune >/dev/null 2>&1 || :
    fi
    key_cleanup
  }
  trap pr_cleanup EXIT
  trap 'exit 130' INT; trap 'exit 143' TERM; trap 'exit 129' HUP
  wt=$(mktemp -d "${TMPDIR:-/tmp}/cothon-pr-$$-XXXXXX") || blocked "mktemp"
  git -c core.hooksPath=/dev/null worktree add -q --detach "$wt" "$sha" >/dev/null 2>&1 || blocked "worktree de $sha impossible à créer"
  [[ "$KEY" == /* ]] || KEY="$top/$KEY"
  # Enfant : un processus à part, car publish_ref et set_status posent leur propre trap EXIT. Il reçoit la clé,
  # l'état et les signataires du checkout qui lance, et les retire, avec COTHON_ATTEST_INNER, de l'environnement du
  # check ; aucune entrée. Les hooks sont coupés par l'enfant après le check, pas ici : le check doit voir le dépôt
  # tel qu'il est (ses selftests lisent, posent ou appellent des hooks).
  ( cd "$wt" && COTHON_ATTEST_PRKEY="$KEY" COTHON_ATTEST_STATE="$STATE" COTHON_ATTEST_SIGNERS="$top/$SIGNERS" COTHON_ATTEST_INNER=1 \
      exec bash "$SELF" pr-inner "$sha" "$force" "${label:-}" </dev/null ) &
  child=$!
  wait "$child"; rc=$?
  child=0
  exit "$rc"
}

# Travail de do_pr dans le worktree temporaire : check (réutilisé si l'arbre est déjà vert), preuve, statut.
do_pr_inner() {
  local sha=$1 force=$2 label=$3 tree rec reused=0 what
  [[ "$(git rev-parse HEAD)" == "$sha" ]] || blocked "worktree sur un autre commit que $sha"
  tree=$(git rev-parse 'HEAD^{tree}')
  rec="$STATE/$tree.json"
  [[ -f "$rec" ]] && jq -e '.exit == 0' "$rec" >/dev/null 2>&1 && reused=1
  COTHON_ATTEST_KEY=${COTHON_ATTEST_PRKEY:-${COTHON_ATTEST_KEY:-}}
  load_key attest
  # Le check lance le code de la PR : ni le chemin de la clé ni son contenu dans son environnement ; la signature se
  # fait après, avec KEY, dans ce processus. Ni les variables internes de pr : STATE et SIGNERS sont déjà lus, et
  # COTHON_ATTEST_INNER=1 ferait sortir 0 les hooks pre-push que les selftests appellent (les pushes d'attest et du
  # port proof la posent eux-mêmes).
  unset COTHON_ATTEST_KEY COTHON_ATTEST_PRKEY COTHON_ATTEST_KEY_DATA COTHON_ATTEST_INNER COTHON_ATTEST_STATE COTHON_ATTEST_SIGNERS
  run_check || exit 1
  # Aucun hook pour les commandes git d'attest lui-même (push de la preuve, statut) : ajouté à la configuration
  # d'environnement existante, après le check, qui n'en hérite donc pas.
  local i=${GIT_CONFIG_COUNT:-0}
  [[ $i =~ ^[0-9]+$ ]] || i=0
  export "GIT_CONFIG_KEY_$i=core.hooksPath" "GIT_CONFIG_VALUE_$i=/dev/null" GIT_CONFIG_COUNT=$((i + 1))
  publish origin "$sha" "$force"
  set_status "$sha"
  (( reused )) && what="check réutilisé" || what=prouvée
  say "pr : ${label:+$label }$sha $what"
}

# clean [--apply] : retire les worktrees cothon-pr-<pid>-* dont le processus est mort, puis liste les branches
# locales fusionnées par commit de fusion ; --apply les supprime par git branch -d (jamais -D).
do_clean() {
  local apply=0 defb base line fp b sha raison wts="" top tmpr cpath cdet clock gout
  while (( $# )); do
    case "$1" in
      --apply) apply=1; shift ;;
      *) blocked "usage : attest.sh clean [--apply]" ;;
    esac
  done
  top=$(pwd -P)
  tmpr=$(cd "${TMPDIR:-/tmp}" 2>/dev/null && pwd -P) || tmpr=""
  # Un worktree n'est retiré que s'il est sous TMPDIR (parent résolu), au préfixe cothon-pr-<pid>-, à HEAD détachée,
  # sans verrou, au processus mort ; git le retire sans --force (fichiers modifiés ou non suivis : gardé et dit), et
  # rien n'est jamais effacé à la main quand git refuse.
  clean_entry() {
    [[ -n "$cpath" ]] || return 0
    local nm=${cpath##*/} par pd
    [[ "$nm" =~ ^cothon-pr-([0-9]+)-.+$ ]] || return 0
    pd=${BASH_REMATCH[1]}
    par=$(cd "$(dirname "$cpath")" 2>/dev/null && pwd -P) || par=""
    [[ -n "$tmpr" && "$par" == "$tmpr" ]] || return 0
    (( cdet )) && (( ! clock )) || { say "clean : worktree gardé $cpath : verrouillé ou sur une branche"; return 0; }
    pid_alive "$pd" && return 0
    if gout=$(git worktree remove "$cpath" 2>&1); then say "clean : worktree retiré $cpath"
    else say "clean : worktree gardé $cpath : git refuse ($(tr '\n' ' ' <<< "$gout" | sed 's/ $//')) ; à retirer à la main"; fi
  }
  cpath="" cdet=0 clock=0
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) cpath=${line#worktree }; cdet=0; clock=0 ;;
      detached) cdet=1 ;;
      locked*) clock=1 ;;
      "") clean_entry; cpath=""; cdet=0; clock=0 ;;
    esac
  done < <(git worktree list --porcelain; echo)
  git worktree prune >/dev/null 2>&1 || :
  defb=$(origin_default) || blocked "branche par défaut d'origin inconnue : branches non jugées"
  git -c core.hooksPath=/dev/null fetch -q --no-tags origin "+refs/heads/$defb:refs/remotes/origin/$defb" >/dev/null 2>&1 || say "git fetch de $defb impossible : base locale"
  base="refs/remotes/origin/$defb"
  git rev-parse -q --verify "$base^{commit}" >/dev/null || blocked "$base absente : branches non jugées"
  fp=$(git rev-list --first-parent "$base")
  while IFS= read -r line; do
    [[ "$line" == "branch "* ]] && wts="$wts"$'\n'"${line#branch refs/heads/}"
  done < <(git worktree list --porcelain)
  while IFS=' ' read -r b sha; do
    [[ -n "$b" ]] || continue
    raison=""
    if [[ "$b" == "$defb" ]]; then raison="branche par défaut"
    elif ! git merge-base --is-ancestor "$sha" "$base" 2>/dev/null; then raison="non fusionnée dans $base"
    elif grep -qxF "$sha" <<< "$fp"; then raison="sur la ligne de premier parent de $base (pas une fusion par commit de fusion)"
    elif grep -qxF "$b" <<< "$wts"; then raison="extraite dans un worktree"
    fi
    if [[ -n "$raison" ]]; then
      (( apply )) && say "clean : branche gardée $b : $raison"
      continue
    fi
    if (( apply )); then
      if git -c core.hooksPath=/dev/null branch -d "$b" >/dev/null 2>&1; then say "clean : branche supprimée $b"
      else say "clean : branche gardée $b : git branch -d refuse (non fusionnée dans HEAD ni dans son amont)"; fi
    else
      say "clean : branche fusionnée $b"
    fi
  done < <(git for-each-ref --format='%(refname:strip=2) %(objectname)' refs/heads)
  cd "$top" || :
}

set_status() {
  local sha=$1 signer desc tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/attest-status.XXXXXX") || blocked "mktemp"
  trap "rm -rf '$tmp'; key_cleanup" EXIT
  rec_get attest "$sha" 0 "$tmp" "preuve absente en local pour $sha : lance attest.sh push"
  signer=$(jq -r '.signer // empty' "$tmp/attest.json") || refuse "preuve illisible pour $sha"
  desc="check local réussi, cothon $(version), $signer"
  desc=${desc:0:140}
  forge status-set "$sha" "$CONTEXT" success "$desc" >/dev/null || blocked "statut $CONTEXT non posé (forge, sortie $?)"
  say "statut $CONTEXT posé sur $sha"
}

do_status() {
  (( $# == 1 )) && [[ "$1" =~ ^[0-9a-f]{40}$ ]] || blocked "usage : attest.sh status <sha complet>"
  set_status "$1"
}

do_verify() {
  local sha="" base="" fetch=1 pr=0 pj tmp principal origin=0
  while (( $# )); do
    case "$1" in
      --pr) pr=1; shift ;;
      --on-origin) origin=1; shift ;;
      --base) (( $# >= 2 )) || blocked "--base attend une référence"; base=$2; shift 2 ;;
      --no-fetch) fetch=0; shift ;;
      *) [[ -z "$sha" ]] || blocked "usage : attest.sh verify <sha> [--base <ref>] [--no-fetch] | verify --pr [--no-fetch]"; sha=$1; shift ;;
    esac
  done
  if (( pr )); then
    [[ -z "$sha" ]] || blocked "verify --pr ne prend pas de sha"
    [[ -f "$HERE/ci.sh" ]] || blocked "ci.sh absent de $HERE (preset bin/ci)"
    pj=$(bash "$HERE/ci.sh" pr) || blocked "PR illisible par ci.sh pr"
    [[ "$pj" == \{* ]] || blocked "verify --pr hors d'un événement de PR"
    sha=$(jq -er '.head | strings | select(test("^[a-f0-9]{40}$"))' <<< "$pj") || blocked "tête de PR invalide"
    base=$(jq -er '.base | strings | select(test("^[a-f0-9]{40}$"))' <<< "$pj") || blocked "base de PR invalide"
  fi
  [[ -n "$sha" ]] || blocked "usage : attest.sh verify <sha> [--base <ref>] [--no-fetch] | verify --pr [--no-fetch]"
  sha=$(git rev-parse -q --verify "$sha^{commit}") || blocked "commit $sha absent du dépôt local"
  if [[ -z "$base" ]]; then
    base=$(git symbolic-ref -q --short refs/remotes/origin/HEAD) || blocked "branche par défaut d'origin inconnue : passe --base <ref>"
  fi
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/attest-verify.XXXXXX") || blocked "mktemp"
  trap "rm -rf '$tmp'; key_cleanup" EXIT
  rec_get attest "$sha" "$fetch" "$tmp"
  (( origin )) && on_origin attest "$sha" "$tmp"
  check_ref attest "$base" "$tmp"
  principal=$PRINCIPAL
  jq -e --arg s "$sha" '.sha == $s' "$tmp/attest.json" >/dev/null || refuse "preuve d'un autre commit que $sha"
  jq -e --arg t "$(git rev-parse "$sha^{tree}")" '.tree == $t' "$tmp/attest.json" >/dev/null || refuse "arbre de la preuve différent de celui de $sha"
  jq -e '.result == "pass"' "$tmp/attest.json" >/dev/null || refuse "résultat de la preuve autre que pass"
  jq -e --arg p "$principal" '.signer == $p' "$tmp/attest.json" >/dev/null || refuse "signataire déclaré différent du signataire de la signature ($principal)"
  printf 'attest : preuve valide pour %s, signée par %s (signataires de %s)\n' "$sha" "$principal" "$base"
}

# signer : le principal de la clé de signature (allowed_signers), ou sortie 2 ; ship.sh le demande avant de fusionner.
do_signer() { (( $# == 0 )) || blocked "signer n'attend pas d'argument"; load_key ship; printf '%s\n' "$SIGNER"; }

# publish-ref ship <sha> <fichier> : signe et publie la trace de fusion que ship.sh a écrite (critère 17).
do_publish_ref() {
  (( $# == 3 )) && [[ "$1" == ship && "$2" =~ ^[0-9a-f]{40}$ && -r "$3" ]] || blocked "usage : attest.sh publish-ref ship <sha> <fichier json>"
  jq -e '.format == 1 and .kind == "ship" and (.merged_at | type == "string")' "$3" >/dev/null 2>&1 || blocked "trace ship illisible : $3"
  local dir
  load_key ship
  dir=$(build_ref ship "$3") || exit 2
  publish_ref origin ship "$2" "$dir" "$(jq -r .merged_at "$3")" 0
  rm -rf "$dir"
}

# read-ref <attest|ship> <sha> [--base <ref>] [--no-fetch] : vérifie la signature et rend la charge utile.
do_read_ref() {
  local kind="${1:-}" sha="${2:-}" base="" fetch=1 tmp
  [[ "$kind" =~ ^(attest|ship)$ && "$sha" =~ ^[0-9a-f]{40}$ ]] || blocked "usage : attest.sh read-ref <attest|ship> <sha> [--base <ref>] [--no-fetch]"
  shift 2
  while (( $# )); do
    case "$1" in
      --base) (( $# >= 2 )) || blocked "--base attend une référence"; base=$2; shift 2 ;;
      --no-fetch) fetch=0; shift ;;
      *) blocked "argument inconnu : $1" ;;
    esac
  done
  [[ -n "$base" ]] || base=$(git symbolic-ref -q --short refs/remotes/origin/HEAD) || blocked "branche par défaut d'origin inconnue : passe --base <ref>"
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/attest-read.XXXXXX") || blocked "mktemp"
  trap "rm -rf '$tmp'; key_cleanup" EXIT
  rec_get "$kind" "$sha" "$fetch" "$tmp"
  check_ref "$kind" "$base" "$tmp"
  cat "$tmp/$kind.json"
  say "$(noun "$kind") signée par $PRINCIPAL (signataires de $base)"
}

# install-hook (critère 35) : un projet sans gestionnaire de hooks git reçoit un hook pre-push de deux lignes qui
# lance ce script (chemin depuis la racine s'il est dans le dépôt) ; le push part si le script a disparu. Un hook
# existant n'est jamais écrasé : sortie 2 et la ligne à y ajouter.
do_install_hook() {
  (( $# == 0 )) || blocked "install-hook n'attend pas d'argument"
  local top hook rel line
  top=$(pwd -P)
  hook=$(git rev-parse --git-path hooks/pre-push) || blocked "dossier des hooks git illisible"
  [[ "$hook" == /* ]] || hook="$top/$hook"
  rel=$SELF; [[ "$(cd "$HERE" && pwd -P)/" == "$top"/* ]] && rel="$(cd "$HERE" && pwd -P)/$(basename "$SELF")" && rel=${rel#"$top"/}
  printf -v line '[ ! -f %q ] || exec bash %q record "$@"' "$rel" "$rel"
  if [[ -e "$hook" ]]; then
    grep -qF "$line" "$hook" && { say "hook pre-push déjà posé ($hook)"; return 0; }
    blocked "hook pre-push existant, non écrasé ($hook) : ajoute-lui la ligne « bash $rel record \"\$@\" » (attest.sh record)"
  fi
  mkdir -p "$(dirname "$hook")" || blocked "dossier des hooks impossible à créer"
  { printf '#!/bin/sh\n%s\n' "$line" > "$hook.tmp" && chmod +x "$hook.tmp" && mv "$hook.tmp" "$hook"; } \
    || { rm -f "$hook.tmp"; blocked "$hook impossible à écrire"; }
  say "hook pre-push posé : $hook"
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/attest.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' attest >&2; exit 2; }
  exec bash "$st"
fi
[[ -z "${COTHON_PROOF:-}" ]] || say "AVERTISSEMENT : COTHON_PROOF ($COTHON_PROOF) remplace le port proof ; réservé aux selftests"
[[ -z "${COTHON_APPROVAL:-}" ]] || say "AVERTISSEMENT : COTHON_APPROVAL ($COTHON_APPROVAL) remplace le port approval ; réservé aux selftests"
cmd="${1:-}"; (( $# )) && shift
case "$cmd" in
  record | push | pr | pr-inner | clean | status | verify | signer | publish-ref | read-ref | install-hook) ;;
  *) blocked "usage : attest.sh record | push [--force] | pr <n>|--sha <sha>|--branch <b> [--force] [--dry-run] | clean [--apply] | install-hook | status <sha> | verify <sha>|--pr [--base <ref>] [--no-fetch] | signer | publish-ref ship <sha> <fichier> | read-ref <attest|ship> <sha> | --selftest" ;;
esac
command -v jq >/dev/null || blocked "jq absent"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || blocked "pas un dépôt git"
cd "$(git rev-parse --show-toplevel)" || blocked "racine du dépôt inaccessible"
# Opération interne de pr : l'état du check et les signataires sont ceux du checkout qui lance, pas du worktree.
if [[ "$cmd" == pr-inner ]]; then
  [[ -n "${COTHON_ATTEST_STATE:-}" && -n "${COTHON_ATTEST_SIGNERS:-}" ]] || blocked "pr-inner est une opération interne de attest.sh pr"
  STATE=$COTHON_ATTEST_STATE SIGNERS=$COTHON_ATTEST_SIGNERS
fi
"do_${cmd//-/_}" "$@"

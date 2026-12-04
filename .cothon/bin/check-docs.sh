#!/usr/bin/env bash
# Vérifications de documentation cothon. À lancer depuis la racine du dépôt.
# Usage : bash check-docs.sh            (appelé par la commande check du projet)
#         bash check-docs.sh --selftest
# Déterministe, sans réseau. Dépendances : bash, git, grep ; jq seulement si package.json sert de lanceur.
# Env : AGENTS_MAX_LINES (défaut 150), AGENTS_MAX_BYTES (défaut 32768, project_doc_max_bytes de Codex).
# Sortie : 0 ok, 1 problème de doc, 2 bloqué (pas un dépôt git, jq absent alors qu'il est requis).
set -uo pipefail

# Programmes awk lus une fois, par un here-document entre apostrophes, hors du parseur de mots de bash :
# bash 3.2, le /bin/bash de macOS, a développé par intermittence le texte d'un long programme awk entre
# apostrophes ($0 remplacé, \140 réduit à 140), awk recevant un programme faux ou plantant. Backtick écrit
# \140 (octal, compris des awk BSD, mawk et gawk). Pas d'intervalle {3,} : le mawk d'Ubuntu 22.04 le prend
# pour du texte. Appels sous LC_ALL=C : motifs ASCII, sortie identique en octets.
# UNCHECKED_AWK : puces des sections Interdits et Conventions d'AGENTS.md sans « (check : <id>) » ni
# « (sans check : <raison>) » en fin de ligne (raison non vide, sans parenthèse fermante), hors blocs de code.
IFS= read -r -d '' UNCHECKED_AWK <<'AWK' || true
/^[[:space:]]*(\140\140\140|~~~)/ {
  match($0, /(\140\140\140+|~~~+)/); delimiter = substr($0, RSTART, RLENGTH)
  if (fence == "") fence = delimiter
  else if (substr(fence, 1, 1) == substr(delimiter, 1, 1) &&
           length(delimiter) >= length(fence) && $0 ~ /^[[:space:]]*(\140+|~+)[[:space:]]*$/) fence = ""
  next
}
fence != "" { next }
/^##[[:space:]]/ { active = ($0 ~ /^## (Interdits|Conventions)[[:space:]]*$/) }
active && /^[-*+][[:space:]]/ &&
  $0 !~ /\((check[[:space:]]*:[[:space:]]*[[:alnum:]_.:-]+|sans check[[:space:]]*:[[:space:]]*[^)]*[^)[:space:]][^)]*)\)[[:space:]]*$/ {
  print "AGENTS.md:" NR ": " $0
}
AWK
# LINKS_AWK : pour chaque fichier lu, « fichier<TAB>cible » de chaque lien Markdown ](cible) hors blocs de code
# délimités (``` ou ~~~ : leurs liens sont des exemples, vu sur moly-safety), sans http(s):, mailto: ni #.
# Plusieurs fichiers par appel : l'état des clôtures repart de zéro à chaque fichier.
IFS= read -r -d '' LINKS_AWK <<'AWK' || true
FNR == 1 { open = "" }
/^[[:space:]]*(\140\140\140|~~~)/ {
  match($0, /(\140\140\140+|~~~+)/); fence = substr($0, RSTART, RLENGTH)
  if (open == "") { open = fence; next }
  if (substr(fence, 1, 1) == substr(open, 1, 1) && length(fence) >= length(open) && $0 ~ /^[[:space:]]*(\140+|~+)[[:space:]]*$/) { open = ""; next }
}
open == "" {
  rest = $0
  while (match(rest, /\]\([^)]+\)/)) {
    target = substr(rest, RSTART + 2, RLENGTH - 3); rest = substr(rest, RSTART + RLENGTH)
    if (target !~ /^(https?:|mailto:|#)/) print FILENAME "\t" target
  }
}
AWK

unchecked_rules() {
  # Programme : UNCHECKED_AWK, plus haut.
  [[ -f AGENTS.md ]] || return 0
  LC_ALL=C awk "$UNCHECKED_AWK" AGENTS.md
}

check() {
  local max_lines="${AGENTS_MAX_LINES:-150}" max_bytes="${AGENTS_MAX_BYTES:-32768}" errors=0
  fail() { printf 'docs: %s\n' "$1" >&2; errors=$((errors + 1)); }
  # Échec d'un sous-processus : la règle reste en échec, sans accuser awk à tort. Sous macOS, /bin/bash 3.2 meurt
  # par intermittence dans le fils, juste après le fork et avant l'exec (tas de libsystem_malloc ; spec
  # check-docs-awk-segfault de l'atelier de cothon) : d'où un seul awk pour tous les liens, et aucun fork par fichier.
  sub_failed() {
    local sig=""
    (( $2 > 128 )) && sig=", signal $(( $2 - 128 )) $(kill -l $(( $2 - 128 )) 2>/dev/null)"
    fail "le sous-processus $3 a échoué (code $2$sig) en lisant $1 : souvent un plantage de /bin/bash 3.2 sous macOS, voir la spec check-docs-awk-segfault de cothon"
  }
  blocked() { printf 'docs: BLOQUÉ : %s\n' "$1" >&2; exit 2; }
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || blocked "pas un dépôt git (lance le script à la racine du projet)"

  # 1. AGENTS.md : source unique, assez court pour être chargé à chaque session.
  if [[ ! -f AGENTS.md ]]; then
    fail "AGENTS.md manquant à la racine"
  else
    local lines
    lines=$(wc -l < AGENTS.md) || { sub_failed AGENTS.md "$?" wc; lines=0; }
    lines=${lines//[!0-9]/}
    (( ${lines:-0} > max_lines )) && fail "AGENTS.md fait $lines lignes (budget $max_lines)"
  fi

  # 2. Fichiers de contexte lisibles par chaque harness (adaptateurs.md, « Fichier de contexte »).
  # Claude Code ne lit AGENTS.md que sans aucun CLAUDE.md : chaque AGENTS.md a un CLAUDE.md voisin
  # qui l'importe. Codex concatène les AGENTS.md de la racine au dossier courant, 32 KiB au total.
  local ctx agents_files=() agents_bytes=() override_files=() f d chain bytes line i n
  while IFS= read -r -d '' ctx; do
    case "${ctx##*/}" in
      AGENTS.md) agents_files+=("$ctx") ;;
      AGENTS.override.md) override_files+=("$ctx") ;;
    esac
  done < <(git ls-files -z --cached --others --exclude-standard -- 'AGENTS.md' '*/AGENTS.md' 'AGENTS.override.md' '*/AGENTS.override.md')
  # Tailles des AGENTS.md présents, par un seul wc -c (pas de fork par fichier), dans l'ordre de present ;
  # un wc qui échoue ou rend moins de tailles que de fichiers fait échouer le check.
  local present=() sizes
  for f in ${agents_files[@]+"${agents_files[@]}"}; do [[ -f "$f" ]] && present+=("$f"); done
  if (( ${#present[@]} > 0 )); then
    if sizes=$(wc -c -- "${present[@]}"); then
      i=0
      while read -r n _ && (( i < ${#present[@]} )); do agents_bytes+=("${n//[!0-9]/}"); i=$((i + 1)); done <<< "$sizes"
      (( ${#agents_bytes[@]} == ${#present[@]} )) \
        || fail "wc -c a rendu ${#agents_bytes[@]} taille(s) pour ${#present[@]} AGENTS.md : budget de Codex non vérifié"
    else
      sub_failed "les AGENTS.md" "$?" wc
    fi
  fi
  for f in ${override_files[@]+"${override_files[@]}"}; do
    [[ -f "$f" ]] && fail "$f versionnable : Codex le lit à la place d'AGENTS.md, Claude Code ne le lit pas ; fusionne-le dans AGENTS.md ou ajoute-le à .gitignore (usage local)"
  done
  for f in ${agents_files[@]+"${agents_files[@]}"}; do
    [[ -f "$f" ]] || continue
    case "$f" in */*) d="${f%/*}/" ;; *) d="" ;; esac
    if [[ ! -f "${d}CLAUDE.md" ]]; then
      fail "${d}CLAUDE.md manquant à côté de $f : il contient la ligne @AGENTS.md (sinon Claude Code ne lit pas $f dès qu'un CLAUDE.md existe ailleurs)"
    elif ! grep -qx '@AGENTS.md' "${d}CLAUDE.md"; then
      fail "${d}CLAUDE.md doit contenir la ligne @AGENTS.md"
    else
      while IFS= read -r line; do
        printf 'docs: avertissement, %sCLAUDE.md répète une ligne de %s : %s\n' "$d" "$f" "$line" >&2
      done < <(grep -vx '@AGENTS.md' "${d}CLAUDE.md" | grep -v '^[[:space:]]*$' | grep -Fxf - "$f" | sort -u)
    fi
    chain="" bytes=0 i=0
    for ctx in ${present[@]+"${present[@]}"}; do
      case "$ctx" in */*) chain="${ctx%/*}/" ;; *) chain="" ;; esac
      [[ "$d" == "$chain"* ]] && bytes=$((bytes + ${agents_bytes[$i]:-0}))
      i=$((i + 1))
    done
    (( bytes > max_bytes )) && fail "AGENTS.md de la racine à $f : $bytes octets (Codex en lit $max_bytes au plus, project_doc_max_bytes)"
  done

  # 3. Les commandes citées dans AGENTS.md existent dans le lanceur de tâches.
  if [[ -f AGENTS.md ]]; then
    local cmd runner task
    while IFS= read -r cmd; do
      runner=${cmd%% *}; task=${cmd##* }
      case "$runner" in
        bun|npm|pnpm|yarn)
          [[ -f package.json ]] || { fail "commande citée dans AGENTS.md sans package.json : $cmd"; continue; }
          command -v jq >/dev/null || blocked "jq absent (requis pour lire package.json)"
          jq -e --arg t "$task" '.scripts[$t]' package.json >/dev/null || fail "script absent de package.json : $cmd" ;;
        make) grep -qE "^${task}:" Makefile 2>/dev/null || fail "cible absente du Makefile : $cmd" ;;
        just) grep -qE "^${task}( |:)" justfile 2>/dev/null || fail "recette absente du justfile : $cmd" ;;
        task) grep -qE "^  ${task}:" Taskfile.yml 2>/dev/null || fail "tâche absente de Taskfile.yml : $cmd" ;;
      esac
    done < <(grep -oE '`(bun|npm|pnpm|yarn) run [A-Za-z0-9:_-]+|`(make|just|task) [A-Za-z0-9:_-]+' AGENTS.md | tr -d '`' | sort -u)
  fi

  # 4. Au moins un ADR (MADR) dans docs/adr/.
  # NNNN-titre.md (MADR) ou ADR-NNN-titre.md (convention déjà en place, vue sur moly-safety).
  compgen -G 'docs/adr/[0-9][0-9][0-9][0-9]-*.md' >/dev/null || compgen -G 'docs/adr/ADR-[0-9][0-9][0-9]-*.md' >/dev/null \
    || fail "aucun ADR dans docs/adr/ (format NNNN-titre.md ou ADR-NNN-titre.md)"

  # 5. Les liens Markdown internes existent (liens externes : lychee dans un job CI planifié).
  # Un seul awk (relancé par xargs si la liste dépasse une ligne de commande ; xargs sort non nul si un appel
  # échoue), puis une boucle sans fork. Un .md suivi mais supprimé du worktree est sauté.
  local md mds=() dir target path links rc entry
  # Un nom avec tabulation ou saut de ligne couperait mal la sortie « fichier<TAB>cible » : écarté, signalé.
  while IFS= read -r -d '' md; do
    [[ -f "$md" ]] || continue
    case "$md" in
      *$'\t'*|*$'\n'*) printf 'docs: avertissement, nom de fichier avec tabulation ou saut de ligne, liens non vérifiés : %q\n' "$md" >&2 ;;
      *) mds+=("$md") ;;
    esac
  done < <(git ls-files -z --cached --others --exclude-standard '*.md')
  if (( ${#mds[@]} > 0 )); then
    links=$(printf '%s\0' "${mds[@]}" | LC_ALL=C xargs -0 awk "$LINKS_AWK"); rc=$?
    if (( rc != 0 )); then
      sub_failed "les fichiers .md" "$rc" "xargs awk"
    elif [[ -n "$links" ]]; then
      while IFS= read -r entry; do
        md=${entry%%$'\t'*}; target=${entry#*$'\t'}
        case "$md" in */*) dir=${md%/*} ;; *) dir=. ;; esac
        path=${target%%#*}
        [[ -z "$path" || "$path" == *"<"* || "$path" == *" "* ]] && continue
        [[ -e "$dir/$path" ]] || fail "lien cassé dans $md : $target"
      done <<< "$links"
    fi
  fi

  # Un sous-processus qui échoue (code 139 d'un plantage) ne doit pas passer pour une liste vide.
  local rules rule
  rules=$(unchecked_rules); rc=$?
  if (( rc != 0 )); then
    sub_failed AGENTS.md "$rc" awk
  elif [[ -n "$rules" ]]; then
    while IFS= read -r rule; do
      printf 'docs: avertissement, règle sans check : %s\n' "$rule" >&2
    done <<< "$rules"
  fi

  if (( errors > 0 )); then printf 'docs: %d problème(s)\n' "$errors" >&2; exit 1; fi
  echo "docs: ok"
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/check-docs.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' check-docs >&2; exit 2; }
  exec bash "$st"
fi
if [[ "${1:-}" == "--unchecked-rules" ]]; then unchecked_rules; exit $?; fi
check

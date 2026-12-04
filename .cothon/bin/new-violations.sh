#!/usr/bin/env bash
# Seules les violations ajoutées bloquent : lance un contrôle sur la base de la branche et sur la branche,
# et n'échoue que sur les diagnostics ajoutés (spec docs/specs/violations-ajoutees, inspirée de sentinel).
# Usage : bash scripts/new-violations.sh [--base <ref>] [--format unix|tsc] -- <commande...>
#         bash scripts/new-violations.sh --selftest
# Branche : la commande tourne dans l'arbre de travail courant, tel quel. Base : dans un worktree git temporaire
# détaché sur la merge-base de HEAD et <ref> (défaut origin/HEAD, sinon origin/main, sinon main), où les fichiers
# ignorés par git et les symlinks non suivis de l'arbre courant sont liés par symlink. Les deux depuis la racine.
# Diagnostics (docs/reference/diagnostics.md) comptés par clé <fichier> TAB <message>, sans numéro de ligne ni,
# en format unix, les nombres isolés du message (mesures) ;
# les renommages (git diff -M, fichiers non suivis compris) reportent les clés de la base sur le nouveau nom.
# Format tsc : un diagnostic global (sans fichier) a la clé <global> TAB <ligne> ; une ligne d'erreur tsc illisible bloque,
# comme un diagnostic global, TS5xxx ou dans un *.json sur la branche (tsc n'a alors pas vérifié les types), ou un
# diagnostic TS1xxx (syntaxe ou grammaire) sur la branche (tsc a pu sauter les erreurs de type).
# Codes acceptés de la commande : 0 et 1 ; en format tsc, aussi 2 si la sortie contient un diagnostic tsc, global compris
# (TypeScript 5.x et 6.x sortent en 2 sur erreur avec --noEmit).
# Sortie : 0 aucun ajout, 1 au moins un ajout, 2 bloqué. Dépendances : bash, git. Pas de réseau (aucun fetch).
set -uo pipefail

tmp_root() { local t="${TMPDIR:-/tmp}"; printf %s "${t%/}"; }
blocked() { printf 'new-violations : BLOQUÉ : %s\n' "$1" >&2; exit 2; }

SEP=$'\037'

# Lignes de diagnostic d'un journal, une par ligne : <fichier> TAB <message> SEP <ligne complète>.
# $1 journal, $2 format, $3... préfixes absolus à retirer des chemins (worktree, racine).
# Format tsc : diagnostic localisé, ou global (sans fichier, ex. « error TS2688: … ») compté sous le fichier <global>,
# ligne entière en message ; les lignes de suite indentées ne comptent pas.
TSC_RE='^(.+)\(([0-9]+),([0-9]+)\): (.*)$'
TSC_GLOBAL_RE='^(error|warning|message) TS[0-9]+: .*$'

records() {
  local log="$1" fmt="$2" re line file msg p d ps=(); shift 2
  # Du plus long au plus court : le chemin logique (/var/…) est une sous-chaîne du physique (/private/var/…).
  while IFS= read -r p; do ps+=("$p"); done < <(for p in "$@"; do printf '%s\t%s\n' "${#p}" "$p"; done | sort -rn | cut -f2-)
  if [[ "$fmt" == tsc ]]; then re="$TSC_RE"; else re='^(.+):([0-9]+):([0-9]+): (.*)$'; fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ "$line" =~ $re ]]; then file="${BASH_REMATCH[1]}" msg="${BASH_REMATCH[4]}"
    elif [[ "$fmt" == tsc && "$line" =~ $TSC_GLOBAL_RE ]]; then file='<global>' msg="$line"
    else continue; fi
    for p in ${ps[@]+"${ps[@]}"}; do
      file="${file#"$p"/}"
      # Chemin absolu cité dans le message (TS18003, TS6059), seulement en début de chemin : après ', " ou espace.
      if [[ "$fmt" == tsc ]]; then
        for d in "'" '"' ' '; do msg="${msg//"$d$p/"/$d}"; done
        msg="${msg#"$p/"}"
      fi
    done
    printf '%s\t%s%s%s\n' "$file" "$msg" "$SEP" "$line"
  done < "$log" | if [[ "$fmt" == unix ]]; then normalize_key; else cat; fi
}

# Format unix : dans la clé, chaque nombre isolé du message devient « # » (mesures comme « too many lines (385) »
# ou « complexity of 29 ») ; une violation existante dont la mesure change n'est pas un ajout. La ligne affichée garde
# le nombre. Les nombres collés à un mot (TS2307, foo2) restent.
normalize_key() {
  awk -v S="$SEP" '{
    i = index($0, S); k = substr($0, 1, i - 1); t = index(k, "\t")
    m = substr(k, t + 1); out = ""
    while (match(m, /[0-9]+/)) {
      pre = substr(m, 1, RSTART - 1); post = substr(m, RSTART + RLENGTH)
      b = substr(pre, length(pre), 1); a = substr(post, 1, 1)
      if (b ~ /[A-Za-z_.]/ || a ~ /[A-Za-z_]/) out = out pre substr(m, RSTART, RLENGTH)
      else out = out pre "#"
      m = post
    }
    print substr(k, 1, t) out m S substr($0, i + 1)
  }'
}

# Format tsc : lignes qui portent une erreur tsc (« error TS… », couleurs retirées) sans être ni localisées ni globales
# (sortie --pretty, autre forme) ; elles bloquent au lieu d'être ignorées.
tsc_unreadable() {
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" =~ $TSC_RE || "$line" =~ $TSC_GLOBAL_RE ]] || printf '%s\n' "$line"
  done < "$1" | sed $'s/\033\\[[0-9;]*m//g' | grep -E '(^|[^A-Za-z])(error|warning) TS[0-9]+' | head -n 3
}

compare() {
  local base="" fmt=unix
  while (( $# )); do
    case "$1" in
      --base) (( $# >= 2 )) || blocked "--base attend une référence"; base="$2"; shift 2 ;;
      --format)
        (( $# >= 2 )) || blocked "--format attend unix ou tsc"
        [[ "$2" == unix || "$2" == tsc ]] || blocked "format inconnu '$2' (unix ou tsc)"
        fmt="$2"; shift 2 ;;
      --) shift; break ;;
      *) blocked "argument inconnu '$1' (la commande vient après --)" ;;
    esac
  done
  (( $# )) || blocked "commande manquante après --"
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || blocked "pas un dépôt git"
  if [[ -z "$base" ]]; then
    local r
    for r in origin/HEAD origin/main main; do
      git rev-parse --verify --quiet "$r^{commit}" >/dev/null && { base="$r"; break; }
    done
    [[ -n "$base" ]] || blocked "aucune référence de base (origin/HEAD, origin/main, main) : passe --base <ref>"
  fi
  git rev-parse --verify --quiet "$base^{commit}" >/dev/null || blocked "référence '$base' introuvable"
  local top mb short
  top=$(git rev-parse --show-toplevel) || blocked "racine du dépôt introuvable"
  mb=$(git -C "$top" merge-base HEAD "$base") || blocked "pas de merge-base entre HEAD et '$base'"
  short=$(git -C "$top" rev-parse --short "$mb")

  local work; work=$(mktemp -d "$(tmp_root)/new-violations.XXXXXX") || blocked "mktemp"
  local wt="$work/base"
  # Pas de « worktree prune » : il retirerait aussi les worktrees de l'utilisateur dont le dossier est absent.
  cleanup() { git -C "$top" worktree remove --force "$wt" >/dev/null 2>&1; rm -rf "$work"; }
  trap cleanup EXIT
  trap 'exit 2' HUP INT TERM
  git -C "$top" worktree add -q --detach "$wt" "$mb" 2>"$work/worktree.log" || blocked "git worktree add a échoué : $(cat "$work/worktree.log")"

  # Fichiers ignorés par git (node_modules, .env...) et symlinks non suivis : liés, pas copiés.
  local f
  while IFS= read -r -d '' f; do
    f="${f%/}"
    [[ -e "$wt/$f" || -L "$wt/$f" ]] && continue
    mkdir -p "$wt/$(dirname "$f")" && ln -s "$top/$f" "$wt/$f"
  done < <(git -C "$top" ls-files -z --others --ignored --exclude-standard --directory
           git -C "$top" ls-files -z --others --exclude-standard | while IFS= read -r -d '' f; do
             [[ -L "$top/$f" ]] && printf '%s\0' "$f"; done)

  local side dir rc
  for side in branche base; do
    if [[ "$side" == branche ]]; then dir="$top"; else dir="$wt"; fi
    (cd "$dir" && "$@") > "$work/$side.log" 2>&1; rc=$?
    if [[ "$fmt" == tsc && -n "$(tsc_unreadable "$work/$side.log")" ]]; then
      tsc_unreadable "$work/$side.log" >&2
      blocked "ligne d'erreur tsc illisible sur la $side (ni « fichier(ligne,colonne): », ni globale ; sortie --pretty ?)"
    fi
    # tsc 5.x et 6.x : 2 = DiagnosticsPresent_OutputsGenerated (sortie de --noEmit avec erreurs) ; 3 et 4 bloquent.
    if [[ "$fmt" == tsc ]] && (( rc == 2 )) && [[ -n "$(records "$work/$side.log" tsc)" ]]; then rc=1; fi
    if (( rc != 0 && rc != 1 )); then
      tail -n 5 "$work/$side.log" >&2
      blocked "la commande sort avec le code $rc sur la $side (\`$*\`)"
    fi
  done

  records "$work/branche.log" "$fmt" "$top" "$(cd "$top" && pwd -P)" > "$work/branche.rec"
  records "$work/base.log" "$fmt" "$wt" "$(cd "$wt" && pwd -P)" > "$work/base.rec"
  # tsc ne calcule pas les diagnostics sémantiques quand la configuration en porte un (global, localisé dans le
  # fichier passé par -p, quel que soit son nom, ou d'options TS5xxx) : un tel diagnostic persistant masquerait toute
  # nouvelle erreur de type. Prudent : tout diagnostic dans un *.json, ou TS5xxx, de la branche bloque (D11).
  if [[ "$fmt" == tsc ]]; then
    local sem
    sem=$(awk -F '\t' -v S="$SEP" '$1 == "<global>" || $1 ~ /\.json$/ || $2 ~ /^(error|warning|message) TS5[0-9][0-9][0-9]:/ {
      print substr($0, index($0, S) + 1); exit }' "$work/branche.rec")
    [[ -n "$sem" ]] && blocked "vérification sémantique non faite : $sem (tsc saute les erreurs de type quand la configuration a un diagnostic global, d'options TS5xxx ou dans un *.json ; corrige-le d'abord)"
    # Une erreur de syntaxe saute aussi les erreurs de type ; la sortie ne la distingue pas d'une erreur de grammaire,
    # donc tout TS1xxx (1000 à 1999) de la branche bloque (D12).
    sem=$(awk -F '\t' -v S="$SEP" '$2 ~ /^(error|warning|message) TS1[0-9][0-9][0-9]:/ {
      print substr($0, index($0, S) + 1); exit }' "$work/branche.rec")
    [[ -n "$sem" ]] && blocked "vérification sémantique incomplète : $sem (tsc a pu sauter les erreurs de type à cause de cette erreur de syntaxe ou de grammaire ; corrige-la d'abord)"
  fi
  # Renommages depuis la merge-base, arbre de travail compris : ancien TAB nouveau. Un mv non indexé laisse le nouveau
  # nom non suivi : il est marqué « intent-to-add » (git add -N) dans une copie de l'index, jamais dans celui de
  # l'utilisateur, pour que git diff -M l'apparie à l'ancien. Chemins littéraux (« :(glob)x » n'est pas un motif),
  # dépôt imbriqué (listé « dir/ ») écarté, --ignore-errors : une entrée refusée n'arrête pas les autres. Celles qui
  # restent non suivies dans la copie, dépôts imbriqués compris, sont notées : un ajout sur l'une d'elles, ou sous
  # l'un d'eux, bloque (D9, D11). Un nom à tabulation ou saut de ligne ne tient pas dans ces listes : bloqué (D11).
  local st old new idx
  idx=$(git -C "$top" rev-parse --path-format=absolute --git-path index) || blocked "index git introuvable"
  if [[ -f "$idx" ]]; then cp "$idx" "$work/index" || blocked "copie de l'index"; fi
  others() {  # fichiers non suivis selon la copie de l'index, séparés par NUL ; dépôt imbriqué listé « dir/ »
    GIT_INDEX_FILE="$work/index" git -C "$top" ls-files -z --others --exclude-standard > "$work/others" \
      || blocked "git ls-files des fichiers non suivis a échoué"
  }
  odd() { [[ "$1" == *$'\n'* || "$1" == *$'\t'* ]]; }
  others
  while IFS= read -r -d '' f; do [[ "$f" == */ ]] || printf '%s\0' "$f"; done < "$work/others" > "$work/untracked"
  if [[ -s "$work/untracked" ]]; then
    GIT_LITERAL_PATHSPECS=1 GIT_INDEX_FILE="$work/index" git -C "$top" add -N --ignore-errors \
      --pathspec-from-file="$work/untracked" --pathspec-file-nul > "$work/add.log" 2>&1
  fi
  others
  while IFS= read -r -d '' f; do
    odd "$f" && blocked "entrée non suivie restée hors de l'index temporaire, nom avec tabulation ou saut de ligne : $(printf %q "$f")"
    printf '%s\n' "$f"
  done < "$work/others" > "$work/skipped"
  while IFS= read -r -d '' st; do
    IFS= read -r -d '' old || break
    if [[ "$st" == R* ]]; then
      IFS= read -r -d '' new || break
      odd "$old$new" && blocked "renommage avec tabulation ou saut de ligne dans le nom : $(printf %q "$old") -> $(printf %q "$new")"
      printf '%s\t%s\n' "$old" "$new"
    fi
  done < <(GIT_INDEX_FILE="$work/index" git -C "$top" diff -z -M --name-status "$mb") > "$work/renames"

  awk -v S="$SEP" -v ren="$work/renames" -v base="$work/base.rec" -v short="$short" -v skip="$work/skipped" '
    BEGIN {
      while ((getline l < ren) > 0) { split(l, a, "\t"); rn[a[1]] = a[2] }
      while ((getline l < base) > 0) {
        k = substr(l, 1, index(l, S) - 1); f = substr(k, 1, index(k, "\t") - 1)
        if (f in rn) k = rn[f] substr(k, length(f) + 1)
        nb[k]++
      }
      while ((getline l < skip) > 0) { sk[l] = 1; if (l ~ /\/$/) sd[++nd] = l }
    }
    function skipped(f,   j) {
      if (f in sk) return 1
      for (j = 1; j <= nd; j++) if (substr(f, 1, length(sd[j])) == sd[j]) return 1
      return 0
    }
    {
      i = index($0, S); k = substr($0, 1, i - 1)
      if (!(k in nr)) order[++n] = k
      nr[k]++; lines[k, nr[k]] = substr($0, i + 1)
    }
    END {
      for (j = 1; j <= n; j++) {
        k = order[j]; f = substr(k, 1, index(k, "\t") - 1)
        if (nr[k] > nb[k] && skipped(f) && !(f in bad)) { bad[f] = 1; nbad = nbad (nbad == "" ? "" : ", ") f }
      }
      if (nbad != "") { print nbad; exit 3 }
      for (j = 1; j <= n; j++) {
        k = order[j]; add = nr[k] - nb[k]
        if (add > 0) { for (m = 1; m <= add; m++) print lines[k, m]; A += add }
        B += (nr[k] < nb[k] ? nr[k] : nb[k])
      }
      for (k in nb) if (nb[k] > nr[k]) C += nb[k] - nr[k]
      printf "new-violations : %d ajoutée(s), %d déjà présente(s) sur la base (%s), %d disparue(s)\n", A, B, short, C
      exit (A > 0)
    }' "$work/branche.rec" > "$work/result"
  rc=$?
  if (( rc == 3 )); then
    [[ -s "$work/add.log" ]] && tail -n 5 "$work/add.log" >&2
    blocked "renommage invérifiable : git add -N refuse $(cat "$work/result") dans la copie de l'index, ses violations ne peuvent pas être dites ajoutées"
  fi
  cat "$work/result"
  exit "$rc"  # dans la fonction : le trap EXIT voit encore ses variables locales
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu par l'atelier de cothon, hors du paquet installé : c'est lui qui dit où (D23).
  st="${COTHON_SELFTEST_DIR:-}/new-violations.test.sh"
  [[ -n "${COTHON_SELFTEST_DIR:-}" && -f "$st" ]] \
    || { printf '%s : --selftest demande un checkout de cothon (lancé par « cothon check » depuis ce checkout)\n' new-violations >&2; exit 2; }
  exec bash "$st"
fi
compare "$@"

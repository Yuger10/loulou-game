#!/usr/bin/env bash
# Contrôles qualité à la manière de sentinel (spec controles-qualite, ADR 0013).
# Usage : bash scripts/quality-check.sh <famille> [--project <chemin>]
#         bash scripts/quality-check.sh rapport [--project <chemin>] [--base <ref>]
#         bash scripts/quality-check.sh --pin-secrets <version>   (épingle l'outil de la famille secrets)
#         bash scripts/quality-check.sh --selftest
# Familles : complexite, code-mort, duplication, sql (règles maison, puis l'outil), env (bash et git), secrets.
# Une famille écrit une ligne par constat au format unix (docs/reference/diagnostics.md), chemin relatif
# à la racine du projet ; sortie 0 aucun constat, 1 au moins un, 2 bloqué. Le rapport imprime un tableau
# Markdown, une ligne par famille ; il mesure sans juger : sortie 0, ou 2 si une famille est bloquée.
# Configuration déclarée : .cothon/quality.conf, lignes « cle = valeur » (sql_glob, env_ignore, et celles de l'adaptateur).
# Port tooling (ADR 0024) : les outils, leurs versions et leur lecture viennent de l'adaptateur déclaré par
# « Outillage : <nom> » dans docs/factory/COTHON.md (« reference » sinon), qualite.sh et paquets.tsv de
# adapters/tooling/<nom>/, à côté du script (copie de presets.sh) ou dans le paquet de cothon.
# Outils : binaire du projet, sinon paquet ponctuel du gestionnaire déclaré (packageManager), à la version
# épinglée par l'adaptateur. Dépendances : bash, git, jq.
set -uo pipefail

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
HERE="$(dirname "$SELF")"
FAMILIES=(complexite code-mort duplication sql env secrets)
ENV_BUILTIN=NODE_ENV,CI,TZ,MODE,DEV,PROD,SSR,BASE_URL
UNIX_RE='^.+:[0-9]+:[0-9]+: .+$'

blocked() { printf 'quality-check : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
# Remplacement littéral, portable de bash 3.2 à 5.2 : sous 3.2, des guillemets dans la valeur d'un remplacement
# global restent du texte ; sous 5.2, un & non protégé y vaut le motif. Écrit dans la variable $1 le texte $2
# où chaque {$3} devient $4. Avance sur la partie restante : une valeur qui contient le motif ne boucle pas.
lit_replace() {
  local lr_rest="$2" lr_out="" lr_m="{$3}"
  while [[ "$lr_rest" == *"$lr_m"* ]]; do
    lr_out="$lr_out${lr_rest%%"$lr_m"*}$4"
    lr_rest="${lr_rest#*"$lr_m"}"
  done
  printf -v "$1" '%s' "$lr_out$lr_rest"
}
note_tool() { [[ -n "${QC_TOOL_FILE:-}" ]] && printf '%s\n' "$1" > "$QC_TOOL_FILE"; return 0; }
last_err() { grep -v '^[[:space:]]*$' "$TMP/err" 2>/dev/null | tail -1 | cut -c1-160; }

# Texte « Que faire » par famille (recopié de docs/reference/controles-qualite.md) ; l'adaptateur précise
# celui des familles dont le conseil nomme son outil.
todo() {
  local t; t=$(declare -F qc_todo >/dev/null && qc_todo "$1"); [[ -n "$t" ]] && { printf '%s\n' "$t"; return 0; }
  case "$1" in
    complexite) echo "Découper la fonction ou le module signalé ; casser un cycle d'import par un module commun" ;;
    code-mort) echo "Supprimer le fichier, l'export ou la dépendance inutilisés" ;;
    duplication) echo "Extraire la partie commune dans une fonction ou un module partagé, ou décider par écrit dans SPEED.md que la copie reste" ;;
    sql) echo "Réécrire la migration (index concurrent, timeouts, colonne nullable puis remplie) ; ne jamais modifier une migration appliquée ; ou décider par écrit" ;;
    secrets) echo "Révoquer le secret chez son émetteur, puis le retirer du code (variable d'environnement)" ;;
    env) echo "Retirer le .env de git, déclarer la variable dans .env.example (vide si secret), retirer les variables mortes" ;;
  esac
}

# Configuration déclarée du projet (comportement 4).
SQL_GLOB='**/migrations/**/*.sql'; ENV_IGNORE=''
read_conf() {
  local f=.cothon/quality.conf line
  [[ -f "$f" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    [[ "$line" =~ ^[[:space:]]*$ ]] && continue
    [[ "$line" =~ ^[[:space:]]*([A-Za-z_]+)[[:space:]]*=[[:space:]]*(.*)$ ]] || blocked "$f : ligne illisible : $line"
    local k="${BASH_REMATCH[1]}" v="${BASH_REMATCH[2]}"
    v="${v%"${v##*[![:space:]]}"}"
    case "$k" in
      sql_glob) SQL_GLOB="$v" ;;
      env_ignore) ENV_IGNORE="${v//[[:space:]]/}" ;;
      *) [[ "$(type -t qc_conf)" == function ]] && qc_conf "$k" "$v" \
           || blocked "$f : clé inconnue « $k » (clés : sql_glob, env_ignore${QC_CONF_KEYS:+, $QC_CONF_KEYS})" ;;
    esac
  done < "$f"
}

# Adaptateur du port tooling déclaré par le projet (spec coeur-hexagonal, D10 et D11) : son dossier dans ADAPTER,
# puis ses fonctions qc_<famille>, qc_todo et qc_pin_secrets (contrat : docs/reference/adaptateurs.md).
load_tooling() {
  local name d
  name=$(sed -n 's/^Outillage[[:space:]]*:[[:space:]]*//p' docs/factory/COTHON.md 2>/dev/null | head -1 | sed 's/[[:space:]]*$//')
  name="${name:-reference}"
  [[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || blocked "docs/factory/COTHON.md : « Outillage : $name » n'est pas un nom d'adaptateur"
  ADAPTER=""
  for d in "$HERE/adapters/tooling/$name" "$HERE/../adapters/tooling/$name"; do
    [[ -f "$d/qualite.sh" ]] && { ADAPTER=$(cd "$d" && pwd); break; }
  done
  [[ -n "$ADAPTER" ]] || blocked "adaptateur d'outillage « $name » introuvable (adapters/tooling/$name/qualite.sh, posé par presets.sh apply)"
  # shellcheck source=/dev/null
  source "$ADAPTER/qualite.sh" || blocked "$ADAPTER/qualite.sh illisible"
  [[ "$(declare -p QC_SOURCES 2>/dev/null)" == "declare -a"* ]] && (( ${#QC_SOURCES[@]} )) \
    || blocked "$ADAPTER/qualite.sh : QC_SOURCES, motifs des fichiers de code, absent ou vide"
}

# Commande d'un outil dans TOOL (tableau) et son nom affiché dans TOOL_NAME.
# $1 binaire, $2 paquet, $3 version épinglée (vide : le binaire du projet est obligatoire).
# Sans binaire du projet : la commande ponctuelle du gestionnaire déclaré, lue dans paquets.tsv de l'adaptateur.
resolve() {
  local bin="$1" pkg="$2" ver="$3" pm v cmd
  if [[ -x "node_modules/.bin/$bin" ]]; then
    TOOL=("node_modules/.bin/$bin")
    v=$(jq -r '.version // empty' "node_modules/$pkg/package.json" 2>/dev/null)
    TOOL_NAME="$bin@${v:-projet}"; note_tool "$TOOL_NAME"; return 0
  fi
  [[ -n "$ver" ]] || blocked "$bin absent du projet (node_modules/.bin/$bin)"
  pm=$(jq -r '.packageManager // empty' package.json 2>/dev/null); pm="${pm%%@*}"
  cmd=$(awk -F'\t' -v pm="$pm" '/^#/ || NF < 2 { next } $1 == pm { print $2; f = 1; exit } $1 == "*" && d == "" { d = $2 } END { if (!f && d != "") print d }' "$ADAPTER/paquets.tsv" 2>/dev/null)
  [[ -n "$cmd" ]] || blocked "$ADAPTER/paquets.tsv : aucune commande ponctuelle pour « ${pm:-aucun gestionnaire} »"
  lit_replace cmd "$cmd" paquet "$pkg"; lit_replace cmd "$cmd" version "$ver"
  read -r -a TOOL <<< "$cmd"
  command -v "${TOOL[0]}" >/dev/null || blocked "${TOOL[0]} absent : impossible de lancer $pkg@$ver"
  TOOL_NAME="$bin@$ver"; note_tool "$TOOL_NAME"
}

js_files() { git ls-files -z -- "${QC_SOURCES[@]}"; }
sql_files() { git ls-files -z -- ":(glob)$SQL_GLOB"; }
count0() { tr -cd '\0' | wc -c | tr -d ' '; }

# Famille lancée par l'adaptateur ; une fonction absente bloque, jamais zéro constat par défaut.
by_adapter() {
  declare -F "$1" >/dev/null || blocked "l'adaptateur d'outillage $ADAPTER ne fournit pas $1"
  "$@"
}
fam_complexite() { by_adapter qc_complexite; }
fam_code_mort() { by_adapter qc_code_mort; }
fam_duplication() { by_adapter qc_duplication; }

fam_sql() {
  local files=() f
  while IFS= read -r -d '' f; do files+=("$f"); done < <(sql_files)
  sql_house_rules "${files[@]+"${files[@]}"}"
  (( ${#files[@]} )) || { note_tool "${QC_SQL_TOOL:+$QC_SQL_TOOL }(non lancé : aucun fichier)"; return 0; }
  by_adapter qc_sql "${files[@]}"
}

fam_env() {
  local f base keys="" srcs=()
  note_tool bash
  while IFS= read -r -d '' f; do
    base="${f##*/}"
    if [[ "$base" =~ ^\.env(\..+)?$ && ! "$base" =~ \.(example|sample|template)$ ]]; then
      printf "%s:1:1: fichier d'environnement suivi par git [Error/env(fichier-commite)]\n" "$f"   # E1
    fi
    if [[ "$base" == .env.example || "$base" =~ ^\.env\..+\.example$ ]]; then
      # « NOM= » déclare une variable ; « # NOM=valeur » aussi : variable optionnelle, avec son défaut dans le code.
      keys+=$(sed -n 's/^#\{0,1\}[[:space:]]*\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' "$f" | tr '\n' ',')
    fi
  done < <(git ls-files -z)
  # E2 : lectures non déclarées, une par couple (fichier, nom), à la première lecture.
  while IFS= read -r -d '' f; do [[ -f "$f" ]] && srcs+=("$f"); done < <(js_files)
  if (( ${#srcs[@]} )); then
    awk -v skip=",$ENV_BUILTIN,$ENV_IGNORE,$keys," -v q="'" '
      BEGIN { re = "process[.]env[.][A-Za-z_][A-Za-z0-9_]*|process[.]env[[][\"" q "][A-Za-z_][A-Za-z0-9_]*[\"" q "][]]|import[.]meta[.]env[.][A-Za-z_][A-Za-z0-9_]*" }
      {
        line = $0; off = 0
        while (match(line, re)) {
          m = substr(line, RSTART, RLENGTH); col = off + RSTART
          if (substr(m, 1, 12) == "process.env[") name = substr(m, 14, length(m) - 15)
          else { name = m; sub(/^(process[.]env[.]|import[.]meta[.]env[.])/, "", name) }
          if (index(skip, "," name ",") == 0 && !((FILENAME SUBSEP name) in seen)) {
            seen[FILENAME, name] = 1
            printf "%s:%d:%d: variable %s lue sans être déclarée dans .env.example [Warning/env(variable-non-declaree)]\n", FILENAME, FNR, col, name
          }
          off += RSTART + RLENGTH - 1; line = substr(line, RSTART + RLENGTH)
        }
      }' "${srcs[@]}"
  fi
  env_contracts
  [[ "$(type -t qc_env_rules)" == function ]] && qc_env_rules
  return 0
}

# Règles maison de la famille sql (spec cothon-0.13, B1 ; règles de sentinel, sql-adoption) : S1 et S2 ici, les autres dans l'adaptateur.
# Base des migrations : QC_BASE, sinon la merge-base avec origin/HEAD, origin/main ou main ; aucune : règles sans base sautées.
sql_base() {
  local r
  for r in "${QC_BASE:-}" origin/HEAD origin/main main; do
    [[ -n "$r" ]] || continue
    git merge-base HEAD "$r" 2>/dev/null && return 0
  done
  return 1
}
sql_house_rules() {
  local base="" f d st old new col
  base=$(sql_base) || base=""
  # S1 applied-migration-changed : une migration présente sur la base, modifiée, renommée ou supprimée.
  if [[ -n "$base" ]]; then
    while IFS=$'\t' read -r st old new; do
      case "$st" in
        M) printf '%s:1:1: migration déjà appliquée modifiée : écrire une nouvelle migration [Error/sql(migration-appliquee-modifiee)]\n' "$old" ;;
        D) printf '%s:1:1: migration déjà appliquée supprimée : historique réécrit [Error/sql(migration-appliquee-modifiee)]\n' "$old" ;;
        R*) printf '%s:1:1: migration déjà appliquée renommée depuis %s : historique réécrit [Error/sql(migration-appliquee-modifiee)]\n' "$new" "$old" ;;
      esac
    done < <(git diff --name-status -M "$base" -- ":(glob)$SQL_GLOB" 2>/dev/null)
  fi
  # S2 update-delete-sans-where : dans une migration, UPDATE ou DELETE sans WHERE (toute la table).
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    awk -v f="$f" 'BEGIN { RS = ";" } {
        st = $0; pre = st; match(pre, /^[[:space:]]*/); pre = substr(pre, 1, RLENGTH)
        first = cur + gsub(/\n/, "", pre) + 1
        gsub(/--[^\n]*/, "", st); u = toupper(st)
        if (u ~ /(^|[^A-Z_])(UPDATE[[:space:]]+[^[:space:]]+[[:space:]]+SET|DELETE[[:space:]]+FROM)[[:space:]]/ && u !~ /(^|[^A-Z_])WHERE([^A-Z_]|$)/)
          printf "%s:%d:1: UPDATE ou DELETE sans WHERE : toute la table est touchée [Warning/sql(update-delete-sans-where)]\n", f, first
        cur += gsub(/\n/, "\n", $0)
      }' "$f"
  done
  # Règles propres à l'outil de migration du projet, s'il en a (adaptateur).
  [[ "$(type -t qc_sql_rules)" == function ]] && qc_sql_rules "$base" "$@"
  return 0
}

# E4 à E6 : les contrats (.env.example, .env.*.example), règles 6, 4 et 5 de sentinel (docs/env-adoption.md).
SECRET_RE='(SECRET|TOKEN|PASSWORD|PRIVATE_?KEY|ACCESS_?KEY|API_?KEY)'
PUBLIC_RE='^(VITE_|PUBLIC_|NEXT_PUBLIC_|REACT_APP_)'
env_contracts() {
  local f n name val line
  while IFS= read -r -d '' f; do
    [[ -f "$f" ]] || continue
    n=0
    while IFS= read -r line || [[ -n "$line" ]]; do
      n=$((n + 1))
      [[ "$line" =~ ^(#?)[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
      local commented="${BASH_REMATCH[1]}"; name="${BASH_REMATCH[2]}"; val="${BASH_REMATCH[3]}"
      val="${val%%[[:space:]]#*}"; val="${val#\"}"; val="${val%\"}"; val="${val#\'}"; val="${val%\'}"
      if [[ "$name" =~ $SECRET_RE ]]; then
        if [[ "$name" =~ $PUBLIC_RE ]]; then                                                   # E6
          printf '%s:%d:1: %s : secret exposé au navigateur par son préfixe public, à revoir [Warning/env(secret-public)]\n' "$f" "$n" "$name"
        elif [[ -z "$commented" && -n "$val" && ! "$val" =~ ^([<].*[>]|\$\{.*\}|x+|changeme|CHANGEME)$ ]]; then   # E4
          printf '%s:%d:1: %s : secret avec une valeur commitée dans le contrat, à vider [Error/env(secret-non-vide)]\n' "$f" "$n" "$name"
        fi
      fi
      # E5 : déclarée, lue nulle part (ni code, ni conteneur, ni CI, ni config) hors des fichiers d'environnement.
      if ! git grep -qwF "$name" -- . ':(exclude,glob)**/.env*' ':(exclude,glob)**/*.env' 2>/dev/null; then
        printf '%s:%d:1: %s déclarée mais lue nulle part [Warning/env(variable-morte)]\n' "$f" "$n" "$name"
      fi
    done < "$f"
  done < <(git ls-files -z -- ':(glob)**/.env.example' ':(glob)**/.env.*.example')
}

fam_secrets() { by_adapter qc_secrets; }

# Une famille : constats sur stdout, sortie 0, 1 ou 2.
family() {
  "fam_${1//-/_}" > "$TMP/out"
  cat "$TMP/out"
  [[ -s "$TMP/out" ]] && exit 1
  exit 0
}

cell() { printf '%s' "$1" | tr '|\n' '/ '; }

rapport() {
  local base="$1" f rc n add tool on nv="$HERE/new-violations.sh" blocked_any=0
  printf '| Famille | Constats | Ajoutés par la branche | Sur quoi | Outil | Que faire |\n'
  printf '|---|---|---|---|---|---|\n'
  for f in "${FAMILIES[@]}"; do
    rm -f "$TMP/tool"
    QC_TOOL_FILE="$TMP/tool" bash "$SELF" "$f" --project . > "$TMP/fam" 2> "$TMP/err"; rc=$?
    tool=$(cat "$TMP/tool" 2>/dev/null); tool="${tool:-–}"
    if (( rc == 2 )); then
      n="bloqué : $(sed -n 's/^quality-check : BLOQUÉ : //p' "$TMP/err" | tail -1)"; blocked_any=1
    else
      n=$(grep -cE "$UNIX_RE" "$TMP/fam")
    fi
    add="–"
    if [[ -n "$base" && $rc != 2 ]]; then
      if [[ ! -f "$nv" ]]; then
        add="bloqué : new-violations.sh absent"
      else
        QC_BASE="$base" bash "$nv" --base "$base" -- bash "$SELF" "$f" --project . > "$TMP/nv" 2>&1
        if (( $? == 2 )); then
          add="bloqué : $(sed -n 's/.*BLOQUÉ : //p' "$TMP/nv" | tail -1)"
        else
          add=$(sed -n 's/^new-violations : \([0-9][0-9]*\) ajoutée.*/\1/p' "$TMP/nv" | tail -1)
          add="${add:-bloqué : résumé de new-violations.sh illisible}"
        fi
      fi
    fi
    case "$f" in
      sql) on=$(sql_files | count0) ;;
      secrets) on=$(git ls-files -z | count0) ;;
      *) on=$(js_files | count0) ;;
    esac
    printf '| %s | %s | %s | %s fichiers | %s | %s |\n' "$f" "$(cell "$n")" "$(cell "$add")" "$on" "$(cell "$tool")" "$(todo "$f")"
  done
  exit $(( blocked_any ? 2 : 0 ))
}

cmd="${1:-}"; (( $# )) && shift
case "$cmd" in
  --selftest)
    # L'autotest est tenu dans le checkout de cothon, hors du paquet installé.
    st="$(cd "$HERE"/../.. 2>/dev/null && pwd)/scripts/test/quality-check.test.sh"
    [[ -f "$st" ]] || { printf '%s : --selftest demande un checkout de cothon (autotest absent : %s)\n' quality-check "$st" >&2; exit 2; }
    exec bash "$st" ;;
  --pin-secrets) TMP=""; load_tooling; by_adapter qc_pin_secrets "${1:-}"; exit 0 ;;
  complexite | code-mort | duplication | sql | env | secrets | rapport) ;;
  *) blocked "usage : quality-check.sh <complexite|code-mort|duplication|sql|env|secrets|rapport> [--project <chemin>] [--base <ref>] | --pin-secrets <version> | --selftest" ;;
esac
PROJ=.; BASE=""
while (( $# )); do
  case "$1" in
    --project) (( $# >= 2 )) || blocked "--project attend un chemin"; PROJ="$2"; shift 2 ;;
    --base) [[ "$cmd" == rapport ]] || blocked "--base n'existe que pour rapport"
      (( $# >= 2 )) || blocked "--base attend une référence"; BASE="$2"; shift 2 ;;
    *) blocked "argument inconnu : $1" ;;
  esac
done
cd "$PROJ" 2>/dev/null || blocked "projet introuvable : $PROJ"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || blocked "$PROJ n'est pas dans un dépôt git"
command -v jq >/dev/null || blocked "jq absent"
load_tooling
read_conf
TMP=$(mktemp -d "${TMPDIR:-/tmp}/quality-check.XXXXXX") || blocked "mktemp"
trap 'rm -rf "$TMP"' EXIT
if [[ "$cmd" == rapport ]]; then rapport "$BASE"; else family "$cmd"; fi

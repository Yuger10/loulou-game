# Adaptateur « reference » du port tooling (ADR 0010, ADR 0013, ADR 0024) : les familles de quality-check.sh
# qui lancent un outil. Sourcé par quality-check.sh, jamais lancé seul. Contrat : docs/reference/adaptateurs.md.
# quality-check.sh fournit : resolve <binaire> <paquet> <version> (remplit TOOL et TOOL_NAME), blocked,
# note_tool, last_err, UNIX_RE, HERE (dossier du script), ADAPTER (ce dossier) et TMP.
# Chaque qc_<famille> écrit ses constats au format unix sur stdout ; un outil qui n'a pas tourné bloque.

# La plus récente publiée au moins 7 jours avant l'écriture (npm view <paquet> time, 2026-11-25, journal du plan).
KNIP_VERSION=6.45.1
JSCPD_VERSION=5.4.3
SQUAWK_VERSION=2.73.0

# Texte « Que faire » propre à l'outil (docs/reference/controles-qualite.md) ; rien : le texte du cœur.
qc_todo() {
  case "$1" in
    code-mort) echo "Supprimer le fichier, l'export ou la dépendance ; si un outil l'utilise hors de la vue de knip, le déclarer dans la config de knip" ;;
    sql) echo "Réécrire la migration selon l'aide de squawk (index concurrent, timeouts, colonne nullable puis remplie) ; ne jamais modifier une migration appliquée ; Prisma : une valeur d'enum par migration, \$queryRaw au lieu de Unsafe ; ou décider par écrit" ;;
    env) echo "Retirer le .env de git, déclarer la variable dans .env.example (vide si secret), retirer les variables mortes, aligner FROM node sur .node-version, finir le Dockerfile par un USER non root et des COPY --chown" ;;
    secrets) echo "Révoquer le secret chez son émetteur, puis le retirer du code (variable d'environnement) ; un faux positif va dans .gitleaksignore avec son empreinte" ;;
  esac
}

qc_complexite() {
  local cfg=.cothon/presets/oxlint/qualite.json rc
  [[ -f "$cfg" ]] || cfg="$(cd "$HERE/.." && pwd)/presets/oxlint/qualite.json"
  [[ -f "$cfg" ]] || blocked "preset oxlint/qualite introuvable (preset oxlint/qualite, ou presets/ de cothon)"
  resolve oxlint oxlint ""
  "${TOOL[@]}" -c "$cfg" -f unix > "$TMP/raw" 2> "$TMP/err"; rc=$?
  (( rc <= 1 )) || blocked "$TOOL_NAME sort $rc : $(last_err)"
  grep -E "$UNIX_RE" "$TMP/raw"
}

qc_code_mort() {
  local rc
  resolve knip knip "$KNIP_VERSION"
  "${TOOL[@]}" --reporter json --no-exit-code > "$TMP/out.knip" 2> "$TMP/err"; rc=$?
  # Le JSON tient sur une ligne ; une config du projet chargée par knip peut écrire avant lui (dotenv).
  grep '^{"issues"' "$TMP/out.knip" | tail -1 > "$TMP/raw"
  if (( rc != 0 )); then
    # Sortie 2 de knip : un plugin n'a pas pu charger une config du projet. Avec un JSON complet, les
    # constats restent, signalés partiels ; sans JSON, knip n'a pas tourné.
    # [[ -s ]] d'abord : jq 1.6 sort 0 avec -e sur une entrée vide.
    [[ -s "$TMP/raw" ]] && jq -e '.issues' "$TMP/raw" >/dev/null 2>&1 || blocked "$TOOL_NAME sort $rc : $(last_err)"
    grep '^ERROR' "$TMP/err" | sort -u | sed 's/^/quality-check : attention : knip : /' >&2
    note_tool "$TOOL_NAME (config du projet en erreur, résultats partiels)"
  fi
  jq -r '
    [["files", "fichier inutilisé"], ["exports", "export inutilisé"], ["types", "type exporté inutilisé"],
     ["dependencies", "dépendance inutilisée"], ["devDependencies", "dépendance de dev inutilisée"]] as $kinds
    | .issues[] | . as $i | $kinds[] | . as [$k, $lib]
    | ($i[$k] // [])[]
    | "\($i.file):\(.line // 1):\(.col // 1): \($lib) : \(.name) [Warning/knip(\($k))]"' "$TMP/raw" 2>/dev/null \
    || blocked "$TOOL_NAME : sortie JSON illisible ($(head -c 120 "$TMP/raw"))"
}

qc_duplication() {
  resolve jscpd jscpd "$JSCPD_VERSION"
  # jscpd respecte .gitignore par défaut (--no-gitignore pour l'inverse) ; -f : les mêmes fichiers que le dénominateur.
  "${TOOL[@]}" . -r json -o "$TMP/jscpd" --silent -f javascript,typescript,jsx,tsx > /dev/null 2> "$TMP/err" \
    || blocked "$TOOL_NAME sort $? : $(last_err)"
  [[ -f "$TMP/jscpd/jscpd-report.json" ]] || blocked "$TOOL_NAME n'a pas écrit jscpd-report.json"
  jq -r '.duplicates[] | .lines as $n | .firstFile as $a | .secondFile as $b
    | "\($a.name):\($a.start):1: \($n) lignes dupliquées avec \($b.name) [Warning/jscpd(clone)]",
      "\($b.name):\($b.start):1: \($n) lignes dupliquées avec \($a.name) [Warning/jscpd(clone)]"' \
    "$TMP/jscpd/jscpd-report.json" 2>/dev/null || blocked "$TOOL_NAME : rapport JSON illisible"
}

QC_SQL_TOOL=squawk   # nommé dans le rapport quand aucune migration ne le fait lancer
# $@ : les migrations retenues par sql_glob, au moins une (le cœur ne lance pas l'outil sans fichier).
qc_sql() {
  local rc
  resolve squawk squawk-cli "$SQUAWK_VERSION"
  "${TOOL[@]}" --reporter json --no-error-on-unmatched-pattern "$@" > "$TMP/raw" 2> "$TMP/err"; rc=$?
  (( rc <= 1 )) || blocked "$TOOL_NAME sort $rc : $(last_err)"
  # squawk compte lignes et colonnes à partir de 0 : le format unix à partir de 1.
  jq -r '.[] | "\(.file):\(.line + 1):\(.column + 1): \(.message | gsub("\n"; " ")) [\(if (.level | ascii_downcase) == "error" then "Error" else "Warning" end)/squawk(\(.rule_name))]"' \
    "$TMP/raw" 2>/dev/null || blocked "$TOOL_NAME : sortie JSON illisible ($(head -c 120 "$TMP/raw"))"
}

# Secrets : gitleaks, jamais le paquet npm du même nom (un autre projet). Binaire de la release GitHub,
# version et SHA-256 par plateforme épinglés dans gitleaks.pin (ce dossier), mis en cache dans ~/.cache/cothon/bin.
PIN_FILE="${QC_GITLEAKS_PIN:-$ADAPTER/gitleaks.pin}"
GITLEAKS_RELEASES=https://github.com/gitleaks/gitleaks/releases/download
pin_value() { sed -n "s/^$1[[:space:]]*=[[:space:]]*//p" "$PIN_FILE" 2>/dev/null | head -1; }
platform() {
  local os arch
  case "$(uname -s)" in Darwin) os=darwin ;; Linux) os=linux ;; *) return 1 ;; esac
  case "$(uname -m)" in arm64 | aarch64) arch=arm64 ;; x86_64 | amd64) arch=x64 ;; *) return 1 ;; esac
  printf '%s_%s' "$os" "$arch"
}
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
gitleaks_bin() {
  local v plat want cache tgz
  v=$(pin_value version); [[ -n "$v" ]] || blocked "gitleaks non épinglé : lance quality-check.sh --pin-secrets <version> ($PIN_FILE)"
  # Un gitleaks déjà présent à la version épinglée (CI, Homebrew) sert tel quel.
  if command -v gitleaks >/dev/null && [[ "$(gitleaks version 2>/dev/null)" == *"$v"* ]]; then
    TOOL=(gitleaks); TOOL_NAME="gitleaks@$v"; note_tool "$TOOL_NAME"; return 0
  fi
  plat=$(platform) || blocked "plateforme non prise en charge pour gitleaks : $(uname -sm)"
  want=$(pin_value "sha256_$plat"); [[ -n "$want" ]] || blocked "$PIN_FILE : pas de somme pour $plat"
  cache="${COTHON_CACHE:-$HOME/.cache/cothon}/bin/gitleaks-$v"
  if [[ ! -x "$cache/gitleaks" ]]; then
    command -v curl >/dev/null || blocked "curl absent : impossible de télécharger gitleaks $v"
    mkdir -p "$cache" || blocked "cache impossible : $cache"
    tgz="$TMP/gitleaks.tar.gz"
    curl -fsSL -o "$tgz" "$GITLEAKS_RELEASES/v$v/gitleaks_${v}_$plat.tar.gz" \
      || blocked "téléchargement de gitleaks $v ($plat) impossible"
    [[ "$(sha256 "$tgz")" == "$want" ]] || blocked "gitleaks $v ($plat) : somme SHA-256 différente de $PIN_FILE, binaire refusé"
    tar -xzf "$tgz" -C "$cache" gitleaks || blocked "archive gitleaks illisible"
  fi
  TOOL=("$cache/gitleaks"); TOOL_NAME="gitleaks@$v"; note_tool "$TOOL_NAME"
}
qc_secrets() {
  local rc
  gitleaks_bin
  # Les fichiers suivis seulement, tels qu'ils sont dans l'arbre de travail ; .gitleaksignore du projet respecté.
  mkdir -p "$TMP/tree" && git ls-files -z | tar --null -T - -cf - 2>/dev/null | tar -xf - -C "$TMP/tree" 2>/dev/null
  [[ -f .gitleaksignore ]] && cp .gitleaksignore "$TMP/tree/"
  ( cd "$TMP/tree" && "${TOOL[@]}" dir . --no-banner --redact --exit-code 0 --report-format json --report-path "$TMP/leaks.json" ) > /dev/null 2> "$TMP/err"; rc=$?
  (( rc == 0 )) || blocked "$TOOL_NAME sort $rc : $(last_err)"
  jq -r '.[] | "\(.File | sub("^\\./"; "")):\(.StartLine):\(.StartColumn): secret probable (\(.Description)) [Error/gitleaks(\(.RuleID))]"' "$TMP/leaks.json" 2>/dev/null \
    || blocked "$TOOL_NAME : rapport JSON illisible"
}
# --pin-secrets <version> : écrit gitleaks.pin depuis les sommes publiées de la release.
qc_pin_secrets() {
  local v="$1" sums plat
  [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || blocked "--pin-secrets attend une version x.y.z"
  sums=$(curl -fsSL "$GITLEAKS_RELEASES/v$v/gitleaks_${v}_checksums.txt") \
    || blocked "checksums de gitleaks $v introuvables sur GitHub"
  { printf '# gitleaks épinglé : version et SHA-256 des archives de la release GitHub (spec cothon-0.13, B6).\n'
    printf '# Monter de version : bash scripts/quality-check.sh --pin-secrets <version> (la plus récente publiée depuis au moins 7 jours).\n'
    printf '# Épinglé par quality-check.sh --pin-secrets le %s, depuis gitleaks_%s_checksums.txt de la release GitHub.\n' "$(date -u +%Y-%m-%d)" "$v"
    printf 'version = %s\n' "$v"
    for plat in darwin_arm64 darwin_x64 linux_arm64 linux_x64; do
      printf 'sha256_%s = %s\n' "$plat" "$(awk -v f="gitleaks_${v}_$plat.tar.gz" '$2 == f { print $1 }' <<< "$sums")"
    done; } > "$PIN_FILE"
  echo "quality-check : $PIN_FILE écrit (gitleaks $v)"
}

# Fichiers de code lus par les familles env et le dénominateur du rapport.
QC_SOURCES=('*.js' '*.jsx' '*.mjs' '*.cjs' '*.ts' '*.tsx')

# Clés de .cothon/quality.conf propres à l'adaptateur : docker_context (contexte de build des Dockerfile).
QC_CONF_KEYS=docker_context
DOCKER_CONTEXT=''
qc_conf() { case "$1" in docker_context) DOCKER_CONTEXT="$2" ;; *) return 1 ;; esac; }

# Famille env, règles des Dockerfile (E3, E7 à E9 ; règles 7, 9 et 10 de sentinel), après celles du cœur.
qc_env_rules() {
  local f base u docker=()
  while IFS= read -r -d '' f; do
    base="${f##*/}"
    [[ "$base" == Dockerfile || "$base" == *.Dockerfile || "$base" == Dockerfile.* ]] && docker+=("$f")
  done < <(git ls-files -z)
  # E3 : la dernière instruction USER manque ou vaut root ou 0.
  for f in "${docker[@]+"${docker[@]}"}"; do
    [[ -f "$f" ]] || continue
    u=$(awk 'toupper($1) == "USER" { u = $2 } END { print u }' "$f"); u="${u%%:*}"
    [[ -z "$u" || "$u" == root || "$u" == 0 ]] && printf '%s:1:1: dernière instruction USER absente ou root [Warning/env(dockerfile-root)]\n' "$f"
  done
  env_docker "${docker[@]+"${docker[@]}"}"
}

# Version de Node attendue : .node-version, .nvmrc, puis engines.node ; seulement les chiffres et les points.
node_expected() {
  local v=""
  [[ -f .node-version ]] && v=$(head -1 .node-version)
  [[ -z "$v" && -f .nvmrc ]] && v=$(head -1 .nvmrc)
  [[ -z "$v" && -f package.json ]] && v=$(jq -r '.engines.node // empty' package.json 2>/dev/null)
  v=$(grep -oE '[0-9]+(\.[0-9]+){0,2}' <<< "$v" | head -1)
  printf '%s' "$v"
}

# E7 à E9 : les Dockerfile, règles 7, 9 et 10 de sentinel.
env_docker() {
  local f expected ctx
  expected=$(node_expected)
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    ctx="${DOCKER_CONTEXT:-$(dirname "$f")}"
    awk -v f="$f" -v want="$expected" '
      function srcs(line,   n, i, a, out) {
        n = split(line, a, /[[:space:]]+/); out = ""
        for (i = 2; i < n; i++) if (a[i] !~ /^--/) out = out a[i] " "
        return out
      }
      { up = toupper($1) }
      up == "FROM" {
        stage++; user[stage] = ""; img = $2; sub(/^[^:]*node:/, "node:", img)
        if (want != "" && img ~ /^node:[0-9]/) {
          v = img; sub(/^node:/, "", v); sub(/[^0-9.].*$/, "", v)
          nv = split(v, dv, "."); nw = split(want, wv, "."); ok = 1
          for (i = 1; i <= nv && i <= nw; i++) if (dv[i] != wv[i]) ok = 0
          if (!ok) printf "%s:%d:1: FROM %s, alors que le projet attend Node %s [Error/env(version-node)]\n", f, NR, $2, want
        }
      }
      up == "USER" { user[stage] = $2 }
      up == "COPY" || up == "ADD" {
        line = $0; from = (line ~ /--from=/); chown = (line ~ /--chown=/)
        if (!from && up == "COPY") print "SRC\t" NR "\t" srcs(line)
        copies[stage] = copies[stage] NR ":" chown " "
      }
      END {
        u = user[stage]; sub(/:.*/, "", u)
        if (u != "" && u != "root" && u != "0") {
          n = split(copies[stage], c, " ")
          for (i = 1; i <= n; i++) { split(c[i], kv, ":"); if (kv[2] == 0) printf "%s:%d:1: COPY sans --chown dans l%cétage final non root [Warning/env(copy-sans-chown)]\n", f, kv[1], 39 }
        }
      }' "$f" > "$TMP/docker"
    grep -v $'^SRC\t' "$TMP/docker"
    while IFS=$'\t' read -r _ n list; do                                                        # E7
      for src in $list; do
        [[ "$src" == *'$'* || "$src" =~ ^https?:// ]] && continue
        compgen -G "$ctx/${src#/}" >/dev/null || printf "%s:%d:1: COPY %s : chemin absent du contexte de build %s [Error/env(copy-chemin-absent)]\n" "$f" "$n" "$src" "$ctx"
      done
    done < <(grep $'^SRC\t' "$TMP/docker")
  done
}

# Famille sql, règles Prisma (P1 à P4), après S1 et S2 du cœur. $1 base des migrations (vide : aucune), puis les migrations.
uses_prisma() {
  [[ -n "$(git ls-files -- ':(glob)**/*.prisma' | head -1)" ]] && return 0
  jq -e '((.dependencies // {}) + (.devDependencies // {})) | has("@prisma/client") or has("prisma")' package.json >/dev/null 2>&1
}
qc_sql_rules() {
  local base="$1" f d col; shift
  uses_prisma || return 0
  # P1 dossier-sans-migration-sql (P3015) : un dossier de migrations Prisma sans migration.sql.
  while IFS= read -r d; do
    [[ -f "$d/migration.sql" ]] || printf '%s:1:1: dossier de migration Prisma sans migration.sql (P3015 au déploiement) [Error/sql(prisma-dossier-sans-sql)]\n' "$d"
  done < <(git ls-files -- ':(glob)**/migrations/*/*' | while IFS= read -r f; do
             top="${f%/*}"; [[ -n "$(git ls-files -- "${top%/*}/migration_lock.toml")" ]] && printf '%s\n' "$top"; done | sort -u)
  # P2 enum-utilisee-avant-commit (P3018) : ALTER TYPE … ADD VALUE puis la valeur utilisée dans la même migration.
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    awk -v f="$f" -v q="'" '
      toupper($0) ~ /ALTER[[:space:]]+TYPE.*ADD[[:space:]]+VALUE/ {
        if (match($0, q "[^" q "]+" q)) added[substr($0, RSTART, RLENGTH)] = NR
        next
      }
      { for (v in added) if (index($0, v)) { printf "%s:%d:1: valeur d%cenum %s ajoutée ligne %d puis utilisée dans la même migration (P3018) : la déplacer dans une migration suivante [Error/sql(prisma-enum-avant-commit)]\n", f, NR, 39, v, added[v]; delete added[v] } }' "$f"
  done
  # P3 sql-brut-non-sur : $queryRawUnsafe, $executeRawUnsafe, Prisma.raw( dans le code, hors tests.
  git grep -nE '\$(query|execute)RawUnsafe([^[:alnum:]_]|$)|Prisma\.raw\(' -- "${QC_SOURCES[@]}" ':!:**/*.test.*' ':!:**/*.spec.*' 2>/dev/null \
    | awk -F: '{ printf "%s:%s:1: SQL brut non paramétré ($queryRawUnsafe, $executeRawUnsafe ou Prisma.raw) : utiliser $queryRaw ou Prisma.sql [Error/sql(prisma-sql-brut)]\n", $1, $2 }'
  # P4 colonne-supprimee-encore-lue : DROP COLUMN dans une migration ajoutée par la branche, nom encore cité en SQL brut.
  [[ -n "$base" ]] || return 0
  while IFS= read -r f; do
    [[ -f "$f" ]] || continue
    grep -oiE 'DROP[[:space:]]+COLUMN[[:space:]]+(IF[[:space:]]+EXISTS[[:space:]]+)?"?[A-Za-z_][A-Za-z0-9_]*' "$f" | sed -E 's/.*[[:space:]]"?//' | sort -u \
    | while IFS= read -r col; do
        git grep -lE '\$(query|execute)Raw|Prisma\.sql' -- "${QC_SOURCES[@]}" 2>/dev/null \
          | xargs -r git grep -nwF "$col" -- 2>/dev/null \
          | awk -F: -v c="$col" -v m="$f" '{ printf "%s:%s:1: colonne %s supprimée par %s, encore citée dans un fichier de SQL brut [Warning/sql(prisma-colonne-supprimee-lue)]\n", $1, $2, c, m }'
      done
  done < <(git diff --name-only --diff-filter=A "$base" -- ":(glob)$SQL_GLOB" 2>/dev/null)
}

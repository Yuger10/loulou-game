#!/usr/bin/env bash
# Preuve d'identité de l'outillage d'un projet (spec preuve-identite) : instantané, puis comparaison.
# Usage : bash scripts/prove-identity.sh snapshot <sortie> [--project <chemin>]
#         bash scripts/prove-identity.sh compare <avant> <après>
#         bash scripts/prove-identity.sh --selftest
# snapshot écrit dans <sortie> (vide ou absent) un fichier par mesure dont la config existe dans le projet,
# extra-<n>.txt (.cothon/identity.extra, une commande par ligne), plus skipped.txt (mesures sautées et raison).
# Port tooling (ADR 0024) : les mesures par outil sont la table identite.tsv de l'adaptateur déclaré par
# « Outillage : <nom> » dans docs/factory/COTHON.md (« reference » sinon), dans adapters/tooling/<nom>/,
# à côté du script (copie de presets.sh) ou dans le paquet de cothon.
# Les binaires sont ceux du projet (node_modules/.bin/<binaire>). Les fichiers de .cothon/probes/ sont posés
# à leur chemin relatif avant les mesures de diagnostics et extra, puis retirés, même en erreur.
# Sortie : snapshot 0 fait, 2 bloqué ; compare 0 identique, 1 différent, 2 bloqué.
# Dépendances : bash, git, jq.
set -uo pipefail

DIAG_RE='^[^ ]+:[0-9]+:[0-9]+: '
DIFF_MAX=200

blocked() { printf 'prove-identity : BLOQUÉ : %s\n' "$1" >&2; exit 2; }
HERE="$(cd "$(dirname "$0")" && pwd)"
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

# Table des mesures de l'adaptateur déclaré par le projet (spec coeur-hexagonal, D10 et D11), sans commentaires :
# une ligne par mesure, <config> <sortie> <binaire> <genre> <arguments> séparés par une tabulation.
measures_table() {
  local name d
  name=$(sed -n 's/^Outillage[[:space:]]*:[[:space:]]*//p' "$PROJ/docs/factory/COTHON.md" 2>/dev/null | head -1 | sed 's/[[:space:]]*$//')
  name="${name:-reference}"
  [[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || blocked "docs/factory/COTHON.md : « Outillage : $name » n'est pas un nom d'adaptateur"
  for d in "$HERE/adapters/tooling/$name" "$HERE/../adapters/tooling/$name"; do
    [[ -f "$d/identite.tsv" ]] || continue
    awk -F'\t' '/^#/ || NF == 0 { next } NF != 5 { exit 3 } { print }' "$d/identite.tsv" \
      || blocked "$d/identite.tsv : ligne sans ses cinq champs"
    return 0
  done
  blocked "adaptateur d'outillage « $name » introuvable (adapters/tooling/$name/identite.tsv, posé par presets.sh apply)"
}

# Fichiers d'une config : le fichier à la racine s'il existe ; avec *, les fichiers suivis dont le nom correspond.
config_files() {
  local cfg="$1" f
  if [[ "$cfg" == *'*'* ]]; then
    for f in "${TRACKED[@]+"${TRACKED[@]}"}"; do
      # shellcheck disable=SC2053
      [[ "$(basename "$f")" == $cfg && "/$f/" != */node_modules/* ]] && printf '%s\n' "$f"
    done
  else
    [[ -f "$PROJ/$cfg" ]] && printf '%s\n' "$cfg"
  fi
  return 0
}

# Mesures sautées (skipped.txt) : une ligne par config absente, ses sorties jointes, dans l'ordre de la table.
# $1 : « diagnostics » pour ces mesures, « autres » pour le reste.
skip_lines() {
  awk -F'\t' -v g="$1" '(g == "diagnostics") == ($4 == "diagnostics")' <<< "$TABLE" \
    | awk -F'\t' '{ if ($1 in s) s[$1] = s[$1] ", " $2; else { o[++n] = $1; s[$1] = $2 } } END { for (i = 1; i <= n; i++) print o[i] "\t" s[o[i]] }' \
    | while IFS=$'\t' read -r cfg sortie; do
        [[ -n "$(config_files "$cfg")" ]] && continue
        if [[ "$cfg" == *'*'* ]]; then
          printf '%s : aucun %s suivi par git\n' "${sortie%%--\{chemin\}*}" "$cfg"
        else
          printf '%s : %s absent\n' "$sortie" "$cfg"
        fi
      done
}

# Une mesure de la table pour une config présente. $1 config, $2 sortie, $3 binaire, $4 genre, $5 arguments.
run_measure() {
  local cfg="$1" sortie="$2" bin="$3" genre="$4" args="$5" f a dest cmd=()
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    # Découpe aux espaces d'abord, puis remplacement mot par mot, entre guillemets : un chemin garde ses espaces et ses &.
    local c="${f//\//--}" w=() i x
    lit_replace dest "$sortie" chemin "$c"
    cmd=(); [[ "$bin" == - ]] || cmd=("$PROJ/node_modules/.bin/$bin")
    if [[ "$args" != - ]]; then
      read -r -a w <<< "$args"
      for i in "${!w[@]}"; do lit_replace x "${w[i]}" fichier "$f"; w[i]="$x"; done
      cmd+=("${w[@]}")
    fi
    a="${w[*]+"${w[*]}"}"
    case "$genre" in
      diagnostics) measure "$bin" fusion "${cmd[@]}"; diagnostics > "$OUT/$dest" ;;
      config-json)
        measure "$bin $a" stdout "${cmd[@]}"
        jq -S 'del(.files)' "$RAW" > "$OUT/$dest" 2>/dev/null || blocked "$bin $a : sortie non JSON" ;;
      yaml-sans-extends)
        measure "$bin $a" stdout "${cmd[@]}"
        awk '/^extends:/ {s = 1; next} s && /^[^[:space:]]/ {s = 0} !s' "$RAW" > "$OUT/$dest" ;;
      fichier-json) jq -S . "$PROJ/$f" > "$OUT/$dest" || blocked "$f : JSON invalide" ;;
      code)
        (cd "$PROJ" && "${cmd[@]}") < /dev/null > /dev/null 2>&1
        printf 'exit %d\n' "$?" > "$OUT/$dest" ;;
      *) blocked "identite.tsv : genre inconnu « $genre » ($sortie)" ;;
    esac
  done < <(config_files "$cfg")
}

PROJ=""
RAW=""
OUT=""
TABLE=""
TRACKED=()
PROBES=()      # sondes posées, chemins relatifs au projet
PROBE_DIRS=()  # dossiers créés pour les poser, du plus haut au plus profond

# Retire les sondes et les dossiers créés pour elles (piège EXIT : aussi en erreur ou interruption).
remove_probes() {
  local i
  for (( i = ${#PROBES[@]} - 1; i >= 0; i-- )); do rm -f "$PROJ/${PROBES[i]}"; done
  for (( i = ${#PROBE_DIRS[@]} - 1; i >= 0; i-- )); do rmdir "$PROJ/${PROBE_DIRS[i]}" 2>/dev/null; done
  PROBES=(); PROBE_DIRS=()
}

# Sondes de .cothon/probes/ : liste (sortie standard), un chemin relatif par ligne.
probe_list() {
  [[ -d "$PROJ/.cothon/probes" ]] || return 0
  (cd "$PROJ/.cothon/probes" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
}

pose_probes() {
  local rel d part parts
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    d=""
    IFS=/ read -r -a parts <<< "$(dirname "$rel")"
    for part in "${parts[@]}"; do
      [[ "$part" == . ]] && continue
      d="${d:+$d/}$part"
      [[ -d "$PROJ/$d" ]] && continue
      mkdir "$PROJ/$d" || blocked "dossier $d impossible à créer pour la sonde $rel"
      PROBE_DIRS+=("$d")
    done
    PROBES+=("$rel")
    cp "$PROJ/.cothon/probes/$rel" "$PROJ/$rel" || blocked "sonde $rel impossible à poser"
  done < <(probe_list)
}

# Lance une commande depuis la racine du projet ; sortie brute dans $RAW. $1 : nom pour les messages ;
# $2 : « fusion » (stderr avec stdout, pour les diagnostics) ou « stdout ». Bloque sur un code autre que 0 ou 1.
measure() {
  local name="$1" mode="$2" rc; shift 2
  if [[ "$mode" == fusion ]]; then (cd "$PROJ" && "$@") < /dev/null > "$RAW" 2>&1; else (cd "$PROJ" && "$@") < /dev/null > "$RAW" 2>"$RAW.err"; fi
  rc=$?
  (( rc <= 1 )) || blocked "$name : sortie $rc (attendu 0 ou 1)"
}

# Lignes de diagnostic seules, triées.
diagnostics() { { grep -E "$DIAG_RE" "$RAW" || true; } | LC_ALL=C sort; }

snapshot() {
  local out="" proj="."
  while (( $# )); do
    case "$1" in
      --project) (( $# >= 2 )) || blocked "--project attend un chemin"; proj="$2"; shift 2 ;;
      -*) blocked "argument inconnu '$1'" ;;
      *) [[ -z "$out" ]] || blocked "une seule sortie : '$out' puis '$1'"; out="$1"; shift ;;
    esac
  done
  [[ -n "$out" ]] || blocked "usage : prove-identity.sh snapshot <sortie> [--project <chemin>]"
  command -v jq >/dev/null || blocked "jq absent"
  PROJ=$(cd "$proj" 2>/dev/null && pwd) || blocked "projet introuvable : $proj"
  git -C "$PROJ" rev-parse --is-inside-work-tree >/dev/null 2>&1 || blocked "$PROJ n'est pas un dépôt git (configs suivies par git)"
  if [[ -e "$out" ]]; then
    [[ -d "$out" ]] || blocked "$out existe et n'est pas un dossier"
    [[ -z "$(ls -A "$out")" ]] || blocked "$out existe et n'est pas vide"
  fi

  # Mesures déclarées par leur config ; binaire du projet exigé avant tout changement.
  local f extras=() line cfg sortie bin genre args first
  TRACKED=()
  while IFS= read -r -d '' f; do TRACKED+=("$f"); done < <(git -C "$PROJ" ls-files -z)
  TABLE=$(measures_table) || exit 2
  if [[ -f "$PROJ/.cothon/identity.extra" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
      extras+=("$line")
    done < "$PROJ/.cothon/identity.extra"
  fi
  while IFS=$'\t' read -r cfg sortie bin genre args; do
    [[ "$bin" == - ]] && continue
    first=$(config_files "$cfg" | head -1)
    [[ -n "$first" && ! -e "$PROJ/node_modules/.bin/$bin" ]] && blocked "$bin absent (node_modules/.bin/$bin) alors que $first existe"
  done <<< "$TABLE"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    [[ -e "$PROJ/$f" || -L "$PROJ/$f" ]] && blocked "sonde .cothon/probes/$f : $f existe déjà dans le projet"
  done < <(probe_list)

  mkdir -p "$out" && out=$(cd "$out" && pwd) || blocked "sortie $out impossible à créer"
  OUT="$out"
  RAW=$(mktemp "${TMPDIR:-/tmp}/prove-identity.XXXXXX") || blocked "mktemp"
  trap 'remove_probes; rm -f "$RAW" "$RAW.err"' EXIT
  trap 'exit 2' HUP INT TERM
  local skipped="$out/skipped.txt" n
  : > "$skipped"

  # Sondes posées pour les mesures de diagnostics et les mesures en plus, retirées juste après.
  pose_probes
  while IFS=$'\t' read -r cfg sortie bin genre args; do
    [[ "$genre" == diagnostics ]] && run_measure "$cfg" "$sortie" "$bin" "$genre" "$args"
  done <<< "$TABLE"
  skip_lines diagnostics >> "$skipped"
  if [[ ! -f "$PROJ/.cothon/identity.extra" ]]; then
    echo "extra : .cothon/identity.extra absent" >> "$skipped"
  elif (( ${#extras[@]} == 0 )); then
    echo "extra : aucune commande dans .cothon/identity.extra" >> "$skipped"
  else
    for (( n = 1; n <= ${#extras[@]}; n++ )); do
      measure "extra-$n ($(printf %s "${extras[n-1]}"))" fusion bash -c "${extras[n-1]}"; diagnostics > "$out/extra-$n.txt"
    done
  fi
  remove_probes
  while IFS=$'\t' read -r cfg sortie bin genre args; do
    [[ "$genre" == diagnostics ]] || run_measure "$cfg" "$sortie" "$bin" "$genre" "$args"
  done <<< "$TABLE"
  skip_lines autres >> "$skipped"

  printf 'prove-identity : instantané de %s dans %s\n' "$PROJ" "$out"
}

compare() {
  (( $# == 2 )) || blocked "usage : prove-identity.sh compare <avant> <après>"
  local a="$1" b="$2" f x y rc=0 diffs=()
  [[ -d "$a" ]] || blocked "dossier absent : $a"
  [[ -d "$b" ]] || blocked "dossier absent : $b"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    if [[ -f "$a/$f" && -f "$b/$f" ]] && cmp -s "$a/$f" "$b/$f"; then
      printf '✓ %s\n' "$f"
    else
      printf '✗ %s\n' "$f"; rc=1; diffs+=("$f")
    fi
  done < <({ ls -A "$a"; ls -A "$b"; } | LC_ALL=C sort -u)
  for f in "${diffs[@]+"${diffs[@]}"}"; do
    x="$a/$f"; y="$b/$f"; [[ -f "$x" ]] || x=/dev/null; [[ -f "$y" ]] || y=/dev/null
    diff -u "$x" "$y" | head -n "$DIFF_MAX"
  done
  return "$rc"
}

# Autotest sur un adaptateur factice, copié comme le pose presets.sh : genres de la table, sondes, extra,
# skipped.txt, compare et refus. Celui des mesures de l'adaptateur par défaut est tenu dans le dépôt cothon.
selftest() {
  local t ok=0 out p run
  t=$(mktemp -d "${TMPDIR:-/tmp}/prove-identity-selftest.XXXXXX") || exit 2
  p="$t/p"; mkdir -p "$p/.cothon/bin/adapters/tooling/factice" "$p/.cothon/probes/src/sonde" "$p/node_modules/.bin" "$p/docs/factory" "$p/m &1"
  git -C "$p" init -q . && git -C "$p" config user.email t@t.invalid && git -C "$p" config user.name t
  cp "$0" "$p/.cothon/bin/prove-identity.sh"; run=(bash "$p/.cothon/bin/prove-identity.sh")
  printf '%s\n' '# factice' \
    $'diag.conf\tdiag.txt\tdiag\tdiagnostics\t--unix' \
    $'conf*.json\tconf--{chemin}\tshow\tconfig-json\t-p {fichier}' \
    $'hook.yml\thook.yml\thook\tyaml-sans-extends\tdump' \
    $'fmt.json\tfmt.json\t-\tfichier-json\t-' \
    $'fmt.json\tfmt-code.txt\tfmt\tcode\t-' \
    $'absent.conf\tabsent.txt\tdiag\tdiagnostics\t-' > "$p/.cothon/bin/adapters/tooling/factice/identite.tsv"
  printf 'Outillage : factice\n' > "$p/docs/factory/COTHON.md"
  printf 'x\n' > "$p/diag.conf"; printf '{}\n' > "$p/m &1/conf.json"; printf 'h: 1\n' > "$p/hook.yml"
  printf '{ "b": 1, "a": 2 }\n' > "$p/fmt.json"; printf 'echo "e.c:1:1: extra"; echo bruit\n' > "$p/.cothon/identity.extra"
  printf 'sonde\n' > "$p/.cothon/probes/src/sonde/zz.c"; printf 'node_modules/\n' > "$p/.gitignore"
  git -C "$p" add -A && git -C "$p" commit -qm base
  printf '#!/usr/bin/env bash\necho bruit; echo "b.c:2:1: deux"; echo "a.c:1:1: un"\n[[ -f src/sonde/zz.c ]] && echo "src/sonde/zz.c:1:1: sonde"\nexit 1\n' > "$p/node_modules/.bin/diag"
  printf '#!/usr/bin/env bash\n[[ $# == 2 && -f "$2" ]] || exit 2\necho "{ \\"files\\": [1], \\"z\\": 1, \\"y\\": 2 }"\n' > "$p/node_modules/.bin/show"
  printf '#!/usr/bin/env bash\nprintf "extends:\\n  - l.yml\\nh: 1\\n"\n' > "$p/node_modules/.bin/hook"
  printf '#!/usr/bin/env bash\nexit 1\n' > "$p/node_modules/.bin/fmt"
  chmod +x "$p/node_modules/.bin/"*
  "${run[@]}" snapshot "$t/a" --project "$p" >/dev/null 2>&1 || { echo "selftest : snapshot échoue"; ok=1; }
  [[ "$(cat "$t/a/diag.txt" 2>/dev/null)" == "$(printf 'a.c:1:1: un\nb.c:2:1: deux\nsrc/sonde/zz.c:1:1: sonde')" ]] || { echo "selftest : diagnostics mal triés ou sonde absente"; ok=1; }
  [[ "$(cat "$t/a/extra-1.txt" 2>/dev/null)" == "e.c:1:1: extra" ]] || { echo "selftest : extra faux"; ok=1; }
  [[ "$(jq -c . "$t/a/conf--m &1--conf.json" 2>/dev/null)" == '{"y":2,"z":1}' ]] || { echo "selftest : config-json faux (chemin à espace et &, tri, files)"; ok=1; }
  [[ "$(cat "$t/a/hook.yml" 2>/dev/null)" == "h: 1" ]] || { echo "selftest : bloc extends gardé"; ok=1; }
  [[ "$(jq -c . "$t/a/fmt.json" 2>/dev/null)" == '{"a":2,"b":1}' && "$(cat "$t/a/fmt-code.txt" 2>/dev/null)" == "exit 1" ]] || { echo "selftest : fichier-json ou code faux"; ok=1; }
  [[ "$(cat "$t/a/skipped.txt" 2>/dev/null)" == "absent.txt : absent.conf absent" ]] || { echo "selftest : skipped.txt faux"; ok=1; }
  [[ -e "$p/src" || -n "$(git -C "$p" status --porcelain)" ]] && { echo "selftest : projet modifié par snapshot"; ok=1; }
  "${run[@]}" snapshot "$t/b" --project "$p" >/dev/null 2>&1
  "${run[@]}" compare "$t/a" "$t/b" >/dev/null 2>&1 || { echo "selftest : instantanés identiques jugés différents"; ok=1; }
  printf 'y\n' > "$t/b/diag.txt"
  out=$("${run[@]}" compare "$t/a" "$t/b" 2>&1); (( $? == 1 )) && grep -qx '✗ diag.txt' <<< "$out" || { echo "selftest : écart non détecté"; ok=1; }
  "${run[@]}" snapshot "$t/a" --project "$p" >/dev/null 2>&1; (( $? == 2 )) || { echo "selftest : sortie non vide acceptée"; ok=1; }
  rm "$p/node_modules/.bin/fmt"
  out=$("${run[@]}" snapshot "$t/c" --project "$p" 2>&1); (( $? == 2 )) && grep -qF 'fmt absent (node_modules/.bin/fmt) alors que fmt.json existe' <<< "$out" || { echo "selftest : binaire absent non bloqué"; ok=1; }
  printf 'Outillage : Faux Nom\n' > "$p/docs/factory/COTHON.md"
  out=$("${run[@]}" snapshot "$t/e" --project "$p" 2>&1); (( $? == 2 )) && grep -q "n'est pas un nom d'adaptateur" <<< "$out" || { echo "selftest : nom d'adaptateur invalide accepté"; ok=1; }
  printf 'Outillage : absent\n' > "$p/docs/factory/COTHON.md"
  out=$("${run[@]}" snapshot "$t/d" --project "$p" 2>&1); (( $? == 2 )) && grep -qF "adaptateur d'outillage « absent » introuvable" <<< "$out" || { echo "selftest : adaptateur absent non bloqué"; ok=1; }
  rm -rf "$t"
  (( ok == 0 )) && echo "prove-identity : selftest ok"
  exit "$ok"
}

case "${1:-}" in
  --selftest) selftest ;;
  snapshot) shift; snapshot "$@" ;;
  compare) shift; compare "$@" ;;
  *) blocked "usage : prove-identity.sh snapshot <sortie> [--project <chemin>] | compare <avant> <après> | --selftest" ;;
esac

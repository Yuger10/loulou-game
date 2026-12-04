#!/usr/bin/env bash
# Gestion des specs Cothon (periple, écriture du port tracking) ; work-status.sh les lit.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
reader="$here/work-status.sh"
fail() { printf 'cothon-specs : %s\n' "$*" >&2; exit 2; }
usage() {
  cat <<'HELP'
Usage : cothon-specs.sh [--project <dossier>] <commande>
  list | priority | index | check-index
  show <id> [--text]   (JSON, avec la vue de reprise dans « reprise » ; --text : lisible)
  create <slug> <titre> [feature|bug [requirements-first|design-first]]
  from <fiche> [<slug> [feature|bug [requirements-first|design-first]]]   (spec née d'une fiche)
  rate <slug> <impact> <complexité> <urgence> <confiance>   (1 à 5)
  depends <slug> [<dépendance> ...]
  task [<slug>] <T<n> ou numéro de case> <todo|doing|done>
  validate [<slug>] | complete [<slug>] | reopen [<slug>] | check [<slug>]
  check --files <fichier>   (specs et fiches listées, une par ligne : standard, hors brouillon ; fiches à en-tête type)
  check-fiche <chemin>      (fiche de docs/bibliotheque/, section « Fiche » du standard)
  use <slug> | use --clear | active
  import-conductor [--dry-run]   (copie conductor/tracks/ en specs, tout ou rien)
  <slug> omis : spec active (PERIPLE_SPEC, .cothon/untracked/spec-active, branche spec/<slug>)
HELP
}
# Contrôle d'une spec et de son plan au standard (periple/standard.md), en lecture seule. Une ligne par écart :
# « <rang du fichier>\t<ligne>\t<rang de la règle>\t<ordre de lecture>\t<fichier>:<ligne>: <écart> », triée ensuite.
# Lancé après FVAL_AWK (cite). fre : forme d'un chemin de fiche ; ENVIRON["FV"] : champ fiche, guillemets retirés.
IFS= read -r -d '' CHECK_AWK <<'AWK' || true
function out(f, l, r, t) { print f "\t" l "\t" r "\t" (++seq) "\t" (f == 1 ? sf : pf) ":" l ": " t }
function trimr(s) { sub(/[[:space:]]+$/, "", s); return s }
# Clôtures de code lues comme work-status.sh : la ligne de clôture est sautée, F tient le bloc ouvert.
function fence(l,   s, m) {
  if (l !~ /^[[:space:]]*(\140\140\140|~~~)/) return 0
  s = l; sub(/^[[:space:]]*/, "", s); m = substr(s, 1, 1)
  if (F == "") F = m
  else if (m == F && s ~ /^(\140\140\140+|~~~+)[[:space:]]*$/) F = ""
  return 1
}
# Forme EARS : « SHALL » une seule fois, du texte après ; « IF » suivi de « THEN » avant « SHALL ».
function ears(t,   p, q) {
  p = index(t, " SHALL "); if (!p || index(substr(t, p + 1), " SHALL ")) return 0
  if (substr(t, p + 7) !~ /[^[:space:]]/) return 0
  if (substr(t, 1, 3) == "IF ") { q = index(t, " THEN "); if (!q || q > p) return 0 }
  return 1
}
FILENAME == ARGV[1] { S[++ns] = $0; next }
{ P[++np] = $0 }
END {
  # En-tête, comme work-status.sh : première occurrence, commentaire et espaces de fin retirés ; vide vaut absent.
  body = 1
  if (S[1] == "---") for (i = 2; i <= ns; i++) if (S[i] ~ /^---[[:space:]]*$/) { hend = i; break }
  if (hend) {
    body = hend + 1
    nk = split("standard kind order order_validated quick size taster status fiche", K, " ")
    for (i = 2; i < hend; i++) for (j = 1; j <= nk; j++)
      if (!(K[j] in H) && index(S[i], K[j] ":") == 1) {
        v = substr(S[i], length(K[j]) + 2); sub(/^[[:space:]]*/, "", v); sub(/[[:space:]]+#.*$/, "", v)
        H[K[j]] = trimr(v); HL[K[j]] = i
      }
  }
  # Version : absent, vide ou 0, version 0 ; 1 ; toute autre valeur, le seul écart R1.
  ver = H["standard"]
  if (ver != "" && ver != "0" && ver != "1") { out(1, HL["standard"], 1, "standard : version « " cite(ver) " » inconnue (versions lues : 0, 1)"); exit }
  # Corps de la spec : sections, stories, « Questions ouvertes », seuil du quatrième tour, critères candidats.
  for (i = body; i <= ns; i++) {
    l = S[i]
    if (fence(l) || F != "") continue
    if (l ~ /^## /) { sec = trimr(substr(l, 4)); if (!(sec in SL)) SL[sec] = i; story = ""; continue }
    if (sec == "Questions ouvertes" && !qline && l ~ /[^[:space:]]/ && l != "Aucune." && l !~ /^<!--.*-->$/ \
        && l != "Doit être vide avant le passage au code.") qline = i
    if (l ~ /^### /) {
      story = ""
      if (sec == "Exigences" && l ~ /^### US[0-9]+( |$)/) { story = substr(l, 7); sub(/[^0-9].*$/, "", story) }
      continue
    }
    if (sec == "Clarifications" && l ~ /^Seuil du quatrième tour : [0-9]+ points majeurs après le tour 3\.$/) {
      v = l; sub(/^Seuil du quatrième tour : /, "", v); sub(/ .*$/, "", v); if (v + 0 >= 4) seuil = 1
    }
    if (l ~ /^- (US|A|I)[0-9]/) { nc++; CL[nc] = i; CS[nc] = sec; CT[nc] = l; CY[nc] = story }
  }
  kind = H["kind"]; order = H["order"]; st = H["status"]; ov = H["order_validated"]
  # Version 0 : seul un brouillon aux « Questions ouvertes » non vides est refusé ; le plan n'est pas lu.
  if (ver != "1") { if (st == "brouillon" && qline) out(1, qline, 2, "Questions ouvertes non vide"); exit }
  kok = (kind == "feature" || kind == "bug"); ook = (order == "requirements-first" || order == "design-first")
  if (qline) out(1, qline, 2, "Questions ouvertes non vide")
  # R18 : état du lien vers la fiche calculé par le shell (fst) ; chemin cité jusqu'à 200 caractères.
  if (fst != "") {
    v = ENVIRON["FV"]; v = (v ~ fre && length(v) <= 200) ? v : "illisible"; l = HL["fiche"]
    if (fst == "forme") out(1, l, 18, "fiche : « " v " » hors de docs/bibliotheque/<chemin>.md")
    else if (fst == "introuvable") out(1, l, 18, "fiche " v " introuvable")
    else if (fst == "entete") out(1, l, 18, "fiche " v " sans en-tête de fiche (type: Fiche)")
    else if (fst == "renvoi") out(1, l, 18, "fiche " v " ne renvoie pas à la spec (x-periple-specs)")
  }
  if (!("Questions ouvertes" in SL)) out(1, 1, 3, "section « Questions ouvertes » absente")
  if (kind == "") out(1, 1, 4, "kind absent (feature ou bug)")
  else if (!kok) out(1, HL["kind"], 4, "kind : « " cite(kind) " » hors de feature, bug")
  if (order == "") out(1, 1, 5, "order absent (requirements-first ou design-first)")
  else if (!ook) out(1, HL["order"], 5, "order : « " cite(order) " » hors de requirements-first, design-first")
  if (st == "brouillon") { if (ov != "") out(1, HL["order_validated"], 6, "order_validated posé hors de validate") }
  else if (st == "validée" || st == "faite") {
    if (ov == "") out(1, 1, 6, "order_validated absent sur une spec " st)
    else if (ook && ov != order) out(1, HL["order"], 6, "order : « " cite(order) " » diffère de order_validated « " cite(ov) " »")
  }
  q = H["quick"]
  if (q != "" && q != "true" && q != "false") out(1, HL["quick"], 7, "quick : « " cite(q) " » hors de true, false")
  else if (q == "true" && H["size"] != "S") out(1, HL["quick"], 7, "quick: true réservé à size: S")
  tl = (H["taster"] == "") ? 1 : HL["taster"]; rn = ""
  if (match(H["taster"], /rounds:[[:space:]]*[0-9]+/)) { rn = substr(H["taster"], RSTART, RLENGTH); sub(/^rounds:[[:space:]]*/, "", rn) }
  if (rn == "" || length(rn) > 9) out(1, tl, 8, "taster.rounds illisible")
  else if (rn + 0 > 4) out(1, tl, 8, "taster.rounds : " rn " tours, au plus 4")
  else if (rn + 0 == 4 && H["size"] != "S") out(1, tl, 8, "taster.rounds : 4 tours pour une spec " cite(H["size"]) ", à découper")
  else if (rn + 0 == 4 && !seuil) out(1, tl, 8, "taster.rounds : 4 tours sans seuil de plus de 3 points majeurs dans « Clarifications »")
  # Critères : lisible, dans sa section, unique, en EARS ; story d'une feature.
  for (c = 1; c <= nc; c++) {
    l = CT[c]; i = CL[c]
    if (l !~ /^- (US[0-9]+\.[0-9]+|A[0-9]+|I[0-9]+) : [^ ]/) { out(1, i, 10, "critère illisible (forme : - <identifiant> : <texte EARS>)"); continue }
    id = substr(l, 3); p = index(id, " : "); t = substr(id, p + 3); id = substr(id, 1, p - 1); ty = substr(id, 1, 1)
    want = (ty == "U") ? "Exigences" : (ty == "A") ? "Comportement attendu" : "Comportement inchangé"
    hors = (CS[c] != want) || (kind == "feature" && ty != "U") || (kind == "bug" && ty == "U")
    dbl = (id in IDS); IDS[id] = 1
    if (CS[c] == want) { if (ty == "U") nus++; else if (ty == "A") na++; else ni++ }
    if (kind == "feature" && ty == "U" && CS[c] == "Exigences") {
      n = substr(id, 3); sub(/\..*$/, "", n)
      if (CY[c] != n) out(1, i, 9, cite(id) " : story US" n " absente (### US" n ")")
    }
    if (hors) out(1, i, 10, cite(id) " : critère hors de sa section")
    else if (dbl) out(1, i, 10, cite(id) " : identifiant en double")
    else if (!ears(t)) out(1, i, 10, cite(id) " : critère hors EARS")
  }
  if (kind == "feature") {
    if (!("Exigences" in SL)) out(1, 1, 9, "section « Exigences » absente")
    else if (!nus) out(1, SL["Exigences"], 9, "Exigences sans critère US<n>.<m>")
  }
  if (kind == "bug") {
    split("Comportement actuel|Comportement attendu|Comportement inchangé|Cause racine", B, "|")
    for (j = 1; j <= 4; j++) if (!(B[j] in SL)) out(1, 1, 11, "section « " B[j] " » absente")
    if (("Comportement attendu" in SL) && !na) out(1, SL["Comportement attendu"], 11, "Comportement attendu sans critère A<n>")
    if (("Comportement inchangé" in SL) && !ni) out(1, SL["Comportement inchangé"], 11, "Comportement inchangé sans critère I<n>")
  }
  # Plan : sections, phases, cases candidates.
  if (!hasplan) { out(2, 1, 12, "plan absent"); exit }
  F = ""; sec = ""
  for (i = 1; i <= np; i++) {
    l = P[i]
    if (fence(l) || F != "") continue
    if (l ~ /^## /) { sec = trimr(substr(l, 4)); if (!(sec in PL)) PL[sec] = i; ph = ""; continue }
    if (l ~ /^### /) { ph = (sec == "Tâches") ? trimr(l) : ""; continue }
    if (!match(l, /^[[:space:]]*- \[[^]]*\]/)) continue
    nx = substr(l, RSTART + RLENGTH, 1)
    if (nx == "(") continue
    c = substr(l, 1, RLENGTH); sub(/^[[:space:]]*- \[/, "", c); c = substr(c, 1, length(c) - 1)
    if (ph != "") PH[ph]++
    tid = substr(l, RLENGTH + 2); sub(/ .*$/, "", tid); hasid = (nx == " " && tid ~ /^T[1-9][0-9]*$/)
    if (sec == "Tâches" && hasid) nt++
    if (c != " " && c != "~" && c != "x") { out(2, i, 14, "case « [" cite(c) "] » hors des états [ ], [~], [x]"); continue }
    if (nx != " ") { out(2, i, 14, "case suivie d'un signe au lieu d'une espace"); continue }
    if (l ~ /^[[:space:]]/) { out(2, i, 14, "case indentée"); continue }
    if (sec != "Tâches") { out(2, i, 14, "case hors de la section « Tâches »"); continue }
    if (!hasid) { out(2, i, 15, "case sans identifiant T<n>"); continue }
    if (tid in TS) { out(2, i, 15, cite(tid) " en double"); continue }
    TS[tid] = 1
    # Critères cités : deuxième champ séparé par « · », coupé sur « , ».
    p = index(l, " · "); f2 = ""
    if (p) { f2 = substr(l, p + 4); p = index(f2, " · "); if (p) f2 = substr(f2, 1, p - 1) }
    m = split(f2, E, ", "); cited = 0
    for (j = 1; j <= m; j++) {
      v = E[j]; sub(/^[[:space:]]+/, "", v); v = trimr(v)
      if (v == "") continue
      cited++
      if (!(v in IDS)) out(2, i, 16, cite(tid) " : critère " cite(v) " absent de la spec")
    }
    if (!cited) out(2, i, 16, cite(tid) " : aucun critère cité")
  }
  if (!("Conception" in PL)) out(2, 1, 13, "section « Conception » absente")
  if (!("Tâches" in PL)) out(2, 1, 13, "section « Tâches » absente")
  if (("Conception" in PL) && ("Tâches" in PL) && PL["Conception"] > PL["Tâches"]) out(2, PL["Conception"], 13, "« Conception » après « Tâches »")
  if (("Tâches" in PL) && !nt) out(2, PL["Tâches"], 13, "Tâches sans case T<n>")
  if (kind == "bug") {
    split("### Rouge|### Vert|### Non-régression", B, "|")
    for (j = 1; j <= 3; j++) if (!PH[B[j]]) out(2, 1, 17, "phase « " B[j] " » absente ou vide")
  }
}
AWK
# Case du plan cochée par position ou par identifiant T<n> (opération task) ; clôtures de code sautées.
# Sortie 2 : case introuvable ; 3 : identifiant en double.
IFS= read -r -d '' TASK_AWK <<'AWK' || true
BEGIN { byid = (wanted ~ /^T/); idre = "^- \\[[ x~]\\] " wanted "[[:space:]]" }
/^[[:space:]]*(\140\140\140|~~~)/ {
  line=$0; sub(/^[[:space:]]*/, "", line); marker=substr(line,1,1)
  if (fence == "") fence=marker
  else if (marker == fence && line ~ /^(\140\140\140+|~~~+)[[:space:]]*$/) fence=""
  print; next
}
fence == "" && byid && $0 ~ idre { sub(/\[[ x~]\]/, "[" mark "]"); found++ }
fence == "" && !byid && /^[[:space:]]*- \[[ x~]\][[:space:]]/ {
  if (++n == wanted) { sub(/\[[ x~]\]/, "[" mark "]"); found=1 }
}
{ print }
END { if (!found) exit 2; if (found > 1) exit 3 }
AWK
# Champ de l'en-tête lu comme work-status.sh (en-tête fermé, première occurrence, commentaire retiré).
field() {
  awk 'NR == 1 && $0 != "---" { exit } NR > 1 && /^---[[:space:]]*$/ { printf "%s", h; exit } NR > 1 { h = h $0 "\n" }' "$1" \
    | sed -nE "s/^$2:[[:space:]]*//p" | head -1 | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]+$//'
}
# Valeur citée (« Valeurs citées ») ; valeur d'une clé de l'en-tête d'une fiche (periple/standard.md, « Fiche »),
# guillemets ou commentaire retirés.
IFS= read -r -d '' FVAL_AWK <<'AWK' || true
function cite(v) { return (v ~ /^[A-Za-z0-9._-]+$/ && length(v) <= 40) ? v : "illisible" }
function fval(l, k,   v, q, p) {
  v = substr(l, length(k) + 2); sub(/^[ \t]+/, "", v); q = substr(v, 1, 1)
  if (q == "\"" || q == "'") { p = index(substr(v, 2), q); if (p) return substr(v, 2, p - 1) }
  sub(/[ \t]#.*$/, "", v); sub(/[ \t]+$/, "", v); return v
}
AWK
# Première occurrence de la clé k sur 200 lignes au plus ; sortie 0 en-tête fermé, 3 sans en-tête, 4 non fermé.
IFS= read -r -d '' FKEY_AWK <<'AWK' || true
{ sub(/\r$/, "") }
NR == 1 { if ($0 != "---") { st = 3; exit } next }
NR > 200 { exit }
$0 == "---" { closed = 1; exit }
!got && index($0, k ":") == 1 { v = fval($0, k); got = 1 }
END { printf "%s", v; if (NR == 0 || st == 3) exit 3; if (!closed) exit 4 }
AWK
# Contrôle d'une fiche : la fiche, puis l'index racine ; res donne « slug=état » de x-periple-specs (ok, absente, autre).
IFS= read -r -d '' FICHE_AWK <<'AWK' || true
function out(l, r, t) { print "1\t" l "\t" r "\t" (++seq) "\t" fc ":" l ": " t }
function hdr(A, n,   i) { if (A[1] != "---") return 0; for (i = 2; i <= n && i <= 200; i++) if (A[i] == "---") return i; return -1 }
BEGIN {
  SL = "[a-z0-9]+([.-][a-z0-9]+)*"; LIST = "^\\[ *" SL "( *, *" SL ")* *\\]$"
  D = "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9](T[0-9][0-9]:[0-9][0-9]:[0-9][0-9](\\.[0-9]+)?(Z|[+-][0-9][0-9]:[0-9][0-9]))?"
  GEN = "^[{] *by: *\"?([A-Za-z0-9._-]+/[A-Za-z0-9._-]+|[a-z][a-z0-9-]*:[^ \",{}]+)\"? *, *at: *\"?" D "\"? *[}]$"
  n = split(res, A, " "); for (i = 1; i <= n; i++) { p = index(A[i], "="); R[substr(A[i], 1, p - 1)] = substr(A[i], p + 1) }
}
FILENAME == ARGV[1] { sub(/\r$/, ""); L[++nl] = $0; next }
{ sub(/\r$/, ""); X[++nx] = $0 }
END {
  he = hdr(L, nl)
  if (he == 0) { out(1, 1, "en-tête de fiche absent (type: Fiche)"); exit }
  if (he < 0) { out(1, 1, "en-tête de fiche non fermé"); exit }
  nk = split("type title status generated sources stale_after x-periple-specs", K, " ")
  for (i = 2; i < he; i++) for (j = 1; j <= nk; j++) if (index(L[i], K[j] ":") == 1) {
    if (K[j] in HL) { DL[++nd] = i; DK[nd] = K[j] } else { HL[K[j]] = i; H[K[j]] = fval(L[i], K[j]) }
  }
  # F1 sort seul.
  if (H["type"] == "") { out(1, 1, "en-tête de fiche absent (type: Fiche)"); exit }
  if (H["type"] != "Fiche") out(HL["type"], 2, "type : « " cite(H["type"]) " » hors de Fiche")
  if (H["title"] == "") out(1, 3, "title absent")
  v = H["status"]
  if (v == "") out(1, 4, "status absent (draft, stable ou deprecated)")
  else if (v != "draft" && v != "stable" && v != "deprecated") out(HL["status"], 4, "status : « " cite(v) " » hors de draft, stable, deprecated")
  if (H["generated"] == "") out(1, 5, "generated absent")
  else if (H["generated"] !~ GEN) out(HL["generated"], 5, "generated hors de la forme { by: <acteur>, at: \"<date>\" }")
  # sources : présence sur la ligne de la clé ; valeur vide, puis une entrée - resource: avant la clé suivante.
  if (!("sources" in HL)) out(1, 6, "sources absent")
  else {
    ok = 0
    if (H["sources"] == "") for (i = HL["sources"] + 1; i < he; i++) {
      if (L[i] ~ /^[A-Za-z]/) break
      if (L[i] ~ /^ *- resource: *[^ ]/) { ok = 1; break }
    }
    if (!ok) out(HL["sources"], 6, "sources sans entrée - resource:")
  }
  if (H["stale_after"] != "" && H["stale_after"] !~ ("^" D "$")) out(HL["stale_after"], 7, "stale_after illisible")
  for (j = 1; j <= nd; j++) out(DL[j], 8, DK[j] " en double")
  v = H["x-periple-specs"]; l = HL["x-periple-specs"]
  if (v != "" && v !~ /^\[ *\]$/) {
    if (v !~ LIST) out(l, 9, "x-periple-specs hors de la forme [<slug>, ...]")
    else {
      v = substr(v, 2, length(v) - 2); gsub(/ /, "", v); m = split(v, S, ",")
      for (j = 1; j <= m; j++) {
        st = (S[j] in R) ? R[S[j]] : "absente"
        if (st == "absente") out(l, 9, "x-periple-specs : spec " cite(S[j]) " absente")
        else if (st != "ok") out(l, 9, "x-periple-specs : spec " cite(S[j]) " ne cite pas cette fiche")
      }
    }
  }
  # F10 : version d'OKF déclarée par l'index racine.
  xe = hdr(X, nx); okf = ""
  if (xe > 0) for (i = 2; i < xe; i++) if (index(X[i], "okf_version:") == 1) { okf = fval(X[i], "okf_version"); break }
  if (okf != "0.3") out(1, 10, "bibliothèque sans docs/bibliotheque/index.md à okf_version « 0.3 »")
}
AWK
# from : slug s inséré avant le premier ] de x-periple-specs (liste vide remplacée), le reste de la ligne gardé ;
# sans la clé, sa ligne insérée avant la fermeture.
IFS= read -r -d '' FADD_AWK <<'AWK' || true
{ l = $0; cr = sub(/\r$/, "", l) ? "\r" : "" }
NR == 1 { print; next }
!c && l == "---" { if (!d) print "x-periple-specs: [" s "]" cr; c = 1; print; next }
!c && !d && index(l, "x-periple-specs:") == 1 {
  v = fval(l, "x-periple-specs"); d = 1
  if (v == "") { print "x-periple-specs: [" s "]" cr; next }
  if (v ~ /^\[ *\]$/ && match(l, /\[ *\]/)) { print substr(l, 1, RSTART - 1) "[" s "]" substr(l, RSTART + RLENGTH) cr; next }
  p = index(l, "]"); print substr(l, 1, p - 1) ", " s substr(l, p) cr; next
}
{ print }
END { if (!c) exit 2 }
AWK
fiche_re='^docs/bibliotheque/([a-z0-9]+([.-][a-z0-9]+)*/)*[a-z0-9]+([.-][a-z0-9]+)*[.]md$'
fiche_form() { [[ "$1" =~ $fiche_re && "${1##*/}" != index.md && "${1##*/}" != log.md ]]; }
# docs et chaque dossier du chemin de la fiche : aucun lien symbolique.
fiche_dirs() {
  local p=docs rest=${1#docs/}
  [[ ! -L docs ]] || return 1
  while [[ "$rest" == */* ]]; do p="$p/${rest%%/*}"; rest=${rest#*/}; [[ ! -L "$p" ]] || return 1; done
}
fkey() { LC_ALL=C awk -v k="$2" "$FVAL_AWK$FKEY_AWK" "$1"; }
# Guillemets "…" ou '…' qui entourent toute la valeur, retirés.
unquote() {
  local v=$1
  if [[ ${#v} -ge 2 && ( "${v:0:1}" == '"' || "${v:0:1}" == "'" ) && "${v: -1}" == "${v:0:1}" ]]; then v=${v:1:${#v}-2}; fi
  printf '%s' "$v"
}
# État de chaque slug de x-periple-specs de la fiche $1 : ok (la spec la cite), absente, autre. Aucun slug réévalué.
fiche_res() {
  local x w f st out="" words
  x=$(fkey "$1" x-periple-specs) || true
  x=${x//[\[\],]/ }
  read -ra words <<< "$x" || true
  for w in ${words[@]+"${words[@]}"}; do
    [[ "$w" =~ ^[a-z0-9]+([.-][a-z0-9]+)*$ ]] || continue
    f="docs/specs/$w/spec.md"
    if [[ -L docs/specs || -L "docs/specs/$w" || -L "$f" || ! -f "$f" ]]; then st=absente
    elif [[ "$(unquote "$(field "$f" fiche)")" == "$1" ]]; then st=ok
    else st=autre; fi
    out="$out $w=$st"
  done
  printf '%s' "$out"
}
# check-fiche <chemin> : refus de « Politiques » (fail, 2), puis le contrôle : écarts sur stdout, code 1 s'il y en a.
check_fiche_one() {
  local f="$1" idx=/dev/null res out tab=$'\t'
  fiche_form "$f" || fail "fiche attendue : docs/bibliotheque/<chemin>.md"
  fiche_dirs "$f" || fail "docs/bibliotheque doit être un dossier local"
  [[ ! -L "$f" && -f "$f" ]] || fail "fiche introuvable"
  [[ -L docs/bibliotheque/index.md || ! -f docs/bibliotheque/index.md ]] || idx=docs/bibliotheque/index.md
  res=$(fiche_res "$f") || fail "contrôle illisible"
  out=$(LC_ALL=C awk -v fc="$f" -v res="$res" "$FVAL_AWK$FICHE_AWK" "$f" "$idx" \
    | LC_ALL=C sort -t "$tab" -k1,1n -k2,2n -k3,3n -k4,4n | cut -f5-) || fail "contrôle illisible"
  [[ -z "$out" ]] || { printf '%s\n' "$out"; return 1; }
}
# R18 : état du lien vers la fiche $1 (champ fiche, guillemets retirés) de la spec $2 ; vide sans champ fiche.
in_list() {
  local s='[a-z0-9]+([.-][a-z0-9]+)*' x=${1//[\[\] ]/} re
  re="^\\[ *$s( *, *$s)* *\\]\$"
  [[ "$1" =~ $re && ",$x," == *",$2,"* ]]
}
fiche_state() {
  local v=$1 t x
  [[ -n "$v" ]] || return 0
  fiche_form "$v" || { printf forme; return 0; }
  fiche_dirs "$v" && [[ ! -L "$v" && -f "$v" ]] || { printf introuvable; return 0; }
  t=$(fkey "$v" type) && [[ "$t" == Fiche ]] || { printf entete; return 0; }
  x=$(fkey "$v" x-periple-specs) || true
  in_list "$x" "$2" || { printf renvoi; return 0; }
  printf ok
}
# Refus de check <slug>, puis le contrôle : écarts sur stdout, code 1 s'il y en a ; fail (2) sur un refus.
check_one() {
  local out
  [[ "$1" =~ ^[a-z0-9]+([.-][a-z0-9]+)*$ ]] || fail "slug attendu : lettres minuscules, chiffres, points et tirets"
  [[ ! -L docs && ! -L docs/specs ]] || fail "docs/specs doit être un dossier local"
  [[ ! -L "docs/specs/$1" && ! -L "docs/specs/$1/spec.md" && -f "docs/specs/$1/spec.md" ]] || fail "spec Cothon introuvable"
  [[ ! -L "docs/specs/$1/plan.md" ]] || fail "le plan doit être un fichier local"
  out=$(check_spec "$1") || fail "contrôle illisible"
  [[ -z "$out" ]] || { printf '%s\n' "$out"; return 1; }
}
# check --files : specs listées (spec.md ou plan.md, une par ligne), au standard et hors brouillon, puis fiches listées
# dont l'en-tête porte type (spec periple-lot-8) ; jamais interpolées.
# verdict <spec|fiche> <nom> <code> : 1 compté, autre code non nul compté et dit sur stderr (rc de check_files).
verdict() {
  (( $3 == 0 )) || { (( $3 == 1 )) || printf 'cothon-specs : %s %s : contrôle impossible (sortie %s)\n' "$1" "$2" "$3" >&2; rc=1; }
}
check_files() {
  local list s d rc=0 r f t
  list=$(LC_ALL=C tr -d '\r' < "$1" | LC_ALL=C grep -E '^docs/specs/[a-z0-9]+([.-][a-z0-9]+)*/(spec|plan)\.md$' \
    | LC_ALL=C sed -E 's#^docs/specs/##; s#/[^/]*$##' | LC_ALL=C sort -u) || list=""
  for s in $list; do
    d="docs/specs/$s"
    if [[ -L "$d" || -L "$d/spec.md" ]]; then verdict spec "$s" 2; continue; fi
    [[ -f "$d/spec.md" ]] || continue
    [[ -n "$(field "$d/spec.md" standard)" ]] || continue
    if [[ "$(field "$d/spec.md" status)" == brouillon ]]; then
      printf 'cothon-specs : spec %s en brouillon : contrôle laissé à validate\n' "$s" >&2; continue
    fi
    r=0; ( check_one "$s" ) 2>/dev/null || r=$?; verdict spec "$s" "$r"
  done
  list=$(LC_ALL=C tr -d '\r' < "$1" | LC_ALL=C grep -E "$fiche_re" | LC_ALL=C grep -vE '/(index|log)\.md$' \
    | LC_ALL=C sort -u) || list=""
  for f in $list; do
    fiche_dirs "$f" || { verdict fiche "$f" 2; continue; }
    [[ ! -L "$f" && -f "$f" ]] || continue
    r=0; t=$(fkey "$f" type) || r=$?
    (( r != 3 )) && [[ -n "$t" ]] || continue
    r=0; ( check_fiche_one "$f" ) 2>/dev/null || r=$?; verdict fiche "$f" "$r"
  done
  return "$rc"
}
check_spec() {
  local d="docs/specs/$1" tab=$'\t' fv="" fst
  [[ "$(field "$d/spec.md" standard)" != 1 ]] || fv=$(unquote "$(field "$d/spec.md" fiche)")
  fst=$(fiche_state "$fv" "$1")
  if [[ -f "$d/plan.md" ]]; then set -- "$d/spec.md" "$d/plan.md"; else set -- "$d/spec.md"; fi
  FV=$fv LC_ALL=C awk -v sf="$d/spec.md" -v pf="$d/plan.md" -v hasplan="$(( $# - 1 ))" -v fst="$fst" -v fre="$fiche_re" \
    "$FVAL_AWK$CHECK_AWK" "$@" \
    | LC_ALL=C sort -t "$tab" -k1,1n -k2,2n -k3,3n -k4,4n | cut -f5-
}

# Import depuis Conductor (spec periple-lot-3) : préparé dans un projet d'essai, puis mv sans refus.
cite() { if [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]] && (( ${#1} <= 40 )); then printf '%s' "$1"; else printf illisible; fi; }
# Statut Conductor : « <status importé> <état avant> » (état de l'ancienne branche, effb4dc).
conductor_map() {
  case "$1" in new|pending|planned) echo 'validée todo' ;; in_progress) echo 'validée in_progress' ;;
    completed|complete|done) echo 'faite done' ;; *) echo 'brouillon unknown' ;; esac
}
rank() { case "$1" in faite) echo 2 ;; validée) echo 1 ;; *) echo 0 ;; esac; }
# Ligne $2 de $1 remplacée par $3, retirée si vide.
set_line() { L="$3" awk -v n="$2" 'NR == n { if (ENVIRON["L"] != "") print ENVIRON["L"]; next } { print }' "$1" > "$w/x" && mv "$w/x" "$1"; }
# Noms de $1/* séparés par NUL, ordre du glob sous LC_ALL=C, sans noms cachés (le verrou).
names() { ( export LC_ALL=C; for d in "$1"/*; do if [[ -e "$d" || -L "$d" ]]; then printf '%s\0' "${d##*/}"; fi; done ); }
rf() { ref[$1]=1; printf 'refus : %s\n' "$2" >> "$w/r.$1"; }
interrupted() { fail "import interrompu après $1 specs déplacées : relance avec --dry-run pour voir l'état"; }
# D1(b) : awk d'epic_of, id cité au mot entier (C6 : t1 n'est pas dans t10).
IFS= read -r -d '' EPIC_AWK <<'AWK' || true
function word(s, id,   o, p, b, a) {
  while ((p = index(substr(s, o + 1), id)) > 0) {
    p += o; b = (p > 1) ? substr(s, p - 1, 1) : ""; a = substr(s, p + length(id), 1)
    if (b !~ /[A-Za-z0-9_.-]/ && a !~ /[A-Za-z0-9_.-]/) return 1
    o = p
  }
}
/^## / { h = "" }
/^#+ / { t = $0; sub(/^#+ +/, "", t); sub(/ *\([^)]*\) *$/, "", t); if (tolower(t) ~ /epic|initiative|milestone|jalon/) h = t; next }
word($0, ENVIRON["TRACK_ID"]) && h != "" { print h; exit }
AWK
import_conductor() {
  local essai="$1" w="$1/.import" tab=$'\t' e7=/ pre=/ d e k j n=0 id slug rc out line sid sb sa bl c a
  local nc=0 dj=0 cp_=0 nr moved=0 gone="" cothon=docs/factory/COTHON.md cl="" absent=0
  local -a ids cls slugs ref stv fin cfl eps
  mkdir -p "$essai/docs/specs" "$w/rs"
  # (1) Specs existantes hors liens symboliques ; état avant par la vraie lecture (C3).
  for d in docs/specs/*; do if [[ -d "$d" && ! -L "$d" ]]; then cp -RP "$d" "$essai/docs/specs/"; fi; done
  if [[ -f docs/specs/README.md ]]; then cp -P docs/specs/README.md "$essai/docs/specs/"; fi
  bash "$reader" --json "$essai" > "$w/avant.json" || fail "lecture des specs impossible"
  names conductor/tracks > "$w/noms"
  while IFS= read -r -d '' id; do
    k=$((n += 1)); ids[k]=$id ref[k]=0 slugs[k]="" stv[k]="" fin[k]="" cfl[k]=0 eps[k]="" d="conductor/tracks/$id"
    : > "$w/r.$k"; : > "$w/l.$k"
    if [[ ! "$id" =~ ^[A-Za-z0-9._-]+$ ]]; then
      cls[k]=refus; rf "$k" "dossier n°$k de conductor/tracks/ : nom hors de [A-Za-z0-9._-], renomme-le"; continue
    fi
    # Plusieurs valeurs JSON : illisible.
    if [[ -n "$(find "$d" -type l 2>/dev/null | head -1)" ]]; then cls[k]='lien symbolique dans le dossier'
    elif [[ ! -d "$d" ]] || ! jq -cse 'if length == 1 then .[0] else empty end | objects | select(.status | type == "string")' \
        "$d/metadata.json" > "$w/m.$k" 2>/dev/null; then cls[k]='metadata.json absent ou illisible'
    else
      stv[k]=$(cite "$(jq -r .status "$w/m.$k")")
      if [[ "${stv[k]}" == superseded ]]; then cls[k]='statut superseded'; else cls[k]=ok; fi
    fi
    [[ "${cls[k]}" == ok ]] || { nc=$((nc + 1)); printf 'non copié : %s · %s\n' "$id" "${cls[k]}" > "$w/l.$k"; continue; }
    slugs[k]=$(printf '%s\n' "$id" | LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')
  done < "$w/noms"
  # Slug commun : refus porté par le premier ; déjà importé : origin égal (C7).
  for ((k = 1; k <= n; k++)); do
    [[ "${cls[k]}" == ok ]] || continue
    id=${ids[k]} slug=${slugs[k]} d="docs/specs/${slugs[k]}"
    if [[ -z "$slug" ]]; then rf "$k" "$id : slug vide après normalisation"; continue; fi
    for ((j = 1; j < k; j++)); do
      if [[ "${cls[j]}" == ok && "${slugs[j]}" == "$slug" ]]; then
        ref[k]=1; rf "$j" "${ids[j]} et $id : même slug $slug"; break
      fi
    done
    if [[ -e "$d" || -L "$d" ]]; then
      if [[ ! -L "$d" && ! -L "$d/spec.md" && -f "$d/spec.md" && "$(field "$d/spec.md" origin)" == "conductor/tracks/$id" ]]; then
        [[ "${ref[k]}" == 1 ]] || { cls[k]=deja dj=$((dj + 1)); printf 'déjà importé : %s -> docs/specs/%s/\n' "$id" "$slug" > "$w/l.$k"; }
      else rf "$k" "$id : docs/specs/$slug/ existe déjà"; fi
    fi
  done
  for ((k = 1; k <= n; k++)); do if [[ "${cls[k]}" == ok && "${ref[k]}" == 0 ]]; then prepare_track "$k"; fi; done
  rewrite_deps
  bash "$reader" --json "$essai" > "$w/apres.json" || fail "lecture des specs impossible"
  # id, état avant, après, dépendance ouverte, cases, case faite ou en cours.
  jq -rn --slurpfile a "$w/avant.json" --slurpfile b "$w/apres.json" '
    ($a[0] | INDEX(.id)) as $av | $b[0][] | [.id, ($av[.id].state // "-"), .state, ((.blocked_by | length) > 0), (.progress.total // 0),
      ((.progress.done // 0) + (.progress.doing // 0) > 0)] | @tsv' | LC_ALL=C sort -t "$tab" -k1,1 > "$w/etats"
  # (5) check (C5), (6) écarts.
  for ((k = 1; k <= n; k++)); do
    [[ "${cls[k]}" == prep ]] || continue
    id=${ids[k]} slug=${slugs[k]} rc=0
    out=$(bash "$here/cothon-specs.sh" --project "$essai" check "$slug" 2>/dev/null) || rc=$?
    if (( rc == 1 )); then
      while IFS= read -r line; do rf "$k" "$id : $line"; done <<< "$out"
    elif (( rc != 0 )); then rf "$k" "$id : contrôle impossible (sortie $rc)"
    fi
    read -r e sb <<< "$(conductor_map "${stv[k]}")"
    read -r sa bl c a <<< "$(awk -F '\t' -v s="$slug" '$1 == s { print $3, $4, $5, $6; exit }' "$w/etats")"
    out=""
    [[ "${stv[k]}" =~ ^(new|pending|planned)$ && $a == true ]] && out+=", E1"
    [[ $c == 0 && "${fin[k]}" != faite ]] && out+=", E2"
    [[ "${stv[k]}" == in_progress && $a == false ]] && out+=", E3"
    [[ $e == brouillon && $c != 0 ]] && out+=", E4"
    (( $(rank "${fin[k]}") < $(rank "$e") || cfl[k] )) && out+=", E5"
    [[ $bl == true ]] && out+=", E6"
    out=${out#, }
    if [[ "$sb" != "$sa" && -z "$out" ]]; then rf "$k" "$id : écart $sb -> $sa sans règle"; fi
    [[ "${ref[k]}" == 0 ]] || continue
    cp_=$((cp_ + 1))
    { printf 'copie : %s -> docs/specs/%s/ · %s -> %s · %s -> %s' "$id" "$slug" "${stv[k]}" "${fin[k]}" "$sb" "$sa"
      if [[ "$sb" != "$sa" ]]; then printf ' · %s' "$out"; fi
      printf '\n'
      if [[ -n "${eps[k]}" ]]; then printf 'epic : %s · %s\n' "$slug" "${eps[k]}"; fi
      cat "$w/c.$k"; } > "$w/l.$k"
  done
  # Specs existantes dont l'état change : E7 seule peut tenir.
  : > "$w/effets"
  while IFS="$tab" read -r sid sb sa bl c a; do
    [[ "$sb" != - && "$sb" != "$sa" ]] || continue
    if [[ "$e7" == *"/$sid/"* ]]; then printf 'effet : docs/specs/%s/ · %s -> %s · E7\n' "$(cite "$sid")" "$sb" "$sa" >> "$w/effets"
    else mkdir -p "$w/rs/$sid"; printf 'refus : %s : écart %s -> %s sans règle\n' "$(cite "$sid")" "$sb" "$sa" > "$w/rs/$sid/e"; fi
  done < "$w/etats"
  names conductor | while IFS= read -r -d '' e; do
    if [[ "$e" != tracks && "$e" != tracks.md ]]; then printf 'contexte non copié : conductor/%s\n' "$(cite "$e")"; fi
  done > "$w/contexte"
  # US4.3 : seulement sans ligne non copié.
  : > "$w/rc"
  if (( nc == 0 )); then
    e='^Suivi gardé[[:space:]]*:[[:space:]]*conductor[[:space:]]*$'
    if [[ -L docs/factory || -L "$cothon" ]]; then
      if grep -Eq "$e" "$cothon" 2>/dev/null; then printf 'refus : %s : lien symbolique, non réécrit\n' "$cothon" > "$w/rc"; fi
    elif [[ -f "$cothon" ]]; then cl=$(grep -n -E "$e" "$cothon" | head -1 | cut -d: -f1)
    elif [[ ! -e "$cothon" ]]; then absent=1; fi
  fi
  # (7) Rapport, puis bilan.
  { for ((k = 1; k <= n; k++)); do cat "$w/r.$k"; done
    names "$w/rs" | while IFS= read -r -d '' e; do cat "$w/rs/$e/e" "$w/rs/$e/l" 2>/dev/null || true; done
    cat "$w/rc"; } > "$w/refus"
  for ((k = 1; k <= n; k++)); do cat "$w/l.$k"; done
  cat "$w/effets" "$w/deps" "$w/contexte" "$w/refus"
  nr=$(awk 'END { print NR }' "$w/refus")
  printf 'bilan%s : copiés %s · déjà importés %s · non copiés %s · refus %s\n' "$es" "$cp_" "$dj" "$nc" "$nr"
  (( nr == 0 )) || return 1
  [[ -z "$es" ]] || return 0
  for ((k = 1; k <= n; k++)); do
    if [[ "${cls[k]}" == prep || "${cls[k]}" == deja ]]; then gone+=" conductor/tracks/${ids[k]}"; fi
    [[ "${cls[k]}" == prep ]] || continue
    mv "$essai/docs/specs/${slugs[k]}" "docs/specs/${slugs[k]}" 2>/dev/null || interrupted "$moved"
    (( ++moved ))
  done
  while IFS= read -r sid; do
    mv "$essai/docs/specs/$sid/spec.md" "docs/specs/$sid/spec.md" 2>/dev/null || interrupted "$moved"
    (( ++moved ))
  done < "$w/reecrites"
  if [[ -n "$cl" ]]; then set_line "$cothon" "$cl" "" 2>/dev/null || interrupted "$moved"; fi
  if (( cp_ > 0 )); then
    bash "$reader" --write-index . || interrupted "$moved"
    echo 'index : docs/specs/README.md régénéré'
  fi
  if [[ -n "$cl" ]]; then echo 'COTHON.md : ligne « Suivi gardé : conductor » retirée'
  elif (( absent )); then echo 'COTHON.md absent : aucune ligne « Suivi gardé » à retirer'; fi
  if ! grep -Eqs '^preset bin/cothon-specs[[:space:]]*$' .cothon/presets.lock; then
    echo 'avis : preset bin/cothon-specs non déclaré dans .cothon/presets.lock : ajoute la ligne « preset bin/cothon-specs », puis applique les presets (cothon migrate --apply)'
  fi
  if [[ -n "$gone" ]]; then
    if (( nc == 0 )) && [[ -f conductor/tracks.md ]]; then gone+=" conductor/tracks.md"; fi
    printf 'à lancer dans le même commit : git rm -r --%s\n' "$gone"
  fi
  echo "rappel : désinstalle le plugin Conductor, qui sinon continue d'écrire sous conductor/."
}
# Track copié dans l'essai sans metadata.json, spec.md fusionné (« Correspondance »).
prepare_track() {
  local k=$1 id=${ids[$1]} slug=${slugs[$1]} title imp a bad=false ep="" src="" add="" v sl=0 ol=0 he l1 l2 l3 l4
  local og="conductor/tracks/${ids[$1]}" o="$w/spec" c="$w/c.$1" f="conductor/tracks/${ids[$1]}/spec.md" d="$essai/docs/specs/${slugs[$1]}"
  local ok='def ok: gsub("^\\s+|\\s+$"; "") | if length > 0 and length <= 60 and (test("[\u0000-\u001f\u007f]") | not)
    and (contains(" #") | not) then "ok\t" + . else "bad" end; '
  cls[k]=prep pre+="$slug/"; : > "$c"
  cf() { printf 'conflit : %s · %s\n' "$slug" "$1" >> "$c"; }
  read -r imp a <<< "$(conductor_map "${stv[k]}")"
  title=$(jq -r '.track_id | strings | select(length > 0 and (test("[\u0000-\u001f]") | not))' "$w/m.$k")
  [[ -n "$title" ]] || title=$id
  # Epic (a), sinon (b), jamais lu à travers un lien symbolique.
  a=$(jq -r "$ok"'(.epic // .milestone) | strings | ok' "$w/m.$k")
  if [[ -z "$a" && -f conductor/tracks.md && ! -L conductor/tracks.md ]]; then
    a=$(TRACK_ID="$id" LC_ALL=C awk "$EPIC_AWK" conductor/tracks.md)
    [[ -z "$a" ]] || a=$(jq -rn --arg v "$a" "$ok"'$v | ok' | sed "s/^ok$tab/b$tab/")
  else a=${a/#ok$tab/a$tab}; fi
  case "$a" in bad) bad=true ;; ?"$tab"*) ep=${a#?"$tab"} src=${a%%"$tab"*} ;; esac
  # Fermeture de l'en-tête (lecture de header) et première ligne de chaque clé importée.
  read -r he l1 l2 l3 l4 <<< "$( { [[ ! -f "$f" ]] || cat "$f"; } | awk 'BEGIN { split("status standard epic origin", K, " ") }
    NR == 1 && $0 != "---" { exit } NR > 1 && /^---[[:space:]]*$/ { h = NR; exit }
    NR > 1 { for (i = 1; i <= 4; i++) if (!L[i] && index($0, K[i] ":") == 1) L[i] = NR }
    END { if (!h) split("", L); print h + 0, L[1] + 0, L[2] + 0, L[3] + 0, L[4] + 0 }')"
  fin[k]=$imp
  if (( l1 )); then
    v=$(field "$f" status) sl=$l1
    case "$v" in
      brouillon|validée|faite) if (( $(rank "$v") < $(rank "$imp") )); then fin[k]=$v; fi ;;
      *) fin[k]=brouillon cfl[k]=1; cf 'status : brouillon écrit' ;;
    esac
  else add+="status: $imp"$'\n'; fi
  if (( ! l2 )); then add+=$'standard: 0\n'
  elif [[ "$(field "$f" standard)" != 0 ]]; then cf 'standard : valeur du track gardée'; fi
  if [[ -n "$ep" ]]; then
    if (( ! l3 )); then add+="epic: $ep"$'\n'
    elif [[ "$(field "$f" epic)" != "$ep" ]]; then src=""; cf 'epic : valeur du track gardée'; fi
  fi
  if (( ! l4 )); then add+="origin: $og"$'\n'
  elif [[ "$(field "$f" origin)" != "$og" ]]; then
    ol=$l4; cf "origin : valeur de l'import écrite"
  fi
  if (( he )); then
    SV="status: ${fin[k]}" OV="origin: $og" ADD="$add" awk -v h="$he" -v sl="$sl" -v ol="$ol" '
      NR == sl { print ENVIRON["SV"]; next } NR == ol { print ENVIRON["OV"]; next }
      NR == h { printf "%s", ENVIRON["ADD"]; print; exit } { print }' "$f" > "$o"
    tail -n "+$((he + 1))" "$f" > "$w/corps"
  else
    printf -- '---\n%s---\n' "$add" > "$o"
    if [[ -f "$f" ]]; then cp "$f" "$w/corps"
    else
      v=' ni plan.md.'; [[ ! -f "$og/plan.md" ]] || v=' : le travail est décrit dans [plan.md](plan.md).'
      printf 'Track importé de %s/ sans spec.md%s\n' "$og" "$v" > "$w/corps"
    fi
  fi
  LC_ALL=C grep -q '^# ' "$w/corps" || printf '# %s\n\n' "$title" >> "$o"
  cat "$w/corps" >> "$o"
  eps[k]=$src
  jq -r --arg id "$id" --argjson bad "$bad" '[keys[] | select(IN("track_id", "status", "epic", "milestone") | not)]
    + (if $bad then ["epic"] else [] end) | unique | select(length > 0)
    | "champs non repris : \($id) · " + (map(if test("^[A-Za-z0-9._-]+$") and length <= 40 then . else "illisible" end) | join(", "))' \
    "$w/m.$k" >> "$c"
  cp -RP "$og" "$d"
  rm -rf "$d/metadata.json" "$d/spec.md"
  mv "$o" "$d/spec.md"
}
# US4.1 : dans depends_on, l'id d'un track préparé devient son slug ; E7 relevée.
rewrite_deps() {
  local s f src el v out ch k ln mine lines
  local -a parts
  : > "$w/deps"; : > "$w/reecrites"
  names "$essai/docs/specs" > "$w/specs"
  while IFS= read -r -d '' s; do
    f="$essai/docs/specs/$s/spec.md" src=$f mine=0 out="" ch=0 lines=""
    [[ "$pre" != *"/$s/"* ]] || mine=1
    # Lien symbolique : lu dans le projet, jamais réécrit.
    if [[ -L "$f" ]]; then src="docs/specs/$s/spec.md"; fi
    [[ -f "$src" && "$(field "$src" depends_on)" =~ ^\[(.*)\]$ && -n "${BASH_REMATCH[1]}" ]] || continue
    IFS=, read -r -a parts <<< "${BASH_REMATCH[1]}"
    (( ${#parts[@]} )) || continue
    for el in "${parts[@]}"; do
      el=${el#"${el%%[![:space:]]*}"}; el=${el%"${el##*[![:space:]]}"}; v=$el
      for ((k = 1; k <= n; k++)); do
        [[ "${cls[k]}" == prep ]] || continue
        if [[ $mine == 0 && "${fin[k]}" == faite && ( "$v" == "${ids[k]}" || "$v" == "${slugs[k]}" ) ]]; then e7+="$s/"; fi
        if [[ "$v" == "${ids[k]}" && "${ids[k]}" != "${slugs[k]}" ]]; then
          lines+="dépendance : docs/specs/$(cite "$s")/spec.md · $v -> ${slugs[k]}"$'\n' el=${slugs[k]} ch=1
        fi
      done
      out+=", $el"
    done
    (( ch )) || continue
    if [[ -L "$f" ]]; then
      mkdir -p "$w/rs/$s"; printf 'refus : docs/specs/%s/spec.md : lien symbolique, non réécrit\n' "$(cite "$s")" > "$w/rs/$s/l"; continue
    fi
    ln=$(awk 'NR > 1 && /^---[[:space:]]*$/ { exit } NR > 1 && index($0, "depends_on:") == 1 { print NR; exit }' "$f")
    set_line "$f" "$ln" "depends_on: [${out#, }]"
    if (( ! mine )); then printf '%s' "$lines" >> "$w/deps"; printf '%s\n' "$s" >> "$w/reecrites"; fi
  done < "$w/specs"
}

# Vue de reprise de `show` (spec vue-de-reprise) : branches et worktrees rattachés, PR par le port forge,
# preuves du plan et prochaine décision. Lecture seule, sans fetch ni cache. Rend l'objet « reprise » en JSON.
# Arguments : slug, dossier relatif de la spec (git, consigne), dossier où lire plan.md, source du plan
# (origin/main, travail, ou vide sans origin/main), statut de la spec lue.
reprise() {
  local id="$1" dir="$2" pdir="$3" psrc="$4" status="$5" w base="" basej=null b up wt how ahead behind unpushed dirty s rc sha src ref etat
  local cob=null cobh=null
  local forge="$here/../../scripts/forge.sh" prs=null info view="" remote=indisponible
  local -a names; names=()
  w=$(mktemp -d) || fail "dossier temporaire impossible"
  # Appelée dans $( ) : ce trap ne vit que dans ce sous-shell et ne touche pas celui du verrou.
  # Chemin figé à la pose : w est locale et n'existe plus quand le sous-shell sort.
  trap "rm -rf $(printf %q "$w")" EXIT
  : > "$w/br"; : > "$w/pl"; : > "$w/pv"
  if git rev-parse --git-dir >/dev/null 2>&1; then
    if git rev-parse -q --verify 'refs/remotes/origin/main^{commit}' >/dev/null; then
      base=origin/main
      basej=$(git log -1 --format='%h%x09%cI' "$base" | jq -cR 'split("\t") | {ref: "origin/main", sha: .[0], date: .[1]}') \
        || fail "origin/main illisible"
    fi
    # Dossier de travail lui-même : sa branche (nulle en HEAD détaché) et son retard sur origin/main.
    s=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) && cob=$(jq -cn --arg b "$s" '$b')
    if [[ -n "$base" ]] && s=$(git rev-list --count "HEAD..$base" 2>/dev/null); then cobh=$s; fi
    git worktree list --porcelain > "$w/wt" || fail "worktrees illisibles"
    git for-each-ref --format='%(refname:short)%1f%(upstream)' refs/heads > "$w/refs" || fail "branches illisibles"
    # branche, amont, worktree : une ligne par branche locale, séparées par \037 (une tabulation, blanc
    # d'IFS, fusionnerait les champs vides : branche sans amont).
    awk -F'\037' 'NR == FNR { if (/^worktree /) p = substr($0, 10); else if (/^branch refs\/heads\//) wt[substr($0, 19)] = p; next }
      { print $1 "\037" $2 "\037" (($1 in wt) ? wt[$1] : "") }' "$w/wt" "$w/refs" > "$w/cand" || fail "worktrees illisibles"
    while IFS=$'\037' read -r b up wt; do
      # main, la branche que suit origin/main, n'est jamais rattachée (D2, D5).
      [[ "$b" == main ]] && continue
      how=""
      case "/$b/" in */"$id"/*) how=nom ;; esac
      if [[ -z "$how" && -n "$base" ]]; then
        rc=0; git diff --quiet "$base...$b" -- "$dir" 2>/dev/null || rc=$?
        # 1 : la branche touche le dossier ; au-delà (pas de base commune) : non rattachée.
        (( rc == 1 )) && how=dossier
        if [[ -z "$how" && -n "$wt" ]] && s=$(git -C "$wt" status --porcelain -- "$dir" 2>/dev/null) && [[ -n "$s" ]]; then how=dossier; fi
      fi
      [[ -n "$how" ]] || continue
      ahead=null; behind=null; unpushed=null; dirty=false
      if [[ -n "$base" ]]; then
        s=$(git rev-list --left-right --count "$base...$b") || fail "écart de $b illisible"
        behind=${s%%[[:space:]]*}; ahead=${s##*[[:space:]]}
      fi
      [[ -n "$up" ]] && s=$(git rev-list --count "$up..$b" 2>/dev/null) && unpushed=$s
      # Worktree disparu ou illisible : dirty null, dit par --text.
      if [[ -n "$wt" ]]; then
        if s=$(git -C "$wt" status --porcelain 2>/dev/null); then [[ -n "$s" ]] && dirty=true; else dirty=null; fi
      fi
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$b" "$wt" "$ahead" "$behind" "$unpushed" "$dirty" "$how" >> "$w/br"
      names+=("$b")
    done < "$w/cand"
  fi
  # Plan : cases (numéro, état ; SHA des cases faites), lignes du tableau Preuves (SHA de la Preuve, 👤 sans preuve).
  if [[ -f "$pdir/plan.md" ]]; then
    LC_ALL=C awk '
      function shas(t, from,   k, a, i) { gsub(/[^0-9A-Za-z_]/, " ", t); k = split(t, a, " ")
        for (i = 1; i <= k; i++) if (a[i] ~ /^[0-9a-f]+$/ && length(a[i]) >= 7 && length(a[i]) <= 12) print "sha\t" a[i] "\t" from }
      function trim(t) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", t); return t }
      /^[[:space:]]*(\140\140\140|~~~)/ {
        line = $0; sub(/^[[:space:]]*/, "", line); marker = substr(line, 1, 1)
        if (fence == "") fence = marker
        else if (marker == fence && line ~ /^(\140\140\140+|~~~+)[[:space:]]*$/) fence = ""
        next
      }
      fence != "" { next }
      /^## / { proofs = ($0 ~ /^## Preuves[[:space:]]*$/); next }
      /^[[:space:]]*- \[[ x~]\][[:space:]]/ {
        n++; match($0, /\[[ x~]\]/); c = substr($0, RSTART + 1, 1)
        print "tache\t" n "\t" (c == "x" ? "done" : c == "~" ? "doing" : "todo")
        if (c == "x") shas($0, "tache:" n)
        next
      }
      proofs && /^[[:space:]]*\|/ {
        k = split($0, f, "|"); if (k < 6) next
        l = trim(f[2]); if (l == "" || l ~ /^-+$/ || l ~ /^:?-+:?$/ || ++rows == 1) next
        if (index(f[4], "\360\237\221\244") && trim(f[5]) == "") print "humain\t" l
        shas(f[5], "preuves:" l)
      }' "$pdir/plan.md" > "$w/pl" || fail "plan illisible"
  fi
  # Preuves : chaque SHA confirmé, testé contre chaque branche rattachée, ou origin/main seul.
  while IFS=$'\t' read -r s sha src; do
    [[ "$s" == sha ]] && git cat-file -e "$sha^{commit}" 2>/dev/null || continue
    if (( ${#names[@]} == 0 )); then
      if [[ -z "$base" ]]; then printf '%s\t%s\t\t\n' "$sha" "$src" >> "$w/pv"; continue; fi
      etat=absent; git merge-base --is-ancestor "$sha" "$base" 2>/dev/null && etat=main
      printf '%s\t%s\t%s\t%s\n' "$sha" "$src" "$base" "$etat" >> "$w/pv"; continue
    fi
    for ref in "${names[@]}"; do
      if [[ -n "$base" ]] && git merge-base --is-ancestor "$sha" "$base" 2>/dev/null; then etat=main
      elif git merge-base --is-ancestor "$sha" "$ref" 2>/dev/null; then etat=branche
      else etat=absent; fi
      printf '%s\t%s\t%s\t%s\n' "$sha" "$src" "$ref" "$etat" >> "$w/pv"
    done
  done < "$w/pl"
  # Distant (D6) : port forge du paquet seulement ; introuvable, en échec ou sans outil : indisponible.
  # Forme du paquet : ce script sous periple/scripts/, jamais la copie d'un projet (.cothon/bin/, D7),
  # pour ne pas lancer un scripts/forge.sh propre au projet.
  if [[ -f "$forge" && "$here" == */periple/scripts ]] \
    && prs=$(bash "$forge" prs all 500 number,state,isDraft,reviewDecision,checks,url,headRefName 2>/dev/null) \
    && jq -e 'type == "array"' <<< "$prs" >/dev/null 2>&1 \
    && info=$(bash "$forge" info 2>/dev/null) && view=$(jq -r '.pr_view_command // ""' <<< "$info" 2>/dev/null); then
    remote=ok
  else prs=null; view=""; fi
  jq -n --arg id "$id" --arg dir "$dir" --argjson base "$basej" --arg psrc "$psrc" --arg status "$status" \
    --argjson cob "$cob" --argjson cobh "$cobh" --arg remote "$remote" --argjson prs "$prs" --arg view "$view" \
    --rawfile br "$w/br" --rawfile pl "$w/pl" --rawfile pv "$w/pv" '
    def rows($t): $t | split("\n") | map(select(. != "") | split("\t"));
    def num: if . == null or . == "" or . == "null" then null else tonumber end;
    def view($n): if $view == "" then null else $view | gsub("\\{n\\}"; "\($n)") end;
    (rows($br) | map({name: .[0], worktree: (if .[1] == "" then null else .[1] end), ahead: (.[2] | num),
      behind: (.[3] | num), unpushed: (.[4] | num), dirty: (if .[5] == "null" then null else .[5] == "true" end), rattachement: .[6]})) as $b0 |
    ($b0 | map(.name)) as $names |
    # PR de la spec : tête sur une branche rattachée, ou dont un segment est le slug (D2).
    (if $prs == null then null else [$prs[] | (.headRefName // "") as $h
      | select(any($names[]; . == $h) or any($h | split("/")[]; . == $id))] end) as $own |
    ($b0 | map(.name as $n | .prs = (if $own == null then null else [$own[] | select(.headRefName == $n) | del(.headRefName)] end)
      # Fusionnée (vue-de-reprise-suite, D2) : sans avance, propre, toutes ses PR (au moins une) MERGED ;
      # la règle 2 ne la vise jamais (elle demande une branche sans PR).
      | .alerte = (if .prs != null and (.prs | length) > 0 and all(.prs[]; .state == "MERGED")
          and .ahead == 0 and .dirty == false then "branche fusionnée, repartir d'\''origin/main"
        elif .prs != null and (.prs | length) == 0
          and (.dirty or (if .unpushed != null then .unpushed > 0 else (.ahead // 0) > 0 end))
        then "local seulement, aucune PR" else null end))) as $b |
    (reduce rows($pv)[] as $r ([]; ([.[] | .sha + " " + .source] | index($r[0] + " " + $r[1])) as $k
      | (if ($r[2] // "") == "" then {} else {($r[2]): $r[3]} end) as $e
      | if $k == null then . + [{sha: $r[0], source: $r[1], etat: $e}] else .[$k].etat += $e end)) as $proofs |
    ($own // []) as $o |
    ([$o[] | select(.state == "OPEN" and .checks == "red")] | .[0]) as $p1 |
    ([$b[] | select(.alerte == "local seulement, aucune PR")] | .[0]) as $a |
    # Branche neuve (D2) : forge lisible, aucune branche vivante, aucune PR ouverte de la spec (revue).
    ($remote == "ok" and (any($b[]; .alerte != "branche fusionnée, repartir d'\''origin/main") | not)
      and (any($o[]; .state == "OPEN") | not)) as $fresh |
    ([$o[] | select(.state == "OPEN" and .isDraft == false and .checks == "green"
      and ((.reviewDecision // "") | IN("", "REVIEW_REQUIRED")))] | .[0]) as $p3 |
    ([rows($pl)[] | select(.[0] == "humain")] | .[0]) as $h |
    (([rows($pl)[] | select(.[0] == "tache" and .[2] == "doing")] + [rows($pl)[] | select(.[0] == "tache" and .[2] == "todo")]) | .[0]) as $t |
    { base: $base, plan_source: (if $psrc == "" then null else $psrc end), checkout: {branch: $cob, behind: $cobh},
      remote: $remote, branches: $b,
      prs: (if $own == null then null else [$own[] | select(.headRefName as $x | any($names[]; . == $x) | not)] end),
      preuves: $proofs,
      next: (if $p1 then {step: "La CI de la PR est rouge : corrige-la avant le reste.",
          prompt: "Reprends la PR #\($p1.number) : corrige la CI rouge, puis pousse.", command: view($p1.number)}
        elif $a then {step: "Travail local sans PR : pousse la branche et ouvre sa PR.",
          prompt: "Pousse la branche \($a.name) et ouvre sa PR au format du modèle du dépôt.", command: "git push -u origin \($a.name)"}
        elif $p3 then {step: "Relis la PR : son bloc Preuves, puis le diff ; approuve ou demande des changements.",
          prompt: null, command: view($p3.number)}
        elif $h then {step: "Une preuve attend l'\''humain : vérifie la ligne 👤 et remplis sa preuve.", prompt: null, command: null}
        elif $status == "faite" then {step: "Rien à décider : la spec est faite.", prompt: null, command: null}
        elif $t then {step: "Reprends la prochaine tâche du plan.",
          prompt: "Lis \($dir)/spec.md et son plan, puis traite la tâche \($t[1])\(if $fresh then " sur une branche neuve tirée d'\''origin/main" else "" end).", command: null}
        else {step: "Rien n'\''attend sur cette spec.", prompt: null, command: null} end) }' || fail "vue de reprise impossible"
}

# Rendu lisible de `show --text`.
reprise_text() {
  jq -r '.[0] as $s | $s.reprise as $r |
    def pr: "PR #\(.number) \(.state)\(if .isDraft then " brouillon" else "" end), CI \(.checks), revue \(if (.reviewDecision // "") == "" then "aucune" else .reviewDecision end) : \(.url)";
    "Spec \($s.id) : \($s.title)",
    (if $r.base then "Base : origin/main \($r.base.sha) du \($r.base.date) (sans fetch)" else "Base : origin/main absent" end),
    "Plan lu sur : \(if $r.plan_source == "origin/main" then "origin/main" else "dossier de travail" end)",
    (if ($r.checkout.behind // 0) > 0 then "Checkout en retard de \($r.checkout.behind) commit(s) sur origin/main" else empty end),
    (if $r.remote == "ok" then "Distant : ok" else "Distant : PR inconnues (forge indisponible)" end),
    (if ($r.branches | length) == 0 then "Branches : aucune rattachée" else "Branches :" end),
    ($r.branches[] |
      "  \(.name) (\(.worktree // "sans worktree"), rattachée par \(.rattachement)) : \(if .ahead == null then "écart inconnu" else "+\(.ahead) -\(.behind) sur origin/main" end), \(if .unpushed == null then "sans amont" else "\(.unpushed) non poussé(s)" end)\(if .dirty == null then ", état du worktree illisible" elif .dirty then ", changements non commités" else "" end)",
      (if .prs == null then "    PR inconnues (forge indisponible)" elif (.prs | length) == 0 then "    aucune PR" else (.prs[] | "    " + pr) end),
      (if .alerte then "    " + .alerte else empty end)),
    (if ($r.prs // []) | length > 0 then "PR sans branche locale :", ($r.prs[] | "  \(.headRefName) : " + pr) else empty end),
    (if ($r.preuves | length) > 0 then "Preuves :", ($r.preuves[] | "  \(.sha) (\(.source)) : \(.etat | to_entries | map("\(.key) \(.value)") | join(", ") | if . == "" then "sans référence" else . end)") else empty end),
    "Prochaine décision : \($r.next.step)",
    (if $r.next.prompt then "  Consigne : \($r.next.prompt)" else empty end),
    (if $r.next.command then "  Commande : \($r.next.command)" else empty end)'
}

if [[ "${1:-}" == --selftest ]]; then
  # L'autotest est tenu dans le checkout de cothon, hors du paquet installé.
  st="$(cd "$here"/../../.. 2>/dev/null && pwd)/scripts/test/specs.test.sh"
  [[ -f "$st" ]] || { printf '%s : --selftest demande un checkout de cothon (autotest absent : %s)\n' cothon-specs "$st" >&2; exit 2; }
  exec bash "$st"
fi
if [[ "${1:-}" == --help ]]; then usage; exit 0; fi
if [[ "${1:-}" == --project ]]; then
  [[ $# -ge 3 ]] || fail "--project attend un dossier et une commande"
  cd "$2"; shift 2
fi
[[ -f "$reader" ]] || fail "work-status.sh absent (preset bin/work-status)"

# Spec active (port-tracking.md, « Unité active ») : PERIPLE_SPEC, puis le pointeur, puis la branche spec/<slug>.
# Une source posée et invalide sort 2 sans repli ; rien de posé laisse active vide. Jamais dans une substitution.
ptr=.cothon/untracked/spec-active
none="aucune spec active (PERIPLE_SPEC, $ptr ou branche spec/<slug>)"
local_docs() { [[ ! -L docs && ! -L docs/specs ]] || fail "docs/specs doit être un dossier local"; }
local_untracked() { [[ ! -L .cothon && ! -L .cothon/untracked ]] || fail ".cothon/untracked doit être un dossier local"; }
readable() {
  [[ "$1" =~ ^[a-z0-9]+([.-][a-z0-9]+)*$ && ! -L "docs/specs/$1" && ! -L "docs/specs/$1/spec.md" && -f "docs/specs/$1/spec.md" ]]
}
active_slug() {
  local v b
  active=""
  local_docs
  if [[ -n "${PERIPLE_SPEC:-}" ]]; then
    readable "$PERIPLE_SPEC" || fail "PERIPLE_SPEC ne désigne pas une spec lisible"
    active=$PERIPLE_SPEC; return 0
  fi
  local_untracked
  if [[ -e "$ptr" || -L "$ptr" ]]; then
    [[ ! -L "$ptr" && -f "$ptr" ]] || fail "$ptr doit être un fichier local"
    v=$(head -c 256 "$ptr") || fail "$ptr ne désigne pas une spec lisible"
    v=${v%%$'\n'*}; v=${v%"${v##*[![:space:]]}"}
    readable "$v" || fail "$ptr ne désigne pas une spec lisible"
    active=$v; return 0
  fi
  b=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || b=""
  [[ "$b" == spec/* ]] || return 0
  b=${b#spec/}
  if readable "$b"; then active=$b; return 0; fi
  [[ "$b" =~ ^(.+)-t[0-9]+$ ]] || return 0
  b=${BASH_REMATCH[1]}
  if readable "$b"; then active=$b; fi
}
# Slug omis, reconnu au nombre d'arguments : l'opération reçoit le slug de la spec active.
case "${1:-}:$#" in
  check:1|validate:1|complete:1|reopen:1|task:3)
    active_slug
    [[ -n "$active" ]] || fail "$none"
    set -- "$1" "$active" "${@:2}" ;;
esac
case "${1:-}" in
  list) [[ $# == 1 ]] || fail "list n’attend pas d’argument"; exec bash "$reader" . ;;
  priority) [[ $# == 1 ]] || fail "priority n’attend pas d’argument"; exec bash "$reader" --priority . ;;
  check-index) [[ $# == 1 ]] || fail "check-index n’attend pas d’argument"; exec bash "$reader" --check . ;;
  show)
    [[ $# == 2 || ( $# == 3 && "$3" == --text ) ]] || fail "show attend un identifiant, puis --text en option"
    # Source (vue-de-reprise-suite, D1) : origin/main quand le dossier de la spec n'y a rien de local
    # (ni changement, fichiers non suivis compris, ni commit de origin/main..HEAD) ou que spec.md manque ici.
    d="docs/specs/$2"; psrc=""; pdir="$d"; ptmp=""; s=""; l=""
    if [[ "$2" =~ ^[a-z0-9]+([.-][a-z0-9]+)*$ ]] && git rev-parse --git-dir >/dev/null 2>&1 \
      && git rev-parse -q --verify 'refs/remotes/origin/main^{commit}' >/dev/null; then
      psrc=travail
      if git cat-file -e "origin/main:$d/spec.md" 2>/dev/null; then
        if [[ ! -f "$d/spec.md" ]]; then psrc=origin/main
        elif s=$(git status --porcelain -- "$d" 2>/dev/null) && l=$(git log --format=%h origin/main..HEAD -- "$d" 2>/dev/null) \
          && [[ -z "$s$l" ]]; then psrc=origin/main; fi
      fi
    fi
    if [[ "$psrc" == origin/main ]]; then
      ptmp=$(mktemp -d) || fail "dossier temporaire impossible"
      trap 'rm -rf "$ptmp"' EXIT
      # Toutes les specs d'origin/main, pour que les dépendances se lisent à la même source ; en échec : dossier de travail.
      if git archive --format=tar origin/main docs/specs | tar -xf - -C "$ptmp" 2>/dev/null \
        && l=$(git log -1 --format=%cI origin/main -- "$d") \
        && item=$(bash "$reader" --json "$ptmp" | jq -ce --arg id "$2" --arg u "$l" \
          '[.[] | select(.id == $id) | .updated_at = (if $u == "" then null else $u end)] | select(length > 0)'); then
        pdir="$ptmp/$d"
      else psrc=travail; fi
    fi
    if [[ "$psrc" != origin/main ]]; then
      item=$(bash "$reader" --json . | jq -ce --arg id "$2" '[.[] | select(.id == $id)] | select(length > 0)') || exit 1
      d=$(jq -r '.[0].path' <<< "$item"); pdir="$d"
    fi
    rep=$(reprise "$2" "$d" "$pdir" "$psrc" "$(jq -r '.[0].raw_status // ""' <<< "$item")") || exit 2
    item=$(jq --argjson r "$rep" '.[0].reprise = $r' <<< "$item")
    if [[ $# == 3 ]]; then reprise_text <<< "$item"; else printf '%s\n' "$item"; fi
    exit ;;
  check)
    # Lecture seule : avant le verrou, sans work-status.sh ni index.
    if [[ "${2:-}" == --files ]]; then
      [[ $# == 3 ]] || fail "check --files attend un fichier"
      [[ -f "$3" && -r "$3" ]] || fail "liste --files illisible"
      [[ ! -L docs && ! -L docs/specs ]] || fail "docs/specs doit être un dossier local"
      check_files "$3"; exit
    fi
    [[ $# == 2 ]] || fail "check attend un identifiant"
    check_one "$2"; exit 0 ;;
  check-fiche)
    # Lecture seule, avant le verrou, comme check.
    [[ $# == 2 ]] || fail "check-fiche attend un chemin de fiche"
    check_fiche_one "$2"; exit 0 ;;
  active)
    [[ $# == 1 ]] || fail "active n’attend pas d’argument"
    active_slug
    [[ -n "$active" ]] || { printf 'cothon-specs : %s\n' "$none" >&2; exit 1; }
    printf '%s\n' "$active"; exit 0 ;;
  use)
    # Pointeur de la spec active : hors verrou, sans index (jamais versionné, .cothon/.gitignore).
    [[ $# == 2 ]] || fail "use attend un identifiant ou --clear"
    local_docs
    if [[ "$2" != --clear ]]; then
      [[ "$2" =~ ^[a-z0-9]+([.-][a-z0-9]+)*$ ]] || fail "slug attendu : lettres minuscules, chiffres, points et tirets"
      readable "$2" || fail "spec Cothon introuvable"
    fi
    local_untracked
    [[ ! -L "$ptr" && ! -d "$ptr" ]] || fail "$ptr doit être un fichier local"
    if [[ "$2" == --clear ]]; then rm -f "$ptr"; exit 0; fi
    [[ -L "$ptr.tmp" || ! -d "$ptr.tmp" ]] || fail "$ptr doit être un fichier local"
    mkdir -p .cothon/untracked 2>/dev/null || fail ".cothon/untracked doit être un dossier local"
    rm -f "$ptr.tmp"
    printf '%s\n' "$2" > "$ptr.tmp"
    mv -f "$ptr.tmp" "$ptr"
    rc=0; git check-ignore -q "$ptr" 2>/dev/null || rc=$?
    [[ $rc != 1 ]] || printf "cothon-specs : avis : .cothon/untracked/ n'est pas ignoré par git (ligne /untracked/ de .cothon/.gitignore)\n" >&2
    exit 0 ;;
  index) [[ $# == 1 ]] || fail "index n’attend pas d’argument" ;;
  from)
    # Refus d'avant le verrou, dans l'ordre de « Politiques » (spec periple-lot-8) ; la fiche n'est lue qu'une fois conforme.
    [[ $# -ge 2 && $# -le 5 ]] || fail "from attend une fiche, puis au plus un slug, un kind et un order"
    fiche=$2
    fiche_form "$fiche" || fail "fiche attendue : docs/bibliotheque/<chemin>.md"
    fiche_dirs "$fiche" || fail "docs/bibliotheque doit être un dossier local"
    [[ ! -L "$fiche" && -f "$fiche" ]] || fail "fiche introuvable"
    if (( $# >= 3 )); then slug=$3; else slug=${fiche##*/}; slug=${slug%.md}; fi
    [[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || fail "slug attendu : lettres minuscules, chiffres et tirets"
    kind=${4:-feature} order=${5:-requirements-first}
    [[ "$kind" == feature || "$kind" == bug ]] || fail "kind attendu : feature ou bug"
    [[ "$order" == requirements-first || "$order" == design-first ]] || fail "order attendu : requirements-first ou design-first"
    r=0; ( check_fiche_one "$fiche" ) >/dev/null 2>&1 || r=$?
    (( r != 1 )) || fail "fiche non conforme (check-fiche)"
    (( r == 0 )) || fail "contrôle illisible"
    [[ "$(fkey "$fiche" status)" != deprecated ]] || fail "fiche dépréciée"
    title=$(fkey "$fiche" title) || fail "contrôle illisible"
    ;;
  import-conductor)
    # Refus et « rien à importer » avant tout mkdir et tout verrou ; --dry-run prépare hors du projet.
    [[ $# == 1 || ( $# == 2 && "$2" == --dry-run ) ]] || fail "import-conductor n’attend que --dry-run"
    [[ ! -L docs && ! -L docs/specs ]] || fail "docs/specs doit être un dossier local"
    [[ ! -L docs/specs/README.md ]] || fail "l’index doit être un fichier local"
    [[ ! -L conductor && ! -L conductor/tracks ]] || fail "conductor/tracks doit être un dossier local"
    es=""; [[ $# == 1 ]] || es=' (essai)'
    if ! compgen -G 'conductor/tracks/*' > /dev/null; then
    printf 'bilan%s : copiés 0 · déjà importés 0 · non copiés 0 · refus 0\n' "$es"; exit 0
    fi
    if [[ $# == 2 ]]; then
      export PERIPLE_SANS_AVIS=1
      essai=$(mktemp -d "${TMPDIR:-/tmp}/cothon-import.XXXXXX")
      trap 'rm -rf "$essai"' EXIT
      import_conductor "$essai"; exit 0
    fi ;;
  create|rate|depends|task|validate|complete|reopen)
    slug="${2:-}"
    [[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || fail "slug attendu : lettres minuscules, chiffres et tirets"
    ;;
  *) usage >&2; exit 2 ;;
esac

# Une mutation à la fois sur le même index. Un arrêt brutal peut laisser le verrou.
[[ ! -L docs && ! -L docs/specs ]] || fail "docs/specs doit être un dossier local"
mkdir -p docs/specs
# Ancien verrou respecté tant qu'il existe ; à retirer à la version qui suit celle qui publie ce renommage.
[[ ! -e docs/specs/.tracks-lock ]] || fail "une autre opération tient docs/specs/.tracks-lock"
lock=docs/specs/.specs-lock
mkdir "$lock" 2>/dev/null || fail "une autre opération tient $lock"
trap 'rm -rf "$lock"' EXIT
[[ ! -L docs/specs/README.md ]] || fail "l’index doit être un fichier local"
# Écritures : la lecture a déjà donné l'avis d'un adaptateur non écrit (port-tracking.md).
export PERIPLE_SANS_AVIS=1
if [[ "$1" == index ]]; then bash "$reader" --write-index .; exit; fi
if [[ "$1" == import-conductor ]]; then import_conductor "$lock/essai"; exit 0; fi

dir="docs/specs/$slug"
spec="$dir/spec.md"
plan="$dir/plan.md"

header_field() { field "$spec" "$1"; }
rewrite_header() {
  SPEC_HEADER_CHANGES="$1" awk '
    BEGIN { n = split(ENVIRON["SPEC_HEADER_CHANGES"], pairs, "\n"); for (i=1; i<=n; i++) {
      key=pairs[i]; sub(/:.*/, "", key); value[key]=pairs[i]; keys[i]=key
    } }
    NR == 1 { if ($0 != "---") exit 2; print; next }
    !closed && /^---[[:space:]]*$/ {
      for (i=1; i<=n; i++) if (!seen[keys[i]]) print value[keys[i]]
      closed=1
    }
    !closed {
      key=$0; sub(/:.*/, "", key)
      if (key in value) { if (!seen[key]++) print value[key]; next }
    }
    { print }
    END { if (!closed) exit 2 }
  ' "$spec" > "$lock/spec.md" || fail "en-tête de spec illisible"
  mv "$lock/spec.md" "$spec"
}

# Squelettes au standard 1 (periple/standard.md) : skeleton <titre> <kind> <order> [<fiche>] écrit $lock/new ;
# aucune ligne taster avant le premier tour du testeur.
skeleton() {
  mkdir "$lock/new"
  { printf '%s\n' --- 'type: spec' 'status: brouillon' 'issue: 0' 'size: S' 'migration: false' 'sensitive: false' 'standard: 1' \
      "kind: $2" "order: $3" 'quick: false' 'files: []'
    [[ -z "${4:-}" ]] || printf 'fiche: %s\n' "$4"
    printf '%s\n' --- '' "# $1" ''
    if [[ "$2" == feature ]]; then
      printf '%s\n' '## Problème' '' '## Exigences' '' '## Smoke test' '' '## Questions ouvertes'
    else
      printf '%s\n' '## Comportement actuel' '' '## Comportement attendu' '' '## Comportement inchangé' '' '## Cause racine' '' \
        '## Smoke test' '' '## Questions ouvertes'
    fi
  } > "$lock/new/spec.md"
  printf '%s\n' "# Plan : $1" '' 'Spec : [spec.md](spec.md)' '' '## Conception' '' '## Tâches' '' > "$lock/new/plan.md"
  [[ "$2" == feature ]] || printf '%s\n' '### Rouge' '' '### Vert' '' '### Non-régression' '' >> "$lock/new/plan.md"
  printf '%s\n' '## Preuves' >> "$lock/new/plan.md"
}

if [[ "$1" == create ]]; then
  [[ $# -ge 3 && $# -le 5 && -n "$3" && "$3" != *$'\n'* && "$3" != *$'\r'* ]] || fail "create attend un titre sur une ligne"
  title=$3 kind=${4:-feature} order=${5:-requirements-first}
  [[ "$kind" == feature || "$kind" == bug ]] || fail "kind attendu : feature ou bug"
  [[ "$order" == requirements-first || "$order" == design-first ]] || fail "order attendu : requirements-first ou design-first"
  [[ ! -e "$dir" && ! -L "$dir" ]] || fail "cette spec existe déjà"
  skeleton "$title" "$kind" "$order"
  mv "$lock/new" "$dir"
elif [[ "$1" == from ]]; then
  # Spec et fiche écrites dans le verrou ; la spec déplacée d'abord, puis la fiche recopiée sur place (mode et inode gardés).
  [[ ! -e "$dir" && ! -L "$dir" ]] || fail "cette spec existe déjà"
  skeleton "$title" "$kind" "$order" "$fiche"
  LC_ALL=C awk -v s="$slug" "$FVAL_AWK$FADD_AWK" "$fiche" > "$lock/fiche.md" || fail "contrôle illisible"
  mv "$lock/new" "$dir"
  cat "$lock/fiche.md" > "$fiche"
else
  [[ ! -L "$dir" && ! -L "$spec" && -f "$spec" ]] || fail "spec Cothon introuvable"
  items=$(bash "$reader" --json .)
  item=$(jq -ce --arg id "$slug" '.[] | select(.id == $id and .source == "spec")' <<< "$items")
  state=$(jq -r .raw_status <<< "$item")
  case "$1" in
    rate)
      [[ $# == 6 ]] || fail "rate attend quatre notes de 1 à 5"
      for note in "$3" "$4" "$5" "$6"; do [[ "$note" =~ ^[1-5]$ ]] || fail "les notes vont de 1 à 5"; done
      rewrite_header "$(printf 'impact: %s\ncomplexity: %s\nurgency: %s\nconfidence: %s\n' "$3" "$4" "$5" "$6")" ;;
    depends)
      shift 2
      for dep in "$@"; do
        [[ "$dep" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || fail "slug de dépendance invalide : $dep"
      done
      deps=$(jq -cn --args '$ARGS.positional' -- "$@")
      jq -e --arg id "$slug" --argjson deps "$deps" '
        (map(select(.source == "spec") | {key:.id,value:.dependencies}) | from_entries) as $graph |
        ($deps|unique|length) == ($deps|length)
        and all($deps[]; . as $dep | $graph | has($dep))
        and ($deps | unique | until(. as $seen |
          ($seen + [$seen[] as $dep | $graph[$dep][]?] | unique) == $seen;
          . as $seen | ($seen + [$seen[] as $dep | $graph[$dep][]?] | unique)) | index($id) == null)
      ' <<< "$items" >/dev/null || fail "dépendance inconnue, répétée ou cyclique"
      rewrite_header "depends_on: [$(jq -r 'join(", ")' <<< "$deps")]" ;;
    task)
      [[ $# == 4 && ( "$3" =~ ^[1-9][0-9]*$ || "$3" =~ ^T[1-9][0-9]*$ ) ]] || fail "task attend le numéro de la case et son état"
      [[ "$state" == validée && $(jq -r '.state' <<< "$item") != blocked ]] || fail "il faut une spec validée sans dépendance bloquante"
      [[ ! -L "$plan" && -f "$plan" ]] || fail "plan introuvable"
      case "$4" in todo) mark=' ' ;; doing) mark='~' ;; done) mark='x' ;; *) fail "état attendu : todo, doing ou done" ;; esac
      # Une case par position, ou par identifiant T<n> (une seule case « - [ ] T<n> » hors clôture ; 3 : en double).
      rc=0
      awk -v wanted="$3" -v mark="$mark" "$TASK_AWK" "$plan" > "$lock/plan.md" || rc=$?
      [[ $rc != 3 ]] || fail "$3 en double dans le plan"
      [[ $rc == 0 ]] || fail "case introuvable dans le plan"
      mv "$lock/plan.md" "$plan" ;;
    validate)
      [[ $# == 2 && "$state" == brouillon ]] || fail "seule une spec en brouillon peut être validée"
      [[ ! -L "$plan" ]] || fail "le plan doit être un fichier local"
      check_spec "$slug" > "$lock/check" || fail "contrôle illisible"
      if [[ -s "$lock/check" ]]; then
        cat "$lock/check"
        printf 'cothon-specs : validate refusé par le contrôle (%s écarts)\n' "$(wc -l < "$lock/check" | tr -d ' ')" >&2
        exit 1
      fi
      changes='status: validée'
      [[ "$(header_field standard)" != 1 ]] || changes="$changes"$'\n'"order_validated: $(header_field order)"
      rewrite_header "$changes" ;;
    complete)
      [[ $# == 2 && "$state" == validée ]] || fail "seule une spec validée peut être terminée"
      jq -e '.state != "blocked" and .progress != null and .progress.done == .progress.total' <<< "$item" >/dev/null ||
        fail "il reste des tâches ou des dépendances ouvertes"
      rewrite_header 'status: faite' ;;
    reopen)
      [[ $# == 2 && "$state" == faite ]] || fail "seule une spec terminée peut être rouverte"
      rewrite_header 'status: validée' ;;
  esac
fi
bash "$reader" --write-index .

#!/usr/bin/env bash
# sample-extract.sh: bounded excerpt extraction from a locally downloaded upstream file.
# Owner: dataset-engineer. It never touches the network.
#
# Usage:
#   sample-extract.sh dblp-xml    --input dblp.xml[.gz] --keys KEYS  --out FILE [--max-records N]
#   sample-extract.sh dblp-filter --input dblp.xml[.gz] --prefixes P --year-min Y --year-max Y
#                                 --out FILE [--types T,T] [--max-records N] [--max-est-candidates N]
#   sample-extract.sh jsonl       --input F.jsonl[.gz]  --dois DOIS  --out FILE [--max-records N]
#   sample-extract.sh csv         --input F.csv[.gz]    --dois DOIS  --out FILE [--max-records N]
#
# dblp-xml keeps the records whose key attribute is listed in KEYS (one key per line) and wraps
#   them in the dump's own XML header, DOCTYPE, and <dblp> root. It assumes that each record's
#   start tag begins a line, as in the sample; confirm this on the real dump before relying on it.
# dblp-filter keeps EVERY record whose type is in T (default article,inproceedings), whose key
#   starts with a venue-stream prefix listed in P (one per line, conf/<x>/ or journals/<x>/), and
#   whose <year> is within [Y-min, Y-max]. It never truncates: if more records match than
#   --max-records, it prints the statistics and writes nothing (exit 3), so the selection rule is
#   exact and reproducible. It checks the one-record-start-per-line layout on the whole input and
#   refuses (exit 4) if any line outside a record, or after a record's close tag, is unexpected.
#   It prints "action=stats" lines: records by type, year, and prefix; author mentions; teams over
#   50 authors; ORCID and DOI counts; and an ESTIMATE of the Hadoop Job 4+5 blocking candidates
#   (mention key surname|first-initial, work key first 4 title tokens, chunks of 500, as in
#   modules/hadoop Blocking.scala, with entity and Unicode handling approximated). With
#   --max-est-candidates it refuses (exit 3, nothing written) an extract above that estimate.
# jsonl keeps lines that contain any DOI from DOIS anywhere in the line (case-insensitive fixed
#   string), so a work that only cites the DOI is kept too. Exact filtering is the parser's job.
# csv keeps the header line plus matching lines.
# Bounds: --max-records defaults to 100, hard cap 1000 (dblp-filter: default 12000, hard cap
#   20000). If --out resolves (missing directories,
#   '..', and case included) inside datasets/samples, the result must be at most 65536 bytes.
#   The file written is exactly that resolved path. A symlink --out is refused, and so is a
#   backslash in --out except on MSYS/Cygwin, where it is a separator (SC_TEST_PATH_STYLE: tests).
# Idempotency: an existing --out with identical content is left untouched (action=skip).
# After writing, the sha256 is printed. Record it with record-sample-checksums.sh and in the
# manifest. License check is manual: only extract from sources whose license permits
# redistribution (see the manifest), and record the excerpt's provenance there.
set -euo pipefail

SC_TAG="sample-extract"
# shellcheck source=datasets/scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

readonly MAX_RECORDS_CAP=1000
readonly FILTER_RECORDS_DEFAULT=12000
readonly FILTER_RECORDS_CAP=20000
readonly SAMPLE_MAX_BYTES=65536
readonly DBLP_PUB_TYPES_RE='^(article|inproceedings|proceedings|book|incollection|phdthesis|mastersthesis)$'
readonly DBLP_PREFIX_RE='^(conf|journals)/[A-Za-z0-9_-]+/$'

[[ $# -ge 1 ]] || { awk 'NR > 1 && /^set -euo/ { exit } NR > 1' "${BASH_SOURCE[0]}" >&2; exit 2; }
mode="$1"
shift
input="" keys="" prefixes="" out="" max="" ymin="" ymax="" types="article,inproceedings" max_cand=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --input) input="${2:?}"; shift ;;
    --keys | --dois) keys="${2:?}"; shift ;;
    --prefixes) prefixes="${2:?}"; shift ;;
    --year-min) ymin="${2:?}"; shift ;;
    --year-max) ymax="${2:?}"; shift ;;
    --types) types="${2:?}"; shift ;;
    --max-est-candidates) max_cand="${2:?}"; shift ;;
    --out) out="${2:?}"; shift ;;
    --max-records) max="${2:?}"; shift ;;
    *) sc_die 2 "unknown argument: $1" ;;
  esac
  shift
done
[[ -f "$input" ]] || sc_die 2 "--input file not found: $input"
if [[ "$mode" == "dblp-filter" ]]; then
  [[ -f "$prefixes" ]] || sc_die 2 "--prefixes file not found: $prefixes"
  [[ "$ymin" =~ ^[0-9]{4}$ && "$ymax" =~ ^[0-9]{4}$ ]] || sc_die 2 "--year-min and --year-max must be four-digit years"
  ((10#$ymin <= 10#$ymax)) || sc_die 2 "--year-min $ymin is after --year-max $ymax"
  IFS=, read -r -a type_list <<<"$types"
  [[ ${#type_list[@]} -ge 1 ]] || sc_die 2 "--types is empty"
  for t in "${type_list[@]}"; do
    [[ "$t" =~ $DBLP_PUB_TYPES_RE ]] || sc_die 2 "--types: not a dblp publication type: $t"
  done
  [[ -z "$max_cand" ]] || sc_is_uint "$max_cand" || sc_die 2 "--max-est-candidates must be an unsigned integer"
  max="${max:-$FILTER_RECORDS_DEFAULT}"
  cap=$FILTER_RECORDS_CAP
else
  [[ -f "$keys" ]] || sc_die 2 "--keys/--dois file not found: $keys"
  [[ -z "$prefixes$ymin$ymax$max_cand" ]] || sc_die 2 "--prefixes, --year-min, --year-max, --max-est-candidates apply to dblp-filter only"
  max="${max:-100}"
  cap=$MAX_RECORDS_CAP
fi
[[ -n "$out" ]] || sc_die 2 "--out is required"
sc_is_uint "$max" || sc_die 2 "--max-records must be an unsigned integer"
((max <= cap)) || sc_die 3 "--max-records $max exceeds cap $cap"

# Path style decides what a backslash in --out means. windows (MSYS, MinGW, Cygwin, Git Bash): a
# separator, normalized to '/' once. posix (Linux, CI, WSL, macOS): a literal filename character,
# so an --out containing one is refused, because the cap decision and the file name would differ.
# SC_TEST_PATH_STYLE=posix|windows forces the branch; it exists for run-tests.sh only. Forcing it
# cannot skip the cap: the script always writes exactly the path it resolved.
path_style="${SC_TEST_PATH_STYLE:-}"
if [[ -z "$path_style" ]]; then
  case "$(uname -s 2>/dev/null || echo unknown)" in
    MINGW* | MSYS* | CYGWIN*) path_style=windows ;;
    *) path_style=posix ;;
  esac
fi
case "$path_style" in
  windows) out="${out//\\//}" ;;
  posix) [[ "$out" != *\\* ]] || sc_die 2 "--out contains a backslash, which is a literal filename character on this host; use '/' separators: $out" ;;
  *) sc_die 2 "SC_TEST_PATH_STYLE must be posix or windows, not: $path_style" ;;
esac

reader() {
  case "$input" in
    *.gz) gzip -dc -- "$input" ;;
    *) cat -- "$input" ;;
  esac
}

tmp="$(mktemp "${TMPDIR:-/tmp}/sc-extract.XXXXXX")"
trap 'rm -f "$tmp" "$tmp.keys" "$tmp.stats"' EXIT
tr -d '\r' <"${keys:-$prefixes}" | sed '/^[[:space:]]*$/d;/^#/d' >"$tmp.keys"
if [[ "$mode" == "dblp-filter" ]]; then
  [[ -s "$tmp.keys" ]] || sc_die 2 "--prefixes lists no prefix: $prefixes"
  while IFS= read -r p; do
    [[ "$p" =~ $DBLP_PREFIX_RE ]] || sc_die 2 "--prefixes: not a venue-stream prefix (conf/<x>/ or journals/<x>/): $p"
  done <"$tmp.keys"
fi

sc_step "action=extract mode=$mode input=$(basename "$input") max_records=$max"
# Early exit (head, awk exit) closes the pipe on purpose; SIGPIPE in the reader is expected,
# so pipefail is off for the extraction only. Input integrity is the fetch checksum's job.
set +o pipefail
case "$mode" in
  dblp-xml)
    {
      printf '<?xml version="1.0" encoding="ISO-8859-1"?>\n<!DOCTYPE dblp SYSTEM "dblp.dtd">\n<dblp>\n'
      reader | awk -v max="$max" -v keyfile="$tmp.keys" '
        BEGIN {
          while ((getline k < keyfile) > 0) want[k] = 1
          types = "^<(article|inproceedings|proceedings|book|incollection|phdthesis|mastersthesis|www|person|data)[ >]"
        }
        !inrec && $0 ~ types {
          t = $0; sub(/^</, "", t); sub(/[ >].*$/, "", t)
          k = ""
          if (match($0, /key="[^"]*"/)) k = substr($0, RSTART + 5, RLENGTH - 6)
          inrec = 1; keep = (k in want) && n < max; buf = ""
        }
        inrec {
          if (keep) buf = buf $0 "\n"
          if (index($0, "</" t ">")) {
            if (keep) { printf "%s", buf; n++ }
            inrec = 0
            if (n >= max) exit
          }
        }
      '
      printf '</dblp>\n'
    } >"$tmp"
    ;;
  dblp-filter)
    # Reads the whole input (no early exit), so pipefail is back on: a corrupt or truncated gzip
    # stream fails the run instead of yielding a silently short extract. LC_ALL=C: byte semantics.
    set -o pipefail
    {
      printf '<?xml version="1.0" encoding="ISO-8859-1"?>\n<!DOCTYPE dblp SYSTEM "dblp.dtd">\n<dblp>\n'
      reader | LC_ALL=C awk -v ymin="$ymin" -v ymax="$ymax" -v typelist="$types" \
        -v keyfile="$tmp.keys" -v statsfile="$tmp.stats" '
        # Blocking-candidate estimate, approximating modules/hadoop Blocking.scala and
        # DblpRecordParser.normalizeName: entities become their base letter (numeric references a
        # "u<code>" token), lowercase, non-alphanumerics become spaces. Chunks of 500 (maxBlock).
        function pairs(n,   q, r) { q = int(n / 500); r = n - q * 500; return q * 124750 + r * (r - 1) / 2 }
        function norm(s) {
          gsub(/&(amp|lt|gt|quot|apos);/, " ", s)
          while (match(s, /&#[0-9]+;/)) s = substr(s, 1, RSTART - 1) "u" substr(s, RSTART + 2, RLENGTH - 3) substr(s, RSTART + RLENGTH)
          while (match(s, /&[A-Za-z][A-Za-z0-9]*;/)) s = substr(s, 1, RSTART - 1) substr(s, RSTART + 1, 1) substr(s, RSTART + RLENGTH)
          s = tolower(s)
          gsub(/[^a-z0-9 ]+/, " ", s)
          gsub(/ +/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s)
          return s
        }
        function mkey(s,   tk, k, i, sur, first) {
          k = split(s, tk, " "); sur = ""
          for (i = k; i >= 1; i--) if (tk[i] ~ /[a-z]/) { sur = tk[i]; break }
          if (sur == "") return ""
          first = ""
          if (tk[1] != sur && match(tk[1], /[a-z]/)) first = substr(tk[1], RSTART, 1)
          return sur "|" first
        }
        function wkey(s,   tk, k, i, r) {
          sub(/^[ \t]*<title[^>]*>/, "", s); sub(/<\/title>.*$/, "", s); gsub(/<[^>]+>/, "", s)
          k = split(norm(s), tk, " ")
          if (k == 0) return ""
          r = tk[1]; for (i = 2; i <= k && i <= 4; i++) r = r " " tk[i]
          return r
        }
        function joined(arr, label,   ks, n, i, j, k, x, s) {
          n = 0; for (k in arr) ks[++n] = k
          for (i = 2; i <= n; i++) { x = ks[i]; j = i - 1; while (j > 0 && ks[j] > x) { ks[j + 1] = ks[j]; j-- } ks[j + 1] = x }
          s = ""; for (i = 1; i <= n; i++) s = s " " label "." ks[i] "=" arr[ks[i]]
          return s
        }
        function clip(s) { s = substr(s, 1, 80); gsub(/[^A-Za-z0-9<>\/="._:-]/, "_", s); return s }
        BEGIN {
          while ((getline p < keyfile) > 0) want[p] = 1
          nt = split(typelist, ta, ","); for (i = 1; i <= nt; i++) okt[ta[i]] = 1
          types = "^<(article|inproceedings|proceedings|book|incollection|phdthesis|mastersthesis|www|person|data)[ >]"
        }
        !inrec {
          if ($0 ~ types) {
            t = $0; sub(/^</, "", t); sub(/[ >].*$/, "", t)
            k = ""; if (match($0, /key="[^"]*"/)) k = substr($0, RSTART + 5, RLENGTH - 6)
            kp = ""; if (split(k, ks, "/") >= 3) kp = ks[1] "/" ks[2] "/"
            pt = ""; if (match($0, /publtype="[^"]*"/)) pt = substr($0, RSTART + 10, RLENGTH - 11)
            inrec = 1; keep = (t in okt) && (kp in want)
            buf = ""; year = ""; title = ""; na = 0; doi = 0; orc = 0; hi = 0
          } else if ($0 !~ /^(<\?xml |<!DOCTYPE |<dblp>[ \t\r]*$|<\/dblp>[ \t\r]*$)/ && $0 !~ /^[ \t\r]*$/) {
            stray++; if (fstray == "") fstray = clip($0)
          }
        }
        inrec {
          if (keep) {
            buf = buf $0 "\n"
            if ($0 ~ /[\200-\377]/) hi++
            if ($0 ~ /^<author[ >]/) {
              a = $0; if (a ~ /^<author[^>]* orcid="/) orc++
              sub(/^<author[^>]*>/, "", a); sub(/<\/author>.*$/, "", a); au[++na] = a
            } else if ($0 ~ /^<year>/) year = substr($0, 7, 4)
            else if ($0 ~ /^<title[ >]/) title = $0
            else if ($0 ~ /^<ee[ >]/ && $0 ~ /doi\.org\//) doi = 1
          }
          c = index($0, "</" t ">")
          if (c) {
            inrec = 0
            if (substr($0, c + length(t) + 3) !~ /^[ \t\r]*$/) { trailing++; if (ftrail == "") ftrail = clip($0) }
            if (keep && year ~ /^[0-9][0-9][0-9][0-9]$/ && year + 0 >= ymin + 0 && year + 0 <= ymax + 0) {
              printf "%s", buf
              matched++; tc[t]++; yc[year]++; pc[kp]++; if (pt != "") ptc[pt]++
              mentions += na; if (na > maxa) maxa = na; if (na > 50) over50++; if (na == 0) noauth++
              orcids += orc; dois += doi; nonascii += hi
              for (i = 1; i <= na; i++) { m = mkey(norm(au[i])); if (m != "") mb[m]++; else nokey++ }
              w = wkey(title); if (w != "") wb[w]++
            }
          }
        }
        END {
          f = statsfile
          printf "records=%d mentions=%d max_authors=%d teams_over_50=%d records_without_authors=%d records_with_doi=%d mentions_with_orcid=%d non_ascii_lines=%d\n", matched, mentions, maxa, over50, noauth, dois, orcids, nonascii > f
          print "by_type" joined(tc, "type") > f
          print "by_year" joined(yc, "year") > f
          print "by_prefix" joined(pc, "prefix") > f
          print "by_publtype" joined(ptc, "publtype") > f
          nmiss = 0; for (p in want) if (!(p in pc)) { miss[p] = 0; nmiss++ }
          print "prefixes_without_records=" nmiss joined(miss, "missing") > f
          nb = 0; big = 0; bigk = "-"; ov = 0; mc = 0
          for (k in mb) { nb++; mc += pairs(mb[k]); if (mb[k] > 500) ov++; if (mb[k] > big || (mb[k] == big && k < bigk)) { big = mb[k]; bigk = k } }
          nw = 0; wbig = 0; wbigk = "-"; wc = 0
          for (k in wb) { nw++; wc += pairs(wb[k]); if (wb[k] > wbig || (wb[k] == wbig && k < wbigk)) { wbig = wb[k]; wbigk = k } }
          gsub(/ /, "_", wbigk)
          printf "mention_blocks=%d largest_mention_block=%s:%d mention_blocks_over_500=%d mentions_without_key=%d est_mention_candidates=%.0f\n", nb, bigk, big, ov, nokey, mc > f
          printf "work_blocks=%d largest_work_block=%s:%d est_work_candidates=%.0f est_candidates=%.0f\n", nw, wbigk, wbig, wc, mc + wc > f
          printf "layout_stray_lines=%d layout_trailing_after_close=%d layout_unclosed_at_end=%d first_stray=%s first_trailing=%s\n", stray, trailing, inrec ? 1 : 0, (fstray == "" ? "-" : fstray), (ftrail == "" ? "-" : ftrail) > f
        }
      ' || sc_die 4 "reading or filtering the input failed (corrupt or truncated input?): $input"
      printf '</dblp>\n'
    } >"$tmp"
    ;;
  jsonl | csv)
    # Case-insensitive fixed-string match in awk (GNU grep 3.0 on MSYS aborts on grep -i -F -f).
    reader | awk -v max="$max" -v keyfile="$tmp.keys" -v header="$([[ $mode == csv ]] && echo 1 || echo 0)" '
      BEGIN { while ((getline k < keyfile) > 0) want[++nk] = tolower(k) }
      header == 1 && NR == 1 { print; next }
      {
        l = tolower($0)
        for (i = 1; i <= nk; i++) if (index(l, want[i])) { print; if (++n >= max) exit; break }
      }
    ' >"$tmp"
    ;;
  *) sc_die 2 "unknown mode: $mode (dblp-xml|dblp-filter|jsonl|csv)" ;;
esac
set -o pipefail

if [[ "$mode" == "dblp-filter" ]]; then
  while IFS= read -r l; do sc_step "action=stats $l"; done <"$tmp.stats"
  # stat NAME: the value of NAME=<value> in the statistics (0 if absent).
  stat() { tr ' ' '\n' <"$tmp.stats" | awk -F= -v k="$1" '$1 == k { print $2; f = 1; exit } END { if (!f) print 0 }'; }
  if (($(stat layout_stray_lines) + $(stat layout_trailing_after_close) + $(stat layout_unclosed_at_end) > 0)); then
    sc_die 4 "input layout differs from one record start per line (see layout_* stats); nothing written"
  fi
  n_rec="$(stat records)"
  ((n_rec > 0)) || sc_die 3 "no record matched the prefixes, types, and years; nothing written"
  ((n_rec <= max)) || sc_die 3 "$n_rec records match, more than --max-records $max (the rule is never truncated); nothing written"
  est="$(stat est_candidates)"
  if [[ -n "$max_cand" ]] && ((est > max_cand)); then
    sc_die 3 "estimated blocking candidates $est exceed --max-est-candidates $max_cand; nothing written"
  fi
  (($(stat prefixes_without_records) == 0)) ||
    sc_step "action=warn reason=prefix-without-records count=$(stat prefixes_without_records) note=check_the_prefix_spelling_(see_missing.*)"
  (($(stat non_ascii_lines) == 0)) ||
    sc_step "action=warn reason=non-ascii-bytes lines=$(stat non_ascii_lines) note=the_header_declares_ISO-8859-1"
fi

# resolve_out PATH: print the absolute, normalized form of PATH without requiring it to exist.
# The nearest existing ancestor is resolved physically (cd + pwd -P); the missing remainder is
# normalized lexically ('.' dropped, '..' pops). Backslashes were handled above. Returns 1 on failure.
resolve_out() {
  local p="$1" d rest="" base part
  local -a parts stack
  d="$(dirname -- "$p")"
  rest="$(basename -- "$p")"
  while [[ ! -d "$d" ]]; do
    [[ "$d" == "." || "$d" == "/" ]] && return 1
    rest="$(basename -- "$d")/$rest"
    d="$(dirname -- "$d")"
  done
  base="$(cd -- "$d" 2>/dev/null && pwd -P)" || return 1
  [[ "$base" == /* ]] || return 1
  IFS=/ read -r -a parts <<<"${base#/}/$rest"
  stack=()
  for part in "${parts[@]}"; do
    case "$part" in
      "" | .) ;;
      ..) ((${#stack[@]} > 0)) && unset 'stack[${#stack[@]}-1]' ;;
      *) stack+=("$part") ;;
    esac
  done
  local IFS=/
  printf '/%s\n' "${stack[*]}"
}

[[ -d "$out" ]] && sc_die 2 "--out is a directory: $out (name the output file)"
case "$(basename -- "$out")" in
  . | .. | "") sc_die 2 "--out must name a file: $out" ;;
esac
bytes="$(sc_file_bytes "$tmp")"
# Fail closed: an --out that cannot be resolved is refused, not treated as outside the samples.
resolved="$(resolve_out "$out")" || sc_die 2 "cannot resolve --out path: $out"
[[ -n "$resolved" && "$resolved" != "/" ]] || sc_die 2 "cannot resolve --out path: $out"
# An existing symlink at --out (dangling or not) is refused: cp -f would write through it to a
# target the cap decision never saw. Ancestors are already resolved physically above.
[[ -L "$resolved" ]] && sc_die 2 "--out is a symlink; name a regular file: $out"
[[ -d "$resolved" ]] && sc_die 2 "--out is a directory: $out (name the output file)"
# Case-insensitive on every platform: Windows and MSYS paths are case-insensitive, and on a
# case-sensitive file system the extra matches only make the cap stricter.
case "$(printf '%s' "$resolved" | tr '[:upper:]' '[:lower:]')" in
  */datasets/samples/*)
    ((bytes <= SAMPLE_MAX_BYTES)) || sc_die 3 "excerpt is $bytes bytes; repository samples are limited to $SAMPLE_MAX_BYTES (out resolves to $resolved)"
    ;;
esac

# From here on only the resolved path is used, so the file written is the file the cap judged.
if [[ -f "$resolved" ]] && cmp -s "$tmp" "$resolved"; then
  sc_step "action=skip out=$resolved reason=identical-content sha256=$(sc_hash sha256 "$resolved")"
  exit 0
fi
mkdir -p -- "$(dirname -- "$resolved")"
cp -f -- "$tmp" "$resolved"
sc_step "action=written out=$resolved bytes=$bytes sha256=$(sc_hash sha256 "$resolved")"

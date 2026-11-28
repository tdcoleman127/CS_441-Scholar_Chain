#!/usr/bin/env bash
# make-plots.sh: regenerate every Phase 15 derived plot, data table, and caption from the raw files.
# Owner: experiment-engineer. Offline; reads raw evidence only; writes only experiments/phase-15/plots/.
#
# Usage (from anywhere inside the repository):
#   bash experiments/phase-15/tools/make-plots.sh            regenerate into experiments/phase-15/plots/
#   bash experiments/phase-15/tools/make-plots.sh --check    regenerate into a temp directory and compare it
#                                                            byte for byte, after removing CR on both sides,
#                                                            with the committed plots (exit 1 on any difference
#                                                            or missing file). After a new raw run (for example
#                                                            D c3) --check reports NOT-REPRODUCED until the plots
#                                                            are regenerated and committed: that is by design.
# Inputs: experiments/phase-15/plots/inputs.tsv (which runs to plot). Tool: Python 3 standard library only
# (experiments/phase-15/tools/derive_plots.py), run isolated (-I) and without bytecode files (-B).

set -Eeuo pipefail
IFS=$'\n\t'

ROOT="$(git rev-parse --show-toplevel)"
cd -- "$ROOT"
PY=""
for cand in python3 python; do
  if command -v "$cand" >/dev/null 2>&1 && "$cand" -I -B -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
    PY="$cand"
    break
  fi
done
[[ -n "$PY" ]] || {
  printf '[make-plots] FAIL: no working Python 3.8+ (python3 or python) on PATH\n' >&2
  exit 2
}
readonly SCRIPT="experiments/phase-15/tools/derive_plots.py"
readonly PLOTS="experiments/phase-15/plots"

case "${1:-}" in
  "")
    "$PY" -I -B "$SCRIPT"
    printf '[make-plots] RESULT status=WRITTEN dir=%s python=%s\n' "$PLOTS" "$("$PY" -I -B -c 'import platform; print(platform.python_version())')"
    ;;
  --check)
    tmp="$(mktemp -d)"
    trap 'rm -rf -- "$tmp"' EXIT
    "$PY" -I -B "$SCRIPT" --out "$tmp" >/dev/null
    diffs=0
    for f in "$tmp"/*; do
      name="${f##*/}"
      if [[ ! -f "$PLOTS/$name" ]]; then
        printf '[make-plots] CHECK MISSING %s/%s\n' "$PLOTS" "$name"
        diffs=$((diffs + 1))
      # CR is stripped on both sides (review-14 finding 8): the generator always writes LF, but a Git
      # checkout with core.autocrlf=true turns the committed text files into CRLF on Windows, which is a
      # line-ending conversion, not a change in content. Any other byte difference still fails.
      elif cmp -s <(tr -d '\r' <"$f") <(tr -d '\r' <"$PLOTS/$name"); then
        printf '[make-plots] CHECK SAME %s\n' "$name"
      else
        printf '[make-plots] CHECK DIFFERS %s\n' "$name"
        diffs=$((diffs + 1))
      fi
    done
    if ((diffs > 0)); then
      printf '[make-plots] RESULT status=NOT-REPRODUCED differences=%s\n' "$diffs"
      exit 1
    fi
    printf '[make-plots] RESULT status=REPRODUCED\n'
    ;;
  *)
    printf 'usage: bash experiments/phase-15/tools/make-plots.sh [--check]\n' >&2
    exit 2
    ;;
esac

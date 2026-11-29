#!/usr/bin/env bash
# g7_verify_checksums.sh: verify every SHA256SUMS of the sealed experiment runs and the deployment
# evidence directories. Owner: experiment-engineer. Read only; prints one line per manifest and a
# RESULT line. Usage (from anywhere in the repository): bash experiments/phase-16/eval/tools/g7_verify_checksums.sh
set -Eeuo pipefail
IFS=$'\n\t'
ROOT="$(git rev-parse --show-toplevel)"
cd -- "$ROOT"
ok=0
bad=0
while IFS= read -r sums; do
  dir="$(dirname -- "$sums")"
  n="$(grep -c . -- "$sums" || true)"
  if out="$(cd -- "$dir" && sha256sum --quiet -c SHA256SUMS 2>&1)"; then
    printf 'VERIFY OK %s entries=%s\n' "$dir" "$n"
    ok=$((ok + 1))
  else
    printf 'VERIFY FAIL %s entries=%s\n' "$dir" "$n"
    printf '%s\n' "$out" | sed 's/^/  /'
    bad=$((bad + 1))
  fi
done < <(git ls-files -- 'experiments/results/**/SHA256SUMS' 'reports/deployments/**/SHA256SUMS' 'experiments/phase-16/**/SHA256SUMS' | sort)
printf '[g7-verify] RESULT manifests_ok=%s manifests_failed=%s\n' "$ok" "$bad"
[[ "$bad" -eq 0 ]]

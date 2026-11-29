#!/usr/bin/env bash
# redact-copy.sh <src> <dst>: copy one captured file into raw/, replacing the local user-profile
# path prefix with <USERPROFILE>, then the host name with <HOST> and the user name with <USER>.
# Owner: experiment-engineer. The literal values come from the environment at run time and are
# never written to the repository. No other byte changes.
set -Eeuo pipefail
src="$1"
dst="$2"
user="$(basename -- "$HOME")"
host="$(hostname)"
[[ -n "$user" && -n "$host" ]]
sed -e "s#C:\\\\Users\\\\${user}#<USERPROFILE>#g" \
    -e "s#C:/Users/${user}#<USERPROFILE>#g" \
    -e "s#/c/Users/${user}#<USERPROFILE>#g" \
    -e "s#${host}#<HOST>#g" \
    -e "s#${user}#<USER>#g" -- "$src" > "$dst"

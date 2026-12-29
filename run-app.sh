#!/bin/sh
# run-app.sh <app> <run|release> [folder]: runs that command from apps.json in the app's folder, with only the secrets it lists.
set -eu

app=$(jq -c --arg name "$1" '.[] | select(.name == $name)' /hub/page/apps.json)
command=$(printf '%s' "$app" | jq -r --arg field "$2" '.[$field]')
secrets=$(printf '%s' "$app" | jq -r '.secrets[]')

cd "${3:-/$1}"
set --
for secret in $secrets; do
  value=$(printenv "$secret") || {
    echo "The secret $secret is not set on the Fly app." >&2
    exit 1
  }
  set -- "$@" "$secret=$value"
done
exec env -i PATH="$PATH" HOME="$HOME" "$@" sh -c "exec $command"

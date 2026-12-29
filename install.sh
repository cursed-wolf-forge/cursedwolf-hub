#!/bin/bash
# install.sh <app>: reads the app's folder from stdin as a .tar.gz and switches the app to it. The other apps keep running.
# A version that does not start is replaced by the one before it, and this fails.
set -euo pipefail

name=$1
serve=$(jq -er --arg name "$name" '.[] | select(.name == $name) | .serve' /hub/page/apps.json) || {
  echo "The hub's apps.json has no app called $name." >&2
  exit 1
}
home=/data/apps/$name
mkdir -p "$home"
exec 9> "$home/lock"
flock 9

answers() {
  case $serve in
    unix:*) set -- --unix-socket "${serve#unix:}" http://localhost/ ;;
    *) set -- "http://127.0.0.1:$serve/" ;;
  esac
  # Any answer but a server error will do: the wiki refuses a request that has no Tailscale identity.
  case $(curl -s -m 5 -o /dev/null -w '%{http_code}' "$@") in [234]??) ;; *) return 1 ;; esac
}

# use <version>: restarts the app from that version, and succeeds once it answers.
use() {
  ln -sfn "$1" "$home/next"
  mv -T "$home/next" "$home/current"
  stopping=
  for _ in $(seq 60); do
    pid=$(cat "/run/hub/$name.pid" 2> /dev/null || true)
    folder=$(readlink "/proc/${pid:-none}/cwd" || true)
    if [ "$folder" = "$home/$1" ]; then
      if answers; then return 0; fi
    elif [[ $folder == "$home"/* && $pid != "$stopping" ]]; then
      kill "$pid" || true
      stopping=$pid
    fi
    sleep 1
  done
  return 1
}

old=$(readlink "$home/current" || true)
find "$home" -mindepth 1 -maxdepth 1 -type d ! -name "$old" -exec rm -rf {} +
new=$(date -u +%Y%m%d-%H%M%S)
mkdir "$home/$new"
tar -xz --no-same-owner -C "$home/$new"

if jq -e --arg name "$name" '.[] | select(.name == $name) | .release' /hub/page/apps.json > /dev/null; then
  /hub/run-app.sh "$name" release "$home/$new" 9>&-
fi
if use "$new"; then
  echo "$name is now running $new."
  exit
fi

echo "$name $new did not answer within a minute. Its output is in: fly logs --app meal-roulette" >&2
if [ -z "$old" ]; then
  rm "$home/current"
elif use "$old"; then
  echo "$name is back on $old." >&2
else
  echo "$name does not answer on $old either." >&2
fi
exit 1

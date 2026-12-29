#!/bin/sh
# Runs every app in apps.json. Each one, and the hub page, is a tailnet device of its own.
set -eu

run=/run/hub
apps=/hub/page/apps.json
mkdir -p "$run" /data/tailnet

# Meal Roulette's identity was kept here before the hub existed.
if [ -d /data/tailscale ] && [ ! -d /data/tailnet/meal-roulette ]; then
  cp -a /data/tailscale /data/tailnet/meal-roulette
fi

# join <device name> <what to serve>
join() {
  mkdir -p "/data/tailnet/$1"
  tailscaled --tun=userspace-networking --port=0 --statedir="/data/tailnet/$1" --socket="$run/$1.sock" &
  until tailscale --socket="$run/$1.sock" up --auth-key="$TS_AUTHKEY" --hostname="$1" --timeout=60s; do
    echo "$1 could not join the tailnet. Trying again in 5 seconds." >&2
    sleep 5
  done
  tailscale --socket="$run/$1.sock" serve --bg "$2"
}

# keep <app>: an app that stops is started again, and never takes the others down.
keep() {
  child=
  trap 'trap - TERM; kill "$child" 2>/dev/null || true; wait "$child" || true; exit 0' TERM
  while :; do
    version=$(readlink "/data/apps/$1/current" || true)
    /hub/run-app.sh "$1" run &
    child=$!
    echo "$child" > "$run/$1.pid"
    wait "$child" || true
    rm -f "$run/$1.pid"
    if [ "$(readlink "/data/apps/$1/current" || true)" != "$version" ]; then continue; fi
    echo "$1 stopped. Starting it again in 5 seconds." >&2
    sleep 5 &
    child=$!
    wait "$child" || true
  done
}

join hub /hub/page &
kept=
for name in $(jq -r '.[].name' "$apps"); do
  mkdir -p "/data/$name" "/run/$name"
  ln -sfn "/data/apps/$name/current" "/$name"
  join "$name" "$(jq -r --arg name "$name" '.[] | select(.name == $name) | .serve' "$apps")" &
  keep "$name" &
  kept="$kept $!"
done

# $kept is a list of process ids, so it is left unquoted.
trap 'trap - TERM; kill $kept 2>/dev/null || true; wait $kept || true; exit 0' TERM
wait $kept

#!/bin/sh
# Runs every app on this machine. Each one, and the hub page, is a tailnet device of its own.
set -eu

run=/run/hub
mkdir -p "$run" /run/wiki
(umask 077 && printf '%s\n' "$WIKI_DEPLOY_KEY" > "$run/wiki_deploy_key")
unset WIKI_DEPLOY_KEY

# join <device name> <what to serve> <folder that keeps its identity>
join() {
  mkdir -p "$3"
  tailscaled --tun=userspace-networking --port=0 --statedir="$3" --socket="$run/$1.sock" &
  until tailscale --socket="$run/$1.sock" up --auth-key="$TS_AUTHKEY" --hostname="$1" --timeout=60s; do
    echo "$1 could not join the tailnet. Trying again in 5 seconds." >&2
    sleep 5
  done
  tailscale --socket="$run/$1.sock" serve --bg "$2"
}

# keep <name> <command>: an app that stops is started again, and never takes the others down.
keep() {
  name=$1
  shift
  child=
  trap 'trap - TERM; kill "$child" 2>/dev/null || true; wait "$child" || true; exit 0' TERM
  while :; do
    "$@" &
    child=$!
    wait "$child" || true
    echo "$name stopped. Starting it again in 5 seconds." >&2
    sleep 5 &
    child=$!
    wait "$child" || true
  done
}

join meal-roulette 8080 /data/tailscale &
join wiki unix:/run/wiki/http.sock /data/tailnet/wiki &
join hub /hub/page /data/tailnet/hub &
unset TS_AUTHKEY

keep meal-roulette env IP=127.0.0.1 PORT=8080 /app/server &
apps=$!
keep wiki env -u DATABASE_URL -u MIGRATE_DATABASE_URL \
  GIT_SSH_COMMAND="ssh -i $run/wiki_deploy_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/wiki/known_hosts" \
  WIKI_BIND=unix:/run/wiki/http.sock \
  WIKI_DOCS_DIR=/data/wiki/docs \
  WIKI_DOCS_REMOTE=git@github.com:kirsten-schelling/cursedwolf-docs.git \
  WIKI_IDENTITY=tailscale \
  /wiki/server &
apps="$apps $!"

# $apps is a list of process ids, so it is left unquoted.
trap 'trap - TERM; kill $apps 2>/dev/null || true; wait $apps || true; exit 0' TERM
wait $apps

#!/bin/bash
# build.sh <image tag>: checks apps.json, takes each app's folder out of its newest image, and builds the hub's image.
set -euo pipefail

problems=$(jq -r '
  def required: ["name", "title", "about", "icon", "image", "run", "serve", "secrets"];
  (.[] | . as $app | required[] | select($app[.] == null) | "\($app.name // "An app") has no \(.)."),
  (.[].name | strings | select(test("^[a-z][a-z0-9-]*$") | not) | "\(.) cannot be a device name."),
  (.[].name | select(IN("hub", "data", "run", "bin", "etc", "usr", "lib", "root", "tmp", "var")) | "\(.) is a name the machine uses itself."),
  (group_by(.name)[] | select(length > 1) | "Two apps are called \(.[0].name)."),
  (group_by(.serve)[] | select(length > 1) | "\(map(.name) | join(" and ")) both serve \(.[0].serve).")
' apps.json)
if [ -n "$problems" ]; then
  echo "$problems" >&2
  exit 1
fi

rm -rf build
mkdir -p build/apps
while IFS=$'\t' read -r name image; do
  docker pull -q "$image:latest"
  container=$(docker create "$image:latest" none)
  docker cp -q "$container:/$name" build/apps/
  docker rm "$container" > /dev/null
done < <(jq -r '.[] | [.name, .image] | @tsv' apps.json)

docker build --pull --build-arg PACKAGES="$(jq -r '[.[].packages // [] | .[]] | unique | join(" ")' apps.json)" --tag "$1" .

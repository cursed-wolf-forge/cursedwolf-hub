#!/bin/bash
# build.sh <image tag>: takes each app's folder out of its image in build/images, and builds the hub's image.
set -euo pipefail

rm -rf build/apps
mkdir -p build/apps
while IFS=$'\t' read -r name image; do
  docker pull -q "$image"
  container=$(docker create "$image" none)
  docker cp -q "$container:/$name" build/apps/
  docker rm "$container" > /dev/null
done < build/images

docker build --pull --build-arg PACKAGES="$(jq -r '[.[].packages // [] | .[]] | unique | join(" ")' apps.json)" --tag "$1" .

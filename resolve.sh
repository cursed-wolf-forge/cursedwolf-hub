#!/bin/bash
# resolve.sh: checks apps.json, writes each app's newest image to build/images, and prints a tag for the hub's image.
# The tag names this commit and those images, so it only changes when there is something to deploy.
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

mkdir -p build
jq -r '.[] | [.name, .image] | @tsv' apps.json | while IFS=$'\t' read -r name image; do
  digest=$(docker buildx imagetools inspect "$image:latest" --format '{{json .Manifest}}' | jq -er .digest)
  printf '%s\t%s\n' "$name" "$image@$digest"
done > build/images
echo "hub-$({ git rev-parse HEAD; cat build/images; } | sha256sum | cut -c1-20)"

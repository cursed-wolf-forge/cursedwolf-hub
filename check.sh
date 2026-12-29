#!/bin/bash
# check.sh: fails if apps.json has a mistake that would stop the machine from working.
set -euo pipefail

problems=$(jq -r '
  def required: ["name", "title", "about", "icon", "run", "serve", "secrets"];
  (.[] | . as $app | required[] | select($app[.] == null) | "\($app.name // "An app") has no \(.)."),
  (.[].name | strings | select(test("^[a-z][a-z0-9-]*$") | not) | "\(.) cannot be a device name."),
  (.[].name | select(IN("hub", "apps", "tailnet", "tailscale", "data", "run", "bin", "etc", "usr", "lib", "root", "tmp", "var")) | "\(.) is a name the machine uses itself."),
  (group_by(.name)[] | select(length > 1) | "Two apps are called \(.[0].name)."),
  (group_by(.serve)[] | select(length > 1) | "\(map(.name) | join(" and ")) both serve \(.[0].serve).")
' apps.json)
if [ -n "$problems" ]; then
  echo "$problems" >&2
  exit 1
fi

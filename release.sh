#!/bin/sh
# Runs before each deploy, on a machine of its own. A failure here stops the deploy.
set -eu

for name in $(jq -r '.[] | select(.release) | .name' /hub/page/apps.json); do
  /hub/run-app.sh "$name" release
done

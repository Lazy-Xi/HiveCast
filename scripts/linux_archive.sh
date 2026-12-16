#!/usr/bin/env bash
set -euo pipefail
bundle=$1
archive=$2
folder=$(basename "$archive" .tar.gz)
[[ $folder =~ ^HiveCast-v[0-9A-Za-z._+-]+-Linux-(x64|arm64)$ ]]
test -x "$bundle/hivecast"
test -d "$bundle/data"
test -d "$bundle/lib"
# Prefix member names only. Keep relative symlink targets intact.
tar --sort=name --owner=0 --group=0 --numeric-owner \
  --transform="flags=rh;s,^\\.,$folder," -czf "$archive" -C "$bundle" .

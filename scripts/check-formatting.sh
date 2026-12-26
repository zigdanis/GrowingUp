#!/bin/sh

set -eu

if ! "$(dirname "$0")/run-swift-format.sh" lint --strict; then
  echo "error: Swift formatting check failed; run scripts/format-swift.sh" >&2
  exit 1
fi

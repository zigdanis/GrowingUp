#!/bin/sh

set -eu

exec "$(dirname "$0")/run-swift-format.sh" format --in-place

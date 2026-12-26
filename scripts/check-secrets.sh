#!/bin/sh

set -eu

patterns='(TELEGRAM_BOT_TOKEN|BEGIN ((RSA|OPENSSH|EC|DSA) )?PRIVATE KEY|https?://[^[:space:]]+:[^[:space:]@]+@|/Users/[^/[:space:]]+/)'

REPOSITORY_ROOT=$(git rev-parse --show-toplevel)
cd "$REPOSITORY_ROOT"

# git grep exits 1 for no matches; anything higher means the scan did not run.
matches=$(git grep -nIE "$patterns" -- ':!scripts/check-secrets.sh') || [ $? -eq 1 ]

if [ -n "$matches" ]; then
	printf '%s\n' "Potential secret material or machine-specific paths found in tracked files:" >&2
	printf '%s\n' "$matches" >&2
	exit 1
fi

printf '%s\n' "No known secret patterns or machine-specific paths found in tracked files."

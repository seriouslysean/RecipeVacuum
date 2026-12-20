#!/usr/bin/env bash
# The Deck copy, kept for a module's scripts/deploy-deck that still calls it: the steps are tests/deploy.sh's.
#   scripts/deploy-deck [ssh-host]
set -euo pipefail
exec bash "$(dirname "${BASH_SOURCE[0]}")/deploy.sh" deck "$@"

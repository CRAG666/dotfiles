#!/bin/bash
set -euo pipefail

mapfile -t urls < <(grep -Ev '^[[:space:]]*(#|$)' "${1:-canciones}")
tiddl download url "${urls[@]}"

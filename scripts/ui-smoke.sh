#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/Shelfline.app/Contents/MacOS/Shelfline"
OUTPUT="$ROOT/build/ui-smoke"
mkdir -p "$OUTPUT"

run_preview() {
    local name="$1"
    shift
    "$APP" --show-line "$@" --render-preview="$OUTPUT/$name.png" >"$OUTPUT/$name.log" 2>&1
    test -s "$OUTPUT/$name.png"
}

run_preview "all-cards"
run_preview "free-position" --exercise-reorder
run_preview "library" --exercise-library
run_preview "trash" --exercise-trash
run_preview "dark-cards" --preview-theme=dark
run_preview "stack" --exercise-stack
run_preview "note-edit" --exercise-note-edit
run_preview "filter" --exercise-filter
run_preview "command-palette" --exercise-command-palette
run_preview "calendar" --exercise-calendar
printf '%s\n' "$OUTPUT"

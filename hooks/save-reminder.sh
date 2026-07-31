#!/bin/sh
# Stop-hook reminder for repo-notes. Prints one user-facing line when a session
# that did real work in a tracked repo ends without a save. Never blocks the
# model and never injects context: exit 0 + systemMessage goes to the user
# only, so the reminder costs zero tokens. Every gate below must pass or the
# script exits silently.

input=$(cat)

jsonval() {
  printf '%s' "$input" | grep -o "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" \
    | head -1 | sed 's/.*:[[:space:]]*"\(.*\)"$/\1/'
}

config="$HOME/.claude/repo-notes.json"
[ -f "$config" ] || exit 0

# Opt out: "reminder": false in the config disables the hook entirely.
grep -q '"reminder"[[:space:]]*:[[:space:]]*false' "$config" && exit 0

cwd=$(jsonval cwd)
transcript=$(jsonval transcript_path)
session_id=$(jsonval session_id)
[ -d "$cwd" ] || exit 0
[ -f "$transcript" ] || exit 0

# Gate 1: current repo is tracked (a subdir for it exists under the notes root).
root=$(grep -o '"root"[[:space:]]*:[[:space:]]*"[^"]*"' "$config" \
  | head -1 | sed 's/.*"\(\/[^"]*\)".*/\1/')
[ -d "$root" ] || exit 0

url=$(git -C "$cwd" remote get-url origin 2>/dev/null)
if [ -n "$url" ]; then
  slug=$(printf '%s' "$url" | sed -e 's/\.git$//' -e 's/\/$//' \
    -e 's|.*[:/]\([^/]*\)/\([^/]*\)$|\1__\2|')
else
  slug=$(basename "$cwd")
fi
notes_dir="$root/$slug"
# Fall back to the plain directory name (covers custom-named subdirs made
# before a remote existed).
[ -d "$notes_dir" ] || notes_dir="$root/$(basename "$cwd")"
[ -d "$notes_dir" ] || exit 0

# Gate 2: the session actually changed something.
grep -qE '"name"[[:space:]]*:[[:space:]]*"(Edit|Write|NotebookEdit)"' "$transcript" || exit 0

# Gate 3: at most one reminder per session.
[ -n "$session_id" ] || session_id=$(basename "$transcript" | tr -cd 'a-zA-Z0-9-')
marker="${TMPDIR:-/tmp}/repo-notes-reminded-$session_id"
[ -f "$marker" ] && exit 0
touch "$marker"

printf '{"systemMessage":"repo-notes: unsaved session work in %s. /repo-notes save to keep it."}\n' \
  "$(basename "$notes_dir")"
exit 0

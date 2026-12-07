#!/bin/bash
# Pull timbercraft and every submodule (wood, laika and theirs).
#
# The top-level submodules (wood, laika) and their direct submodules
# (laika/laika_cpp, laika/laika_py, ..., wood/templates/*) are moved to the
# tip of ${TARGET_BRANCH}. Anything deeper (laika/laika_cpp/laika_data, ...)
# stays at the commit its parent pins, so pulling never leaves a parent with
# a modified submodule pointer it did not ask for.
#
# Usage: bash/pull.sh
set -euo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
REPO_ROOT="$( cd "${SCRIPT_DIR}/.." && pwd )"
cd "${REPO_ROOT}"

TARGET_BRANCH="main"
# Depth of submodules that track ${TARGET_BRANCH}; deeper ones stay at their pins.
TRACK_DEPTH=2

# --ignore-submodules=all: submodules ahead of their pins are the normal state
# after a pull. Real edits inside a submodule are caught per submodule below.
echo "=== Preflight ==="
if [ -n "$(git status --porcelain --ignore-submodules=all)" ]; then
  echo "Working tree is not clean. Commit or stash changes first."
  git status --short
  exit 1
fi

echo -e "\n=== timbercraft (${TARGET_BRANCH}) ==="
git fetch origin
git checkout "${TARGET_BRANCH}"
git pull --ff-only origin "${TARGET_BRANCH}"

# Init and update every submodule to its pin. A nested pin may be missing
# right after its first clone ("Unable to find current revision"): fetch
# inside the submodules and retry.
update_to_pins() {
  local attempt=1
  git submodule sync --recursive
  until git submodule update --init --recursive; do
    if [ "${attempt}" -ge 3 ]; then
      echo "Submodule update in $(pwd) still failing after ${attempt} attempts." >&2
      return 1
    fi
    echo "Submodule update failed (attempt ${attempt}); fetching in submodules and retrying..."
    git submodule foreach --recursive 'git fetch --tags origin || git fetch --tags || true'
    attempt=$((attempt + 1))
  done
}

# Remove submodule dirs left without a .git (half-finished clones).
clean_stale() {
  git submodule status | while read -r line; do
    path=$(echo "$line" | awk '{print $2}')
    if [ -d "$path" ] && [ ! -e "$path/.git" ]; then
      echo "Cleaning stale dir: $(pwd)/$path"
      rm -rf "$path"
    fi
  done
}

# pull_tips <depth>: in the current repo, move each submodule to the tip of
# ${TARGET_BRANCH}, re-sync its own submodules to the new pins, and recurse
# while depth < TRACK_DEPTH.
pull_tips() {
  local depth="$1" path name
  [ -f .gitmodules ] || return 0
  for path in $(git config --file .gitmodules --get-regexp '\.path$' | awk '{print $2}'); do
    [ -e "$path/.git" ] || continue
    name="${PWD#"${REPO_ROOT}"}/$path"; name="${name#/}"
    echo -e "\n=== ${name} (${TARGET_BRANCH}) ==="
    (
      cd "$path"
      if [ -n "$(git status --porcelain --ignore-submodules=all)" ]; then
        echo "Submodule dirty: ${name}"
        git status --short
        exit 1
      fi
      git fetch origin
      git checkout "${TARGET_BRANCH}"
      git pull --ff-only origin "${TARGET_BRANCH}"
      clean_stale
      update_to_pins
      if [ "${depth}" -lt "${TRACK_DEPTH}" ]; then
        pull_tips $((depth + 1))
      fi
    )
  done
}

echo -e "\n=== Clean stale submodule dirs ==="
clean_stale

echo -e "\n=== Init submodules (pins) ==="
update_to_pins

pull_tips 1

echo -e "\n=== Final submodule status ==="
git submodule status --recursive

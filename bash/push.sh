#!/bin/bash
# Commit and push timbercraft and every submodule that has changes.
#
# Walks the submodule tree depth-first (laika/laika_cpp/laika_data before
# laika/laika_cpp before laika before timbercraft), so each parent commits
# the new pointers of the children pushed just before it. Repos without
# changes are left alone.
#
# Usage: bash/push.sh "commit message"
set -uo pipefail

m="${1:-}"
if [ -z "$m" ]; then
  echo "Usage: bash/push.sh \"commit message\""
  exit 1
fi

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
REPO_ROOT="$( cd "${SCRIPT_DIR}/.." && pwd )"
cd "${REPO_ROOT}"

TARGET_BRANCH="main"
# Every commit is authored by the repo owner only.
GIT_ID=(-c "user.name=Petras Vestartas" -c "user.email=petrasvestartas@gmail.com")
FAILED=""

check_large_files() {
  local large
  large=$(git diff --cached --name-only | while read -r f; do
    if [ -f "$f" ]; then
      sz=$(stat --format="%s" "$f" 2>/dev/null || stat -f "%z" "$f" 2>/dev/null)
      [ -n "$sz" ] && [ "$sz" -gt 100000000 ] 2>/dev/null && echo "$f"
    fi
  done)
  if [ -n "$large" ]; then
    echo "ERROR: files over 100 MB (GitHub limit):"
    echo "$large"
    return 1
  fi
  return 0
}

# push_repo <name>: commit and push the repo in the current directory.
push_repo() {
  local name="$1" branch
  echo -e "\n=== ${name} ==="

  branch=$(git symbolic-ref --quiet --short HEAD || true)
  if [ -n "$branch" ] && [ "$branch" != "${TARGET_BRANCH}" ]; then
    # On another branch on purpose: push that branch, do not touch main.
    echo "On branch ${branch} (not ${TARGET_BRANCH})."
  fi
  local target="${branch:-${TARGET_BRANCH}}"

  git fetch origin "${target}" 2>/dev/null

  local committed=""
  if [ -n "$(git status --porcelain)" ]; then
    git add -A
    # Record a submodule's new commit only if it is on the submodule's
    # origin/${target}: a submodule checked out on a feature branch (or one
    # whose push failed) must not move the pin on ${target}.
    if [ -f .gitmodules ]; then
      local sub
      for sub in $(git config --file .gitmodules --get-regexp '\.path$' | awk '{print $2}'); do
        [ -e "$sub/.git" ] || continue
        git diff --cached --quiet -- "$sub" && continue
        if ! git -C "$sub" merge-base --is-ancestor HEAD "origin/${target}" 2>/dev/null; then
          git reset -q -- "$sub"
          echo "NOTE: ${sub} is at $(git -C "$sub" rev-parse --short HEAD) [$(git -C "$sub" symbolic-ref --quiet --short HEAD || echo detached)], not on its origin/${target}: pin left unchanged."
        fi
      done
    fi
    if [ -z "$(git diff --cached --name-only)" ]; then
      echo "No changes to commit."
    elif ! check_large_files; then
      git reset -q
      echo "SKIPPED: ${name} has large files"
      FAILED="$FAILED ${name}(large-files)"
      return
    else
      git "${GIT_ID[@]}" commit -q -m "$m" && committed=1 && echo "Committed."
    fi
  fi

  # A clean detached checkout sits at the commit its parent pins: leave it.
  if [ -z "$branch" ] && [ -z "$committed" ]; then
    echo "At pin $(git rev-parse --short HEAD), no changes."
    return
  fi

  # Nothing of ours to push?
  if git rev-parse -q --verify "origin/${target}" >/dev/null \
     && [ "$(git rev-list --count "origin/${target}..HEAD")" -eq 0 ]; then
    echo "Up to date."
    return
  fi

  # Rebase onto the remote; resolve pyproject.toml conflicts from CI version
  # bumps by taking the remote's version.
  if git rev-parse -q --verify "origin/${target}" >/dev/null \
     && ! git "${GIT_ID[@]}" rebase "origin/${target}" >/dev/null 2>&1; then
    if git diff --name-only --diff-filter=U | grep -qx "pyproject.toml"; then
      git checkout --theirs pyproject.toml && git add pyproject.toml
      if ! GIT_EDITOR=true git "${GIT_ID[@]}" rebase --continue >/dev/null 2>&1; then
        git rebase --abort
        echo "FAILED: ${name} rebase onto origin/${target}"
        FAILED="$FAILED ${name}(rebase)"
        return
      fi
    else
      git rebase --abort
      echo "FAILED: ${name} rebase onto origin/${target} (conflicts)"
      FAILED="$FAILED ${name}(rebase)"
      return
    fi
  fi

  if git push -u origin "HEAD:refs/heads/${target}"; then
    # A detached checkout (a submodule at its pin) gets its branch back, if
    # that loses nothing: the local branch must be contained in HEAD.
    if [ -z "$branch" ]; then
      if ! git rev-parse -q --verify "refs/heads/${target}" >/dev/null \
         || git merge-base --is-ancestor "refs/heads/${target}" HEAD; then
        git checkout -q -B "${target}" HEAD
        git branch -q -u "origin/${target}" 2>/dev/null || true
      fi
    fi
  else
    echo "FAILED: ${name} push"
    FAILED="$FAILED ${name}"
  fi
}

# walk <name>: push every submodule of the current repo (deepest first), then
# the repo itself.
walk() {
  local name="$1" path
  if [ -f .gitmodules ]; then
    for path in $(git config --file .gitmodules --get-regexp '\.path$' | awk '{print $2}'); do
      [ -e "$path/.git" ] || continue
      pushd "$path" >/dev/null
      walk "${name:+${name}/}${path}"
      popd >/dev/null
    done
  fi
  push_repo "${name:-timbercraft}"
}

walk ""

echo -e "\n=== Verify ==="
git submodule foreach --quiet --recursive '
  b=$(git symbolic-ref --quiet --short HEAD || echo "detached")
  echo "$displaypath: local=$(git rev-parse --short HEAD) [$b] remote=$(git ls-remote origin main 2>/dev/null | cut -c1-7)"
'
echo "timbercraft: local=$(git rev-parse --short HEAD) remote=$(git ls-remote origin main 2>/dev/null | cut -c1-7)"

if [ -n "$FAILED" ]; then
  echo -e "\nFAILED:$FAILED"
  exit 1
fi
echo -e "\nALL OK"

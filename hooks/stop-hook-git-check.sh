#!/bin/bash
set -euo pipefail

# Recursion prevention via environment variable
if [[ "${STOP_HOOK_ACTIVE:-}" == "true" ]]; then
  exit 0
fi
export STOP_HOOK_ACTIVE=true

# Consume stdin (hook provides JSON input)
input=$(timeout 1 cat 2>/dev/null || echo '{}')

# Check if we're in a git repository - bail if not
if ! git rev-parse --git-dir >/dev/null 2>&1; then
  exit 0
fi

no_pr_reminder="Do not create a pull request unless the user has explicitly asked for one."

# Check for uncommitted changes (both staged and unstaged)
if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "There are uncommitted changes in the repository. Please commit and push these changes to the remote branch. $no_pr_reminder" >&2
  exit 2
fi

# Check for untracked files that might be important
untracked_files=$(git ls-files --others --exclude-standard)
if [[ -n "$untracked_files" ]]; then
  echo "There are untracked files in the repository. Please commit and push these changes to the remote branch. $no_pr_reminder" >&2
  exit 2
fi

current_branch=$(git branch --show-current)
if [[ -n "$current_branch" ]]; then
  if git rev-parse "origin/$current_branch" >/dev/null 2>&1; then
    # Branch exists on remote - compare against it
    unpushed=$(git rev-list "origin/$current_branch..HEAD" --count 2>/dev/null) || unpushed=0
    if [[ "$unpushed" -gt 0 ]]; then
      echo "There are $unpushed unpushed commit(s) on branch '$current_branch'. Please push these changes to the remote repository. $no_pr_reminder" >&2
      exit 2
    fi
  else
    # Branch doesn't exist on remote - find default branch
    default_branch=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@') || default_branch=""
    if [[ -z "$default_branch" ]]; then
      # Fallback: try common default branch names
      for branch in main master; do
        if git rev-parse "origin/$branch" >/dev/null 2>&1; then
          default_branch="$branch"
          break
        fi
      done
    fi

    if [[ -n "$default_branch" ]]; then
      unpushed=$(git rev-list "origin/$default_branch..HEAD" --count 2>/dev/null) || unpushed=0
    else
      # Cannot determine default branch; assume commits need pushing
      unpushed=$(git rev-list HEAD --count 2>/dev/null) || unpushed=0
    fi

    if [[ "$unpushed" -gt 0 ]]; then
      echo "Branch '$current_branch' has $unpushed unpushed commit(s) and no remote branch. Please push these changes to the remote repository. $no_pr_reminder" >&2
      exit 2
    fi
  fi
fi

exit 0

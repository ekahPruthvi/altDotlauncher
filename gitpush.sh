#!/usr/bin/env bash
set -euo pipefail

CARGO_FILE="Cargo.toml"

if [[ ! -f "$CARGO_FILE" ]]; then
  echo "Error: $CARGO_FILE not found in current directory." >&2
  exit 1
fi

extract_version() {
  # Extract top-level package version from Cargo.toml input stream
  awk '
    /^\[/ { section = $0; next }
    (section == "" || section == "[package]") && $1 == "version" {
      gsub(/^[[:space:]]*version[[:space:]]*=[[:space:]]*"|"[[:space:]]*(#.*)?$/, "", $0)
      print $0
      exit
    }
  '
}

NEW_VERSION="$(extract_version <"$CARGO_FILE")"

if [[ -z "$NEW_VERSION" ]]; then
  echo "Error: Could not read package version from $CARGO_FILE." >&2
  exit 1
fi

# Determine upstream ref to compare against (fallback to origin/<current_branch> or HEAD)
UPSTREAM_REF="$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)"
if [[ -z "$UPSTREAM_REF" ]]; then
  BRANCH="$(git rev-parse --abbrev-ref HEAD)"
  if git rev-parse --verify "origin/$BRANCH" >/dev/null 2>&1; then
    UPSTREAM_REF="origin/$BRANCH"
  else
    UPSTREAM_REF="HEAD"
  fi
fi

if git cat-file -e "${UPSTREAM_REF}:${CARGO_FILE}" 2>/dev/null; then
  OLD_VERSION="$(git show "${UPSTREAM_REF}:${CARGO_FILE}" | extract_version)"
else
  OLD_VERSION=""
fi

if [[ "$NEW_VERSION" == "$OLD_VERSION" ]]; then
  echo "Cargo.toml version has NOT changed from $UPSTREAM_REF (still \"$NEW_VERSION\")."
  read -r -p "Do you still want to run git add, commit, and push? [y/N] " REPLY
  case "$REPLY" in
  [yY] | [yY][eE][sS]) ;;
  *)
    echo "Aborted."
    exit 0
    ;;
  esac
else
  echo "Version changed: ${OLD_VERSION:-<none>} -> $NEW_VERSION"
fi

# Stage, commit, and push branch changes
git add .
git commit
git push

# Confirm before tagging and pushing tags
TAG_NAME="v${NEW_VERSION}"
read -r -p "Push tag $TAG_NAME to add a new release? [y/N] " TAG_REPLY
case "$TAG_REPLY" in
[yY] | [yY][eE][sS])
  git tag "$TAG_NAME"
  git push --tags
  echo "Pushed and tagged $TAG_NAME."
  ;;
*)
  echo "Branch pushed. Skipped tagging $TAG_NAME."
  ;;
esac

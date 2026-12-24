#!/usr/bin/env bash
#
# Release a new version of pdf_extractor.
#
#   scripts/release.sh <major|minor|patch|X.Y.Z>
#
# Checks the Hex login, CI, tests, docs and package first. Then bumps the version
# in mix.exs and README.md, moves the [Unreleased] changelog entries under the
# new version, commits, tags, pushes (which triggers the GitHub release workflow)
# and publishes to Hex.
#
# Needs the gh tool, logged in to GitHub, and a login to Hex.

set -euo pipefail

cd "$(dirname "$0")/.."

REPO_URL="https://github.com/nelsonmestevao/pdf_extractor"
MAIN_BRANCH="main"

die() {
  echo "error: $*" >&2
  exit 1
}

confirm() {
  read -r -p "$1 [y/N] " answer
  [[ "$answer" =~ ^[Yy]$ ]]
}

# How far the release got. Decides what to clean up or explain on exit.
stage="checks"
package_dir=""

on_exit() {
  local status=$?
  trap '' INT TERM # another Ctrl-C must not stop the cleanup
  [[ -z "$package_dir" ]] || rm -rf "$package_dir"
  [[ "$status" -ne 0 ]] || return 0

  case "$stage" in
    bump)
      git checkout --quiet HEAD -- mix.exs README.md CHANGELOG.md
      echo "error: v$new was not released, changes reverted" >&2
      ;;
    push)
      cat >&2 <<EOF
error: v$new is committed here but the push did not finish. To finish the release:
  git tag -a v$new -m "Version $new"   # only if the tag is missing
  git push --atomic origin $MAIN_BRANCH v$new
  mix hex.publish
If $MAIN_BRANCH moved on GitHub, undo the release, then pull and run this script again:
  git tag -d v$new && git reset --keep HEAD~1
EOF
      ;;
    publish)
      cat >&2 <<EOF
error: v$new is tagged and pushed, but mix hex.publish did not finish.
Do not run this script again for v$new. To finish the release:
  git checkout v$new
  mix hex.publish
  git checkout $MAIN_BRANCH
EOF
      ;;
  esac
}
trap on_exit EXIT
# mix exits with 0 after Ctrl-C, so without these the script would carry on.
trap 'exit 130' INT
trap 'exit 143' TERM

[[ $# -eq 1 ]] || die "usage: $0 <major|minor|patch|X.Y.Z>"

current=$(sed -n 's/^  @version "\(.*\)"$/\1/p' mix.exs)
[[ -n "$current" ]] || die "could not find @version in mix.exs"

IFS=. read -r major minor patch <<<"$current"
case "$1" in
  major) new="$((major + 1)).0.0" ;;
  minor) new="$major.$((minor + 1)).0" ;;
  patch) new="$major.$minor.$((patch + 1))" ;;
  *) new="$1" ;;
esac

[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid version: $new"
[[ "$new" != "$current" ]] || die "version $new is already the current version"

# Preconditions

check_tree() {
  [[ "$(git branch --show-current)" == "$MAIN_BRANCH" ]] || die "not on $MAIN_BRANCH"
  [[ -z "$(git status --porcelain)" ]] || die "working tree is not clean"

  git fetch --quiet --tags origin "$MAIN_BRANCH"
  [[ "$(git rev-parse HEAD)" == "$(git rev-parse "origin/$MAIN_BRANCH")" ]] ||
    die "$MAIN_BRANCH is not in sync with origin/$MAIN_BRANCH"
}

check_tree
head=$(git rev-parse HEAD)

git rev-parse --quiet --verify "refs/tags/v$new" >/dev/null && die "tag v$new already exists"

unreleased=$(awk '/^## \[Unreleased\]/ { found = 1; next } found && /^## \[/ { exit } found && NF' CHANGELOG.md)
[[ -n "$unreleased" ]] || die "no entries under [Unreleased] in CHANGELOG.md"

echo "==> Releasing $current -> $new"
echo
echo "$unreleased"
echo

# Checks

echo "==> Checking the Hex login"
# Hex exits with 0 even when nobody is logged in, so read its output too.
hex_user=$(mix hex.user whoami </dev/null 2>&1) && [[ "$hex_user" != *"Failed to auth"* ]] ||
  die "not logged in to Hex, run: mix hex.user auth"

echo "==> Waiting for CI"
ci_run=$(gh run list --workflow ci.yml --branch "$MAIN_BRANCH" --event push --commit "$head" \
  --limit 1 --json databaseId --jq '.[0].databaseId')
[[ -n "$ci_run" ]] || die "no CI run found for $head"
gh run watch "$ci_run" --compact --exit-status || die "CI failed for $head, see: gh run view $ci_run"

echo "==> Running checks"
mix format --check-formatted
mix test --warnings-as-errors
mix docs --warnings-as-errors
package_dir=$(mktemp -d)
mix hex.build --unpack -o "$package_dir"

# The checks take minutes. Make sure they ran on what is about to be released.
check_tree
[[ "$(git rev-parse HEAD)" == "$head" ]] || die "HEAD changed during the checks"

# Bump version

echo "==> Bumping version"
today=$(date +%Y-%m-%d)
stage="bump"

perl -pi -e "s/^  \@version \"\Q$current\E\"$/  \@version \"$new\"/" mix.exs
perl -pi -e "s/\{:pdf_extractor, \"~> \Q$current\E\"\}/{:pdf_extractor, \"~> $new\"}/" README.md
perl -pi -e "
  s/^## \[Unreleased\]\n/## [Unreleased]\n\n## [$new] - $today\n/;
  s{^\[Unreleased\]: .*\n}{[Unreleased]: $REPO_URL/compare/v$new...HEAD\n[$new]: $REPO_URL/compare/v$current...v$new\n};
" CHANGELOG.md

mix test test/readme_test.exs

git --no-pager diff

confirm "Commit, tag, push and publish v$new?" || die "aborted"

# Release

git commit --quiet -am "Release $new"
stage="push"
git tag -a "v$new" -m "Version $new"
git push --atomic origin "$MAIN_BRANCH" "v$new"

stage="publish"
# --yes: the question above already asked. Hex exits with 0 on a "no" to its own.
mix hex.publish --yes
stage="done"

echo "==> Released v$new"
# Hex exits with 0 even when only the docs upload failed.
echo "If the docs upload failed, run: mix hex.publish docs"

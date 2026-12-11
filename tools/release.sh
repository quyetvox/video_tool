#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# release.sh — push current branch and create an auto-incremented release tag
#              which triggers .github/workflows/build_windows.yml.
#
# Usage:
#   tools/release.sh                    # bump patch  (v1.0.36 -> v1.0.37)
#   tools/release.sh --part minor       # bump minor  (v1.0.36 -> v1.1.0)
#   tools/release.sh --part major       # bump major  (v1.0.36 -> v2.0.0)
#   tools/release.sh --target win       # tag win-v* (Windows-only build)
#   tools/release.sh --target mac       # tag mac-v* (macOS-only build)
#   tools/release.sh --target core      # tag core-v* (engine patch only)
#   tools/release.sh --target patch     # tag patch-v* (engine patch)
#   tools/release.sh --dry-run          # print the plan, change nothing
#   tools/release.sh --no-push          # create the tag locally only
#   tools/release.sh --allow-dirty      # allow uncommitted tracked changes
#
# The workflow publishes a GitHub Release from tags matching v*, core-v*,
# patch-v*, win-v* or mac-v*.
# ---------------------------------------------------------------------------
set -euo pipefail

REMOTE="origin"
PREFIX="v"
PART="patch"
DRY_RUN=0
ASSUME_YES=0
ALLOW_DIRTY=0
NO_PUSH=0

die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
info() { printf '\033[36m%s\033[0m\n' "$*"; }

usage() {
  awk 'f && /^# -{20,}/{exit} /^# Usage:/{f=1} f{sub(/^# ?/,""); print}' "$0"
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--part)
      PART="${2:-}"; shift 2 ;;
    -t|--target)
      case "${2:-}" in
        all)   PREFIX="v" ;;
        win)   PREFIX="win-v" ;;
        mac)   PREFIX="mac-v" ;;
        core)  PREFIX="core-v" ;;
        patch) PREFIX="patch-v" ;;
        *) die "invalid --target '${2:-}' (use all|win|mac|core|patch)" ;;
      esac
      shift 2 ;;
    -r|--remote)
      REMOTE="${2:-}"; shift 2 ;;
    -y|--yes)
      ASSUME_YES=1; shift ;;
    -n|--dry-run)
      DRY_RUN=1; shift ;;
    -d|--allow-dirty)
      ALLOW_DIRTY=1; shift ;;
    --no-push)
      NO_PUSH=1; shift ;;
    -h|--help)
      usage ;;
    *)
      die "unknown argument '$1' (try --help)" ;;
  esac
done

case "$PART" in
  patch|minor|major) ;;
  *) die "invalid --part '$PART' (use patch|minor|major)" ;;
esac

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repository"

branch="$(git symbolic-ref --quiet --short HEAD)" || die "HEAD is detached; checkout a branch first"

if [[ $ALLOW_DIRTY -eq 0 && -n "$(git status --porcelain --untracked-files=no)" ]]; then
  die "working tree has uncommitted changes; commit/stash them or pass --allow-dirty"
fi

latest="$(git tag --list "${PREFIX}[0-9]*" --sort=-v:refname | head -n 1)"
base_prefix="$PREFIX"
if [[ -z "$latest" && "$PREFIX" != "v" ]]; then
  latest="$(git tag --list 'v[0-9]*' --sort=-v:refname | head -n 1)"
  base_prefix="v"
  [[ -n "$latest" ]] && info "No '${PREFIX}' tags found; basing version on $latest"
fi

if [[ -z "$latest" ]]; then
  major=1; minor=0; patch=0
  info "No release tags found; starting at 1.0.0"
else
  base="${latest#"$base_prefix"}"
  IFS='.' read -r major minor patch <<< "$base"
  [[ "$major" =~ ^[0-9]+$ ]] || die "cannot parse version from tag '$latest'"
  [[ "$minor" =~ ^[0-9]+$ ]] || die "cannot parse version from tag '$latest'"
  [[ "$patch" =~ ^[0-9]+$ ]] || die "cannot parse version from tag '$latest'"
  info "Latest tag: $latest"
fi

case "$PART" in
  major) major=$((major + 1)); minor=0; patch=0 ;;
  minor) minor=$((minor + 1)); patch=0 ;;
  patch) patch=$((patch + 1)) ;;
esac

new_tag="${PREFIX}${major}.${minor}.${patch}"

git rev-parse -q --verify "refs/tags/$new_tag" >/dev/null && \
  die "tag '$new_tag' already exists locally"

if [[ $NO_PUSH -eq 0 ]]; then
  if git ls-remote --exit-code --tags "$REMOTE" "refs/tags/$new_tag" >/dev/null 2>&1; then
    die "tag '$new_tag' already exists on '$REMOTE'"
  else
    rc=$?
    [[ $rc -eq 2 ]] || die "cannot query remote '$REMOTE' (git ls-remote exit $rc)"
  fi
fi

info "Plan:"
info "  branch : $branch ($(git rev-parse --short HEAD))"
info "  tag    : $new_tag"
info "  remote : $REMOTE"
[[ $DRY_RUN -eq 1 ]] && info "  mode   : dry run (no changes)"

if [[ $DRY_RUN -eq 1 ]]; then
  exit 0
fi

if [[ $ASSUME_YES -eq 0 ]]; then
  read -r -p "Create tag '$new_tag' and push to $REMOTE? [y/N] " answer
  [[ "$answer" =~ ^[Yy]$ ]] || { info "Aborted."; exit 1; }
fi

git tag -a "$new_tag" -m "release: $new_tag"
info "Created tag $new_tag"

if [[ $NO_PUSH -eq 1 ]]; then
  info "Skipping push (--no-push). Push later with:"
  info "  git push $REMOTE HEAD:refs/heads/$branch && git push $REMOTE $new_tag"
  exit 0
fi

git push "$REMOTE" "HEAD:refs/heads/$branch"
git push "$REMOTE" "refs/tags/$new_tag"
info "Pushed $branch and $new_tag to $REMOTE"

url="$(git remote get-url "$REMOTE" 2>/dev/null || true)"
if [[ "$url" =~ github\.com[:/]([^/]+)/([^/.]+) ]]; then
  info "CI: https://github.com/${BASH_REMATCH[1]}/${BASH_REMATCH[2]}/actions"
fi

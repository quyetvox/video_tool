#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# install-hooks.sh — point this clone at the tracked .githooks directory.
#
# Usage:
#   tools/install-hooks.sh             # enable .githooks for this clone
#   tools/install-hooks.sh --uninstall # restore git's default hooks path
#   tools/install-hooks.sh --dry-run   # show what would change
#
# Git does not clone hooks, so every clone must run this once. Setting
# core.hooksPath is local config and can be reverted with --uninstall.
# ---------------------------------------------------------------------------
set -euo pipefail

DRY_RUN=0
UNINSTALL=0

die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
info() { printf '\033[36m%s\033[0m\n' "$*"; }

usage() {
  awk 'f && /^# -{20,}/{exit} /^# Usage:/{f=1} f{sub(/^# ?/,""); print}' "$0"
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --uninstall) UNINSTALL=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage ;;
    *) die "unknown argument '$1' (try --help)" ;;
  esac
done

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repository"

repo_root="$(git rev-parse --show-toplevel)"
hooks_dir="$repo_root/.githooks"

if [[ $UNINSTALL -eq 1 ]]; then
  if [[ $DRY_RUN -eq 1 ]]; then
    info "Would unset core.hooksPath (currently: $(git config --get core.hooksPath || echo '<default>'))"
    exit 0
  fi
  git config --unset core.hooksPath 2>/dev/null || true
  info "Unset core.hooksPath; git uses .git/hooks again"
  exit 0
fi

[[ -d "$hooks_dir" ]] || die "missing $hooks_dir (run from a full checkout)"

if [[ $DRY_RUN -eq 1 ]]; then
  info "Would set core.hooksPath=.githooks and mark hooks executable:"
  find "$hooks_dir" -maxdepth 1 -type f -print | sed 's|^|  |'
  exit 0
fi

chmod +x "$hooks_dir"/*
git config core.hooksPath .githooks

info "Enabled tracked hooks from .githooks:"
find "$hooks_dir" -maxdepth 1 -type f -print | sed 's|^|  |'
info "Disable later with: tools/install-hooks.sh --uninstall"

#!/usr/bin/env zsh
# Cleanly stop and remove the macOS global-shortcut LaunchAgent & znav-finder binary.
# SPDX-License-Identifier: MIT

emulate -L zsh
set -euo pipefail

LABEL="io.github.dstadulis.zsh-znav.finder"
bin_dir="${XDG_BIN_HOME:-$HOME/.local/bin}"
agents_dir="$HOME/Library/LaunchAgents"
no_unload=0
dry_run=0

usage() {
  cat <<'EOF'
Usage: ./macos/uninstall-macos-shortcut.sh [options]

Stops the znav-finder LaunchAgent and removes its plist and binary.

Options:
  --bin-dir <dir>   Binary install directory (default: ~/.local/bin)
  --no-unload       Remove plist and binary without calling launchctl bootout
  --dry-run         Preview actions without modifying the filesystem
  -h, --help        Show this help
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --bin-dir)
      shift
      (( $# > 0 )) || { print -u2 -r -- "Error: --bin-dir requires a directory"; exit 1; }
      bin_dir="$1"
      ;;
    --bin-dir=*)
      bin_dir="${1#--bin-dir=}"
      [[ -n "$bin_dir" ]] || { print -u2 -r -- "Error: --bin-dir requires a directory"; exit 1; }
      ;;
    --no-unload)
      no_unload=1
      ;;
    --dry-run)
      dry_run=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      print -u2 -r -- "Error: unknown option: $1"
      usage >&2
      exit 1
      ;;
  esac
  shift
done

bin_path="$bin_dir/znav-finder"
plist_path="$agents_dir/${LABEL}.plist"

if (( dry_run )); then
  print -r -- "[dry-run] launchctl bootout gui/$(command id -u)/${LABEL}"
  [[ -e "$plist_path" || -L "$plist_path" ]] && print -r -- "[dry-run] rm -f $plist_path"
  [[ -e "$bin_path" || -L "$bin_path" ]] && print -r -- "[dry-run] rm -f $bin_path"
  exit 0
fi

if (( ! no_unload )) && [[ ${OSTYPE:-} == darwin* ]]; then
  uid_num="$(command id -u)"
  /bin/launchctl bootout "gui/${uid_num}/${LABEL}" 2>/dev/null || true
fi

if [[ -f "$plist_path" || -L "$plist_path" ]]; then
  command rm -f -- "$plist_path"
  print -r -- "==> Removed $plist_path"
fi

if [[ -f "$bin_path" || -L "$bin_path" ]]; then
  command rm -f -- "$bin_path"
  print -r -- "==> Removed $bin_path"
fi

print -r -- "==> znav-finder macOS global shortcut uninstalled."

#!/usr/bin/env zsh
# Build, install, and load the native macOS global-shortcut HUD (znav-finder).
# SPDX-License-Identifier: MIT

emulate -L zsh
set -euo pipefail

if [[ ${OSTYPE:-} != darwin* ]]; then
  print -u2 -r -- "Error: znav-finder is macOS-only (detected OSTYPE=${OSTYPE:-unknown})."
  exit 1
fi

SCRIPT_DIR="${0:A:h}"
REPO_DIR="${SCRIPT_DIR:h}"
SRC_FILE="$SCRIPT_DIR/znav-finder.swift"
LABEL="io.github.dstadulis.zsh-znav.finder"

hotkey="${ZNAV_FINDER_HOTKEY:-opt+cmd+g}"
bin_dir="${XDG_BIN_HOME:-$HOME/.local/bin}"
agents_dir="$HOME/Library/LaunchAgents"
no_load=0
dry_run=0

usage() {
  cat <<'EOF'
Usage: ./macos/install-macos-shortcut.sh [options]

Compiles macos/znav-finder.swift (Carbon + AppKit, zero Accessibility permissions),
installs the binary, and registers a per-user macOS LaunchAgent so pressing the
global hotkey from ANY app resolves a directory via zsh-znav and opens Finder there.

Options:
  --hotkey <spec>   Global hotkey (default: opt+cmd+g; e.g. opt+space, ctrl+opt+space)
  --bin-dir <dir>   Binary install directory (default: ~/.local/bin)
  --no-load         Build binary & write LaunchAgent plist without calling launchctl
  --dry-run         Preview actions without modifying the filesystem
  -h, --help        Show this help
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --hotkey)
      shift
      (( $# > 0 )) || { print -u2 -r -- "Error: --hotkey requires a value"; exit 1; }
      hotkey="$1"
      ;;
    --hotkey=*)
      hotkey="${1#--hotkey=}"
      [[ -n "$hotkey" ]] || { print -u2 -r -- "Error: --hotkey requires a value"; exit 1; }
      ;;
    --bin-dir)
      shift
      (( $# > 0 )) || { print -u2 -r -- "Error: --bin-dir requires a directory"; exit 1; }
      bin_dir="$1"
      ;;
    --bin-dir=*)
      bin_dir="${1#--bin-dir=}"
      [[ -n "$bin_dir" ]] || { print -u2 -r -- "Error: --bin-dir requires a directory"; exit 1; }
      ;;
    --no-load)
      no_load=1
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

xml_escape() {
  local s="$1"
  s="${s//&/&amp;}"
  s="${s//</&lt;}"
  s="${s//>/&gt;}"
  s="${s//\"/&quot;}"
  s="${s//\'/&apos;}"
  print -r -- "$s"
}

if ! command -v swiftc >/dev/null 2>&1; then
  print -u2 -r -- "Error: swiftc not found. Install Xcode Command Line Tools: xcode-select --install"
  exit 1
fi

bin_path="$bin_dir/znav-finder"
plist_path="$agents_dir/${LABEL}.plist"
plugin_path="$REPO_DIR/znav.plugin.zsh"
zsh_bin="${ZNAV_ZSH:-}"
if [[ -z "$zsh_bin" || ! -x "$zsh_bin" || -d "$zsh_bin" ]]; then
  zsh_bin="$(command -v zsh 2>/dev/null || print -r -- /bin/zsh)"
fi

if (( dry_run )); then
  print -r -- "[dry-run] swiftc -O -framework AppKit -framework Carbon $SRC_FILE -o $bin_path"
  print -r -- "[dry-run] write LaunchAgent plist $plist_path (hotkey=$hotkey, plugin=$plugin_path)"
  if (( ! no_load )); then
    print -r -- "[dry-run] launchctl bootout/bootstrap gui/$(id -u) $plist_path"
  fi
  exit 0
fi

command mkdir -p -- "$bin_dir" "$agents_dir"

tmp_bin="$(command mktemp "$bin_dir/.znav-finder.XXXXXX")"
tmp_plist="$(command mktemp "$agents_dir/.${LABEL}.plist.XXXXXX")"
tmp_modcache="$(command mktemp -d "${TMPDIR:-/tmp}/znav-swift-modcache.XXXXXX")"
cleanup_tmp() {
  command rm -f -- "$tmp_bin" "$tmp_plist" 2>/dev/null || true
  [[ -n "${tmp_modcache:-}" && -d "$tmp_modcache" ]] && command rm -rf -- "$tmp_modcache" 2>/dev/null || true
}
trap cleanup_tmp EXIT

print -r -- "==> Compiling $SRC_FILE -> $bin_path"
command swiftc -O -module-cache-path "$tmp_modcache" -framework AppKit -framework Carbon -o "$tmp_bin" "$SRC_FILE"
if [[ ! -s "$tmp_bin" ]]; then
  print -u2 -r -- "Error: compiled binary is empty: $tmp_bin"
  exit 1
fi
command chmod -- 755 "$tmp_bin"
command mv -f -- "$tmp_bin" "$bin_path"

# Validate the requested hotkey spec before registering the LaunchAgent
hotkey_glyph="$("$bin_path" --hotkey "$hotkey" --check-hotkey)"
if [[ -z "$hotkey_glyph" ]]; then
  print -u2 -r -- "Error: znav-finder failed hotkey validation for '$hotkey'"
  exit 1
fi

esc_label="$(xml_escape "$LABEL")"
esc_bin="$(xml_escape "$bin_path")"
esc_hotkey="$(xml_escape "$hotkey")"
esc_plugin="$(xml_escape "$plugin_path")"
esc_zsh="$(xml_escape "$zsh_bin")"
esc_home="$(xml_escape "$HOME")"

cat > "$tmp_plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${esc_label}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${esc_bin}</string>
    <string>--hotkey</string>
    <string>${esc_hotkey}</string>
    <string>--plugin</string>
    <string>${esc_plugin}</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>HOME</key>
    <string>${esc_home}</string>
    <key>ZNAV_ZSH</key>
    <string>${esc_zsh}</string>
    <key>LANG</key>
    <string>en_US.UTF-8</string>
  </dict>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>ProcessType</key>
  <string>Interactive</string>
</dict>
</plist>
EOF

/usr/bin/plutil -lint "$tmp_plist" >/dev/null
command chmod -- 644 "$tmp_plist"
command mv -f -- "$tmp_plist" "$plist_path"
print -r -- "==> Installed LaunchAgent $plist_path (hotkey: $hotkey_glyph [$hotkey])"

if (( ! no_load )); then
  uid_num="$(command id -u)"
  /bin/launchctl bootout "gui/${uid_num}/${LABEL}" 2>/dev/null || true
  /bin/launchctl bootstrap "gui/${uid_num}" "$plist_path"
  /bin/launchctl kickstart -k "gui/${uid_num}/${LABEL}" 2>/dev/null || true
  print -r -- "==> Loaded & started LaunchAgent ${LABEL} (global hotkey: ${hotkey_glyph})"
else
  print -r -- "==> Skipped launchctl load (--no-load). Start manually with:"
  print -r -- "    launchctl bootstrap gui/$(command id -u) $plist_path"
fi

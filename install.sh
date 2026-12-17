#!/usr/bin/env bash
# Vice Vitals: install, update or remove the widget on an Omarchy bar.
#
#   curl -fsSL https://raw.githubusercontent.com/AayushManShrestha/omarchy-vice-vitals/main/install.sh | bash
#
# Run it again to update. Options go after `bash -s --` when piped:
#   --blur       add the Hyprland blur rule for Liquid Glass without asking
#   --no-blur    leave the Hyprland config alone
#   --uninstall  remove the widget, its saved choices and the blur rule
#
# Everything sits in main(), called on the last line, so a download cut off
# halfway runs nothing.

set -euo pipefail

REPO_URL="${VICE_VITALS_REPO:-https://github.com/AayushManShrestha/omarchy-vice-vitals.git}"
ID="aayush.vice-vitals"
PLUGINS_DIR="$HOME/.config/omarchy/plugins"
TARGET="$PLUGINS_DIR/$ID"
PREFS="$HOME/.local/state/omarchy/$ID.json"
HYPR_LOOK="$HOME/.config/hypr/looknfeel.lua"
MARK_BEGIN="-- >>> vice-vitals: blur behind the bar's popups (Liquid Glass)"
MARK_END="-- <<< vice-vitals"

if [[ -t 1 ]]; then
  BOLD=$'\e[1m' DIM=$'\e[2m' PINK=$'\e[38;5;205m' RED=$'\e[31m' RESET=$'\e[0m'
else
  BOLD="" DIM="" PINK="" RED="" RESET=""
fi

say() { printf '%s==>%s %s\n' "$PINK" "$RESET" "$*"; }
note() { printf '    %s%s%s\n' "$DIM" "$*" "$RESET"; }
die() {
  printf '%serror:%s %s\n' "$RED" "$RESET" "$*" >&2
  exit 1
}

usage() {
  cat <<'USAGE'
Vice Vitals installer for Omarchy.

  curl -fsSL https://raw.githubusercontent.com/AayushManShrestha/omarchy-vice-vitals/main/install.sh | bash

Run it again to update. Options (after `bash -s --` when piped):
  --blur       add the Hyprland blur rule for Liquid Glass without asking
  --no-blur    leave the Hyprland config alone
  --uninstall  remove the widget, its saved choices and the blur rule
USAGE
}

# Ask a yes/no question on the terminal, even when this script arrives on
# stdin through a pipe. With no terminal to ask on, the answer is no.
ask() {
  local prompt="$1" default="$2" answer=""
  (exec </dev/tty) 2>/dev/null || return 1
  read -r -p "$prompt " answer </dev/tty || answer=""
  answer="${answer:-$default}"
  [[ $answer =~ ^[Yy] ]]
}

preflight() {
  [[ $(uname -s) == Linux ]] || die "Vice Vitals runs on Omarchy (Linux)."
  command -v omarchy >/dev/null || die "Omarchy isn't installed. See https://omarchy.org"
  command -v omarchy-plugin-add >/dev/null ||
    die "this Omarchy has no shell plugins yet. Update it with: omarchy update"
  local tool
  for tool in git jq omarchy-shell; do
    command -v "$tool" >/dev/null || die "$tool is missing."
  done
  omarchy-shell shell listPlugins >/dev/null 2>&1 ||
    die "the Omarchy shell (the bar) isn't running. Start it with: omarchy restart shell"
}

restart_shell() {
  note "Restarting the Omarchy shell to load the new code (the bar blinks once)."
  omarchy-restart-shell >/dev/null 2>&1 || omarchy-shell shell reloadPlugins >/dev/null 2>&1 || true
}

install_plugin() {
  mkdir -p "$PLUGINS_DIR"

  if [[ -L $TARGET ]]; then
    die "$TARGET is a link to $(readlink "$TARGET"). Leaving your development copy alone."
  fi

  if [[ -d $TARGET/.git ]]; then
    say "Updating Vice Vitals"
    local before after
    before=$(git -C "$TARGET" rev-parse HEAD)
    omarchy-plugin-update "$ID" --yes
    after=$(git -C "$TARGET" rev-parse HEAD)
    [[ $before == "$after" ]] || restart_shell
    return
  fi

  local replaced=0
  if [[ -e $TARGET ]]; then
    # A copy that didn't come from git. Omarchy skips hidden folders, so the
    # old copy can wait beside the new one without clashing.
    local backup
    backup="$PLUGINS_DIR/.$ID.bak.$(date -u +%Y%m%d%H%M%S)"
    mv "$TARGET" "$backup"
    note "Moved the copy that was there to $backup"
    replaced=1
  fi

  say "Installing Vice Vitals"
  omarchy-plugin-add "$REPO_URL" --enable --yes
  # Put it first in the bar's right section, left of the tray and clock.
  omarchy-plugin-enable "$ID" --section right --index 0 >/dev/null ||
    note "Couldn't move it; it's on the bar where Omarchy put it."
  (( replaced )) && restart_shell
  return 0
}

blur_rule_present() {
  [[ -f $HYPR_LOOK ]] && grep -q 'blur_popups' "$HYPR_LOOK" && grep -q 'omarchy-bar' "$HYPR_LOOK"
}

# Liquid Glass is a see-through card; Hyprland only frosts what's behind it
# when told to blur the bar's popups. Opaque popups look the same with it.
setup_blur() {
  local choice="$1"
  [[ $choice == no ]] && return
  blur_rule_present && return

  if [[ ! -f $HYPR_LOOK ]]; then
    note "No $HYPR_LOOK, so Liquid Glass won't be frosted. The README shows the rule to add."
    return
  fi

  if [[ $choice != yes ]]; then
    if ! (exec </dev/tty) 2>/dev/null; then
      note "Liquid Glass won't be frosted until Hyprland blurs the bar's popups."
      note "Run again with --blur to add that rule."
      return
    fi
    echo
    echo "  The Liquid Glass look is see-through. To frost the desktop behind it,"
    echo "  Hyprland needs a blur rule for the bar's popups in"
    echo "  ~/.config/hypr/looknfeel.lua. Other popups look the same with it."
    if ! ask "  Add it (a backup is kept)? [Y/n]" y; then
      note "Skipped. Run again with --blur to add it later."
      return
    fi
  fi

  local before after
  before=$(hyprctl configerrors 2>/dev/null || true)
  cp -p "$HYPR_LOOK" "$HYPR_LOOK.bak.vice-vitals"
  [[ -z $(tail -c1 "$HYPR_LOOK") ]] || echo >>"$HYPR_LOOK"
  cat >>"$HYPR_LOOK" <<EOF

$MARK_BEGIN
hl.layer_rule({
  match = { namespace = "^omarchy-bar\$" },
  blur_popups = true,
  ignore_alpha = 0.3,
})
$MARK_END
EOF

  if command -v hyprctl >/dev/null && hyprctl reload >/dev/null 2>&1; then
    after=$(hyprctl configerrors 2>/dev/null || true)
    if [[ $after != "$before" ]]; then
      cp -p "$HYPR_LOOK.bak.vice-vitals" "$HYPR_LOOK"
      hyprctl reload >/dev/null 2>&1 || true
      note "Hyprland didn't accept the blur rule, so it was taken out again:"
      note "$after"
      return
    fi
  fi
  say "Added the blur rule to $HYPR_LOOK"
  note "Backup: $HYPR_LOOK.bak.vice-vitals"
}

uninstall() {
  say "Removing Vice Vitals"
  if [[ -e $TARGET || -L $TARGET ]]; then
    omarchy-plugin-remove "$ID" --yes
  else
    note "It wasn't installed."
  fi
  rm -f "$PREFS"

  if [[ -f $HYPR_LOOK ]] && grep -qF -- "$MARK_BEGIN" "$HYPR_LOOK"; then
    # Drop the block and the blank line the installer put before it.
    local tmp
    tmp=$(mktemp)
    awk -v b="$MARK_BEGIN" -v e="$MARK_END" '
      skip { if ($0 == e) skip = 0; next }
      $0 == b { skip = 1; blank = 0; next }
      { if (blank) print ""; blank = 0 }
      $0 == "" { blank = 1; next }
      { print }
      END { if (blank) print "" }
    ' "$HYPR_LOOK" >"$tmp"
    cat "$tmp" >"$HYPR_LOOK"
    rm -f "$tmp"
    if command -v hyprctl >/dev/null; then
      hyprctl reload >/dev/null 2>&1 || true
    fi
    note "Took the blur rule out of $HYPR_LOOK"
  fi
  say "Done."
}

finish() {
  echo
  say "${BOLD}Vice Vitals is on your bar${RESET}, at the start of the right side."
  cat <<'EOF'

    Click            open the card
    Right click      btop
    Middle click     next look: Classic, Liquid Glass, Vice City
    ⋯ in the card    look, alerts, copy a summary

    Pick a look from a terminal:
      omarchy-shell aayush.vice-vitals style auto|classic|glass|vice

    Open it with a key: add to ~/.config/hypr/bindings.lua
      o.bind("SUPER + ALT + M", "Vice Vitals", "omarchy-shell aayush.vice-vitals toggle")

    Update: run the same command again.
EOF
}

main() {
  local blur="" mode=install
  while (( $# > 0 )); do
    case "$1" in
      --blur) blur=yes ;;
      --no-blur) blur=no ;;
      --uninstall) mode=uninstall ;;
      -h | --help)
        usage
        return 0
        ;;
      *) die "unknown option: $1 (try --help)" ;;
    esac
    shift
  done

  preflight
  if [[ $mode == uninstall ]]; then
    uninstall
    return
  fi
  install_plugin
  setup_blur "$blur"
  finish
}

main "$@"

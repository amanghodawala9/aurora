#!/usr/bin/bash
# Applies every theme with Plasma's own tools, headless, inside the built image.
# There is no plasmashell here, so the wallpaper step and notification are stubbed.
set -euo pipefail

export HOME=/tmp/home XDG_RUNTIME_DIR=/tmp/run QT_QPA_PLATFORM=offscreen
export XDG_CONFIG_DIRS=/usr/share/kde-settings/kde-profile/default/xdg:/etc/xdg
mkdir -p "${HOME}" /tmp/stubs
mkdir -p "${XDG_RUNTIME_DIR}"
chmod 0700 "${XDG_RUNTIME_DIR}"
for stub in plasma-apply-wallpaperimage notify-send; do
  printf '#!/bin/sh\nexit 0\n' > "/tmp/stubs/${stub}"
  chmod +x "/tmp/stubs/${stub}"
done
export PATH="/tmp/stubs:${PATH}"

expect() {
  [[ $2 == "$3" ]] || {
    echo "FAIL: $1 is '$2', expected '$3'" >&2
    exit 1
  }
}

while IFS=$'\t' read -r slug _name _variant package scheme _; do
  timeout 60 rice set "${slug}" < /dev/null
  expect "global theme" "$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage)" "${package}"
  expect "current" "$(rice current)" "${slug}"
  expect "Konsole profile" "$(kreadconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile)" "${scheme}.profile"
  # Values equal to the theme's defaults live in kdedefaults
  config="$(cat "${HOME}/.config/kdeglobals" "${HOME}/.config/kdedefaults/kdeglobals" 2> /dev/null)"
  grep -qx "ColorScheme=${scheme}" <<< "${config}" || expect "colour scheme" missing "${scheme}"
  grep -qx "Theme=${scheme}-Icons" <<< "${config}" || expect "icon theme" missing "${scheme}-Icons"
done < /usr/share/aurora-rice/themes.tsv
echo "Every theme applied cleanly"

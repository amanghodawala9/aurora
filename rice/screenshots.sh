#!/usr/bin/bash
# Runs a virtual Plasma session in the built image and photographs it. Writes to /shots.
set -euo pipefail

if [[ ${1:-} != session ]]; then
  dnf -yq install dbus-daemon spectacle
  useradd --create-home shots
  mkdir -p /run/user
  install -d -m 0700 -o shots /run/user/shots
  runuser -u shots -- env HOME=/home/shots XDG_RUNTIME_DIR=/run/user/shots \
    XDG_CONFIG_DIRS=/usr/share/kde-settings/kde-profile/default/xdg:/etc/xdg \
    XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true KDE_SESSION_VERSION=6 XDG_SESSION_TYPE=wayland \
    LIBGL_ALWAYS_SOFTWARE=1 LANG=C.UTF-8 KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 \
    timeout 400 dbus-run-session -- bash "$0" session
  exit
fi

wait_for() {
  for _ in {1..40}; do
    "$@" > /dev/null 2>&1 && return
    sleep 1
  done
  echo "Timed out: $*" >&2
  tail -n 40 /shots/*.log >&2
  exit 1
}
shot() { timeout 40 spectacle --background --nonotify --fullscreen --output "/shots/$1.png"; }

cd "${HOME}"
kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --socket wayland-rice &> /shots/kwin.log &
export WAYLAND_DISPLAY=wayland-rice QT_QPA_PLATFORM=wayland
wait_for test -S "${XDG_RUNTIME_DIR}/wayland-rice"
kded6 &> /shots/kded.log &
plasmashell --no-respawn &> /shots/plasmashell.log &
wait_for qdbus-qt6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript 'print(panels().length)'
sleep 12
shot 00-first-login

rice layout islands --yes
sleep 6
konsole &> /shots/konsole.log &
sleep 5
while read -r slug _; do
  rice set "${slug}"
  sleep 4
  shot "islands-${slug}"
done < /usr/share/aurora-rice/themes.tsv
for name in dock classic; do
  rice layout "${name}" --yes
  sleep 6
  shot "layout-${name}"
done
grep -iE 'luisbocanegra|error loading' /shots/plasmashell.log || true
ls -la /shots

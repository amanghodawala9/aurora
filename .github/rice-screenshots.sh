#!/usr/bin/bash
# Runs a virtual Plasma session in the built image and photographs it. Writes to /shots.
set -euo pipefail

if [[ ${1:-} != session ]]; then
  dnf -yq install dbus-daemon spectacle gdb mesa-dri-drivers ImageMagick xorg-x11-server-Xvfb
  useradd --create-home shots
  mkdir -p /run/user
  install -d -m 0700 -o shots /run/user/shots
  runuser -u shots -- env HOME=/home/shots SHELL=/bin/bash XDG_RUNTIME_DIR=/run/user/shots \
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
# KWin can only photograph itself with a graphics device. Without one, run it as a
# window that fills a virtual X display and photograph that, which lacks blur.
if compgen -G '/dev/dri/renderD*' > /dev/null; then
  backend=(--virtual)
  shot() { timeout 40 spectacle --background --nonotify --fullscreen --output "/shots/$1.png"; }
else
  Xvfb :7 -screen 0 1920x1080x24 &> /shots/xvfb.log &
  sleep 2
  backend=(--x11-display :7)
  shot() { DISPLAY=:7 timeout 40 import -window root "/shots/$1.png"; }
fi
echo "KWin backend: ${backend[*]}"

cd "${HOME}"
export WAYLAND_DISPLAY=wayland-rice KDE_DEBUG=1
# A real login writes the default theme's settings to kdedefaults before starting
# KWin. KWin itself cannot start this way here, so only keep those settings.
# It gets its own D-Bus session, and leftovers would disturb the session below.
timeout 20 dbus-run-session -- startplasma-wayland &> /shots/startplasma.log || true
pkill -f 'kwin_wayland|startplasma|plasmashell|kded6|ksplashqml|kactivitymanagerd|xdg-desktop-portal' || true
sleep 2
rm -f "${XDG_RUNTIME_DIR}"/wayland-*
echo "--- kdedefaults"
head -n 50 "${HOME}"/.config/kdedefaults/* || true
export XDG_CONFIG_DIRS="${HOME}/.config/kdedefaults:${XDG_CONFIG_DIRS}"
dbus-update-activation-environment XDG_CONFIG_DIRS

# Services started over D-Bus must not look for a display before there is one
dbus-update-activation-environment QT_QPA_PLATFORM=offscreen
start_kwin() { # Try OpenGL without hardware first, then the software painter
  local mode
  for mode in O2 Q; do
    # gdb only matters when KWin crashes: it then writes a backtrace to the log
    env -u WAYLAND_DISPLAY KWIN_COMPOSE="${mode}" DEBUGINFOD_URLS= gdb -batch -ex 'handle SIGPIPE nostop' \
      -ex run -ex 'thread apply all bt 25' --args kwin_wayland "${backend[@]}" --width 1920 --height 1080 \
      --no-lockscreen --socket wayland-rice &> "/shots/kwin-${mode}.log" &
    sleep 15
    if [[ -S ${XDG_RUNTIME_DIR}/wayland-rice ]] && ! grep -q 'received signal' "/shots/kwin-${mode}.log"; then
      echo "KWin runs with KWIN_COMPOSE=${mode}"
      return
    fi
    kill $! 2> /dev/null || true
    rm -f "${XDG_RUNTIME_DIR}"/wayland-rice*
  done
  exit 1
}
start_kwin
export QT_QPA_PLATFORM=wayland
dbus-update-activation-environment WAYLAND_DISPLAY QT_QPA_PLATFORM
/usr/libexec/kactivitymanagerd &> /shots/activities.log &
sleep 2
kded6 &> /shots/kded.log &
plasmashell --replace --no-respawn &> /shots/plasmashell.log &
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
rice set catppuccin-latte
konsole &> /dev/null &
sleep 6
shot new-terminal-light
rice set nord
for name in dock classic; do
  rice layout "${name}" --yes
  sleep 6
  shot "layout-${name}"
done
grep -iE 'luisbocanegra|error loading' /shots/plasmashell.log || true
ls -la /shots

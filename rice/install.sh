#!/usr/bin/bash
# Runs inside the image build, after the generated themes were copied in.
set -euxo pipefail

THEMES="/usr/share/aurora-rice/themes.tsv"
XDG="/usr/share/kde-settings/kde-profile/default/xdg"
IMAGE_REF="ghcr.io/${IMAGE_VENDOR:?}/${IMAGE_NAME:?}"
export HOME=/tmp/home
mkdir -p "${HOME}" /var/tmp

dnf -y --setopt=install_weak_deps=False install \
  jetbrains-mono-fonts \
  papirus-icon-theme{,-dark,-light} \
  rsms-inter-fonts

# The audio visualizer needs a Qt module of exactly the image's Qt version. When
# Fedora has already moved on, ship without the widget instead of upgrading Qt.
qt_version="$(rpm -q --qf '%{VERSION}' qt6-qtbase)"
if ! dnf -y --setopt=install_weak_deps=False install \
  "qt6-qtwebsockets-${qt_version}" cava python3-websockets; then
  echo "WARNING: building without the audio visualizer"
  rm -rf /usr/share/plasma/plasmoids/luisbocanegra.audio.visualizer
fi
[[ $(rpm -q --qf '%{VERSION}' qt6-qtbase) == "${qt_version}" ]]
dnf clean all

# dnf replaced the rpmdb, restore the hardlink upstream's clean-stage.sh sets up
for file in rpmdb.sqlite rpmdb.sqlite-shm rpmdb.sqlite-wal; do
  if [[ -f /usr/share/rpm/${file} && -f /usr/lib/sysimage/rpm-ostree-base-db/${file} ]]; then
    ln -f "/usr/share/rpm/${file}" "/usr/lib/sysimage/rpm-ostree-base-db/${file}"
  fi
done

# Papirus variants with folders in each theme's colour. Papirus defaults to
# blue, so relink everything that resolves to a blue folder.
make_icons() {
  local theme="$1" inherits="$2" colour="$3"
  local root="/usr/share/icons/${theme}" size source link resolved target
  local sizes=()
  for size in 16 22 24 32 48 64; do
    source="/usr/share/icons/Papirus/${size}x${size}/places"
    [[ -e ${source}/folder-${colour}.svg ]] || continue
    sizes+=("${size}")
    mkdir -p "${root}/${size}x${size}/places"
    for link in "${source}"/*.svg; do
      [[ -L ${link} ]] || continue
      resolved="$(readlink -f "${link}")"
      [[ ${resolved##*/} =~ ^(folder|user)-blue(-.*)?\.svg$ ]] || continue
      target="${source}/${BASH_REMATCH[1]}-${colour}${BASH_REMATCH[2]}.svg"
      [[ -e ${target} ]] || continue
      ln -s "${target}" "${root}/${size}x${size}/places/${link##*/}"
    done
  done
  {
    echo "[Icon Theme]"
    echo "Name=${theme}"
    echo "Comment=Papirus with ${colour} folders"
    echo "Inherits=${inherits},breeze,hicolor"
    echo "FollowsColorScheme=true" # or symbolic icons stay black on dark panels
    echo "Directories=$(printf '%s/places,' "${sizes[@]}" | sed -E 's#([0-9]+)/#\1x\1/#g; s/,$//')"
    for size in "${sizes[@]}"; do
      printf '\n[%sx%s/places]\nContext=Places\nSize=%s\n' "${size}" "${size}" "${size}"
      if [[ ${size} == 64 ]]; then
        printf 'Type=Scalable\nMinSize=64\nMaxSize=256\n'
      else
        printf 'Type=Fixed\n'
      fi
    done
  } > "${root}/index.theme"
}

{ set +x; } 2> /dev/null
while IFS=$'\t' read -r _slug _name variant _package scheme folders _wallpaper; do
  inherits="Papirus-Dark"
  [[ ${variant} == light ]] && inherits="Papirus-Light"
  make_icons "${scheme}-Icons" "${inherits}" "${folders}"
done < "${THEMES}"
set -x

# --- Defaults for users who have not chosen their own settings ---
IFS=$'\t' read -r _ _ _ package scheme _ wallpaper < "${THEMES}"

config() { # FILE KEY VALUE GROUP...
  local file="$1" key="$2" value="$3" group groups=()
  shift 3
  for group in "$@"; do groups+=(--group "${group}"); done
  kwriteconfig6 --file "${file}" "${groups[@]}" --key "${key}" "${value}"
}

config "${XDG}/kdeglobals" LookAndFeelPackage "${package}" KDE
config "${XDG}/kdeglobals" ColorScheme "${scheme}" General
config "${XDG}/kdeglobals" Theme "${scheme}-Icons" Icons
# In this short font format, weight 50 is regular
config "${XDG}/kdeglobals" font "Inter,10,-1,5,50,0,0,0,0,0" General
config "${XDG}/kdeglobals" menuFont "Inter,10,-1,5,50,0,0,0,0,0" General
config "${XDG}/kdeglobals" desktopFont "Inter,10,-1,5,50,0,0,0,0,0" General
config "${XDG}/kdeglobals" toolBarFont "Inter,9,-1,5,50,0,0,0,0,0" General
config "${XDG}/kdeglobals" smallestReadableFont "Inter,8,-1,5,50,0,0,0,0,0" General
config "${XDG}/kdeglobals" fixed "JetBrains Mono,10,-1,5,50,0,0,0,0,0" General
config "${XDG}/konsolerc" DefaultProfile "${scheme}.profile" "Desktop Entry"
config "${XDG}/kwinrc" BlurStrength 10 Effect-blur
config "${XDG}/kwinrc" magiclampEnabled true Plugins
config "${XDG}/kwinrc" squashEnabled false Plugins
config "${XDG}/breezerc" OutlineIntensity OutlineLow Common
for file in "${XDG}/kscreenlockerrc" /usr/lib/plasmalogin/defaults.conf; do
  config "${file}" Image "file://${wallpaper}" Greeter Wallpaper org.kde.image General
  config "${file}" PreviewImage "file://${wallpaper}" Greeter Wallpaper org.kde.image General
done
chmod 0644 "${XDG}"/* /usr/lib/plasmalogin/defaults.conf

ln -sf /usr/share/applications/io.github.aurora_rice.next.desktop /usr/share/kglobalaccel/

# The welcome banner sources this file
cat /ctx/motd-light.sh >> /usr/share/ublue-os/motd/env.sh

# --- Image identity ---
INFO="/usr/share/ublue-os/image-info.json"
jq --arg name "${IMAGE_NAME}" --arg vendor "${IMAGE_VENDOR}" --arg tag "${IMAGE_TAG:?}" \
  --arg ref "ostree-image-signed:docker://${IMAGE_REF}" \
  '."image-name" = $name | ."image-vendor" = $vendor | ."image-tag" = $tag | ."image-ref" = $ref' \
  "${INFO}" > /tmp/info.json
install -m 0644 /tmp/info.json "${INFO}"
sed -i "s|^IMAGE_ID=.*|IMAGE_ID=\"${IMAGE_NAME}\"|" /usr/lib/os-release

# --- Only accept updates of this image that are signed with our key ---
cat > /etc/containers/registries.d/aurora-rice.yaml << YAML
docker:
  ${IMAGE_REF}:
    use-sigstore-attachments: true
YAML
for policy in /usr/share/containers/policy.json /etc/containers/policy.json; do
  [[ -f ${policy} ]] || continue
  jq --arg ref "${IMAGE_REF}" '.transports.docker[$ref] = [{
      "type": "sigstoreSigned",
      "keyPath": "/usr/lib/pki/containers/aurora-rice.pub",
      "signedIdentity": { "type": "matchRepository" }
    }]' "${policy}" > /tmp/policy.json
  install -m 0644 /tmp/policy.json "${policy}"
done

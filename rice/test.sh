#!/usr/bin/bash
# Runs inside the image build, a failure stops the image from being published.
set -euo pipefail

THEMES="/usr/share/aurora-rice/themes.tsv"
IMAGE_REF="ghcr.io/${IMAGE_VENDOR:?}/${IMAGE_NAME:?}"
export HOME=/tmp/home

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

[[ $(wc -l < "${THEMES}") -ge 2 ]] || fail "fewer than two themes"
while IFS=$'\t' read -r slug _name _variant package scheme _folders wallpaper; do
  root="/usr/share/plasma/look-and-feel/${package}"
  jq -e --arg id "${package}" '.KPlugin.Id == $id' "${root}/metadata.json" > /dev/null || fail "${slug}: metadata"
  for file in "${root}/contents/defaults" "${root}/contents/previews/preview.png" "${wallpaper}" \
    "/usr/share/color-schemes/${scheme}.colors" "/usr/share/konsole/${scheme}.profile" \
    "/usr/share/konsole/${scheme}.colorscheme" "/usr/share/icons/${scheme}-Icons/index.theme" \
    "/usr/share/icons/${scheme}-Icons/48x48/places/folder.svg"; do
    [[ -s ${file} ]] || fail "${slug}: missing ${file}"
  done
  grep -qx "FollowsColorScheme=true" "/usr/share/icons/${scheme}-Icons/index.theme" || fail "${slug}: icons not recoloured"
  broken="$(find "/usr/share/icons/${scheme}-Icons" -xtype l | head -n 3)"
  [[ -z ${broken} ]] || fail "${slug}: broken icon links: ${broken}"
done < "${THEMES}"

for family in "Inter" "JetBrains Mono"; do
  [[ -n $(fc-list "${family}") ]] || fail "font family ${family} is missing"
done

[[ -s /usr/share/plasma/plasmoids/luisbocanegra.panel.colorizer/metadata.json ]] || fail "Panel Colorizer is missing"

sh -n /usr/share/ublue-os/motd/env.sh || fail "welcome banner script"

desktop-file-validate /usr/share/applications/io.github.aurora_rice.next.desktop
for icons in Papirus-Dark Papirus-Light; do
  [[ -d /usr/share/icons/${icons} ]] || fail "missing ${icons}"
done
grep -qw rice <<< "$(just --justfile /usr/share/ublue-os/just/00-entry.just --summary)" || fail "ujust rice is missing"

# Without these the machine could not verify, and so not install, its updates
openssl pkey -pubin -in /usr/lib/pki/containers/aurora-rice.pub -noout
jq -e --arg ref "${IMAGE_REF}" '.transports.docker[$ref][0].type == "sigstoreSigned"
  and (.transports.docker | has("ghcr.io/ublue-os"))' /usr/share/containers/policy.json > /dev/null || fail "policy.json"
grep -qF "${IMAGE_REF}:" /etc/containers/registries.d/aurora-rice.yaml || fail "registries.d"
systemctl is-enabled uupd.timer > /dev/null || fail "automatic updates are disabled"

echo "All image tests passed"

# aurora-rice

Aurora DX with twelve switchable themes, rebuilt automatically on top of the
signed `ghcr.io/ublue-os/aurora-dx:stable` image.

![Screenshots of all themes](previews.jpg)

For how it all works and how to maintain it, see [How aurora-rice works](docs/how-it-works.md).

## Install

The first rebase is unverified, because the running system does not know this
image's key yet. The image contains the key, so the second one is verified.

```bash
rpm-ostree rebase ostree-unverified-registry:ghcr.io/amanghodawala9/aurora-rice:stable
systemctl reboot

rpm-ostree rebase ostree-image-signed:docker://ghcr.io/amanghodawala9/aurora-rice:stable
systemctl reboot
```

`rpm-ostree rollback` returns to the previous system.

## Switch themes

| Command | Effect |
| --- | --- |
| `rice` | Pick from a menu |
| `rice nord` | Switch to a theme |
| `rice next`, `rice random` | Cycle, also on Meta+Shift+T |
| `rice list` | Show all themes |
| `rice layout islands` | Replace the panels: pill-shaped widgets on a clear top bar, plus a dock |
| `rice layout dock` | Solid top bar plus a dock, the default for new users |
| `rice layout classic` | Aurora's own single panel |

`ujust rice` works too, and the themes are listed in System Settings > Global Theme.
A theme sets colours, icons, cursor, wallpaper, lock screen and the Konsole profile.

## Add or change a theme

Edit [`palettes.json`](palettes.json) and push. Everything else is generated from
it, including the wallpaper. Preview locally (needs numpy and Pillow):

```bash
python3 rice/generate.py /tmp/rice --size 1920x1080 --only nord
```

## Updates

- `rice-build.yml` checks upstream's `:stable` image every day and rebuilds when it
  or `rice/` changed. The image is tested and signed before `:stable` moves.
- `rice-sync.yml` merges `ublue-os/aurora` main into this fork every day. It fails
  on a merge conflict and leaves `main` alone.
- Installed machines update themselves through Aurora's `uupd.timer`.

The operating system comes from upstream's published image, not from this fork's
copy of the sources: changing `build_files/` here does not change the image.

## Signing

Images are signed with the key matching [`cosign.pub`](cosign.pub). The private key
is the `RICE_COSIGN_KEY` repository secret.

```bash
cosign verify --key rice/cosign.pub ghcr.io/amanghodawala9/aurora-rice:stable
```

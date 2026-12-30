# How aurora-rice works

For installing and everyday commands, see the [README](../README.md). This page
explains how the parts fit together, why they were built this way, and how to
maintain them.

## Overview

```text
ublue-os/aurora ──(their CI)──> ghcr.io/ublue-os/aurora-dx:stable (signed)
      │                                      │
      │ rice-sync.yml, daily                 │ rice-build.yml, daily + on push
      │ merges their source                  │ verify, add themes, test, sign
      ▼                                      ▼
this fork, main ──(rice/ directory)──> ghcr.io/<owner>/aurora-rice:stable
                                             │
                                             │ uupd.timer on your machine
                                             ▼
                                   update is staged, active after a reboot
```

The operating system comes from upstream's finished image. This fork only adds a
layer with themes, fonts, icons, defaults and a signing key. The merged upstream
source does not feed into the image, with one exception: the root `cosign.pub`,
which the build uses to verify upstream's image.

## What was added

Upstream files are not modified. Everything lives in `rice/` and two workflows, so
merges from upstream should rarely conflict.

| Path | Purpose |
| --- | --- |
| `rice/palettes.json` | Colours and settings of every theme. The file to edit. |
| `rice/generate.py` | Turns palettes into global themes, colour schemes, Konsole themes, wallpapers and previews |
| `rice/Containerfile` | Runs the generator, then layers the result on Aurora |
| `rice/install.sh` | Runs in the image build: packages, icon themes, defaults, image identity, signature policy |
| `rice/test.sh` | Runs in the image build: checks that files, fonts, icons, policy and auto-updates are in place |
| `rice/test-switch.sh` | Applies every theme inside the built image, without a display |
| `rice/motd-light.sh` | Makes the terminal welcome banner readable in light themes |
| `rice/files/` | Copied into the image: the `rice` command, panel layouts, shortcut, `ujust` recipe |
| `rice/cosign.pub` | Public half of the signing key |
| `.github/workflows/rice-build.yml` | Builds, tests, signs and publishes |
| `.github/workflows/rice-sync.yml` | Merges upstream |
| `.github/workflows/rice-screenshots.yml` | Photographs the published image in a virtual Plasma session, run by hand |

Set up on GitHub, outside the source:

- Secret `RICE_COSIGN_KEY`: private signing key.
- Secret `RICE_SYNC_KEY`: private half of the write-enabled deploy key "aurora-rice upstream sync".
- Upstream's own workflows are disabled in this fork. They build and release all
  of Aurora and expect secrets that only exist upstream.

## Themes

`generate.py` writes these for each palette entry:

- a Plasma global theme, `io.github.aurora_rice.<slug>`
- a colour scheme, named `Rice<Name>`
- a Konsole colour scheme and profile
- a 3840x2160 wallpaper, drawn from the palette and its `seed`

The generator stops the build if text contrast is too low. `install.sh` then creates
an icon theme per palette: Papirus, with folders linked to the palette's colour.

The themes use Plasma's own Breeze style and window decorations. Third-party KWin
plugins and widget styles were avoided because they can break when Plasma updates,
which would be a bad fit for unattended updates.

### Bundled widgets

Two Plasma widgets by Luis Bocanegra (GPL-3.0) are downloaded during the build, pinned
by checksum in the `Containerfile`:

- **Panel Colorizer** draws the pills in the `islands` layout. Its settings are in
  `files/usr/share/aurora-rice/layouts/islands.js` and use the active theme's colours.
- **Plasma Audio Visualizer** shows sound as bars, using `cava`. It needs a Qt module
  matching the image's exact Qt version. If Fedora no longer offers that version, the
  build leaves the widget out and continues.

Both are QML and scripts without compiled parts. They do not update themselves: to
update one, change its URL and checksum in the `Containerfile`.

### Palette fields

| Field | Meaning |
| --- | --- |
| `default` (top level) | Slug of the theme new users start with |
| `slug`, `name` | Name used in commands, name shown in the interface |
| `variant` | `dark` or `light` |
| `folders` | A Papirus folder colour, such as `violet`, `nordic` or `green` |
| `scene`, `seed` | Wallpaper: `aurora`, `moon` or `retro`, and a number that shapes the terrain |
| `dim`, `bg`, `surface`, `border` | Backgrounds: window, content, buttons, outlines |
| `fg`, `muted` | Text and secondary text |
| `accent`, `accent2` | Highlight colour, second wallpaper colour |
| `red` to `magenta` | Terminal and status colours |

### What switching does

`rice <theme>` applies the global theme with `plasma-apply-lookandfeel`, sets the
Konsole profile (open windows included) and lock screen, and changes the wallpaper. Limits:

- Panels change only with `rice layout`, which deletes the current panels after asking.
- The login screen always uses the default theme's wallpaper.
- Many GTK and Flatpak apps follow only light or dark, not the full palette.

Image defaults apply only where a user has no setting of their own.

## Builds

`rice-build.yml` runs daily, on pushes that change `rice/` or the workflow itself
(Markdown excluded), and on demand:

1. Look up upstream's `:stable` and verify its signature. The build then uses that
   exact digest.
2. On scheduled runs, stop if neither that digest nor `rice/` changed. The published
   image stores both in the label `io.github.aurora-rice.inputs`.
3. Build the image, which runs `test.sh`.
4. Run `test-switch.sh` in the built image.
5. Push under a versioned tag, `<aurora version>-<run number>`, then sign and verify it.
6. Point `:stable` at it.

A failure at any step leaves `:stable` on the previous working image. Upstream
publishes `:stable` weekly, so most scheduled runs stop at step 2.

## Upstream sync

`rice-sync.yml` merges `ublue-os/aurora` main every day. It uses a deploy key because
GitHub's built-in workflow token may not push changes to `.github/workflows`, which
upstream edits often. On a conflict the run fails and `main` is untouched. Resolve it with:

```bash
git pull
git fetch upstream
git merge upstream/main   # fix the listed files, then: git add ... && git commit
git push
```

If upstream adds a new workflow, it arrives enabled. Disable it with
`gh workflow disable <file>` if it does not belong in the fork.

## Signing

Each image is signed with cosign. The image itself carries the public key and a
policy (`/usr/share/containers/policy.json`) that accepts `aurora-rice` only with a
matching signature. That is why the first install takes two rebases: the system you
start from does not have the key yet.

The private key exists in two places: the GitHub secret, which cannot be read back,
and `~/.config/aurora-rice/cosign.key` on the machine where it was created. It has no
passphrase. Keep an offline backup and never commit it.

To replace a lost or leaked key:

1. Run `cosign generate-key-pair` with an empty passphrase.
2. Run `gh secret set RICE_COSIGN_KEY < cosign.key`.
3. Replace `rice/cosign.pub` and push.
4. On installed machines, repeat the two-step install from the README. They reject
   images signed with the new key until then.

## Common tasks

| Task | How |
| --- | --- |
| Build now | `gh workflow run rice-build.yml` |
| Sync now | `gh workflow run rice-sync.yml` |
| See results | `gh run list` |
| Update the machine now | `ujust update` |
| Undo the last update | `rpm-ostree rollback`, then reboot |
| Add a package | Add it to the `dnf` list in `install.sh` |
| Use plain Aurora instead of DX | Change `BASE` in `rice-build.yml` to `ghcr.io/ublue-os/aurora` |
| Change default fonts or effects | Edit the `config` lines in `install.sh` |

## Troubleshooting

**The screenshot run failed.** KWin sometimes crashes on the runner's virtual graphics
device while taking a picture. This says nothing about the image: run it again.

**The build failed.** Open the run's log. `FAIL:` lines come from the tests. A `dnf`
error usually means that Fedora renamed or split a package, as happened with Papirus:
its dark and light variants are now separate packages.

**The rebase is refused with a signature error.** Do the unverified rebase first,
reboot, and then the signed one.

**The rebase reports "unauthorized".** The package is private. On GitHub, open the
`aurora-rice` package settings and change its visibility to public.

**Things look odd after moving from a GNOME image such as Bluefin.** GNOME and KDE
share some settings in `~/.config`. Back up your home folder before switching, or
use a new user account to see the untouched defaults.

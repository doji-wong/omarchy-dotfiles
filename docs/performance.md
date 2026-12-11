# Desktop performance pass

This pass preserves enabled widgets, plugins, layout, and user settings.

- AI cards instantiate only their selected display style and release hidden
  display trees. The idle mascot runs at 15fps; active moods retain 30fps.
- Both agent pollers cache transcript discovery for five seconds while checking
  known recent transcripts and hook sessions every second. Parsed stale
  transcripts expire after the existing ten-minute relevance window.
- The notch polls system summaries only on overview/system pages or standalone
  panels. Full device inventory runs only in storage details.
- Marquee effect layers are enabled only when displayed and needed.
- Brand-color Canvas gradients normalize color values before channel access.

## Measurements

On the original machine, 20 simulated one-second poller snapshots, including
four discovery passes, took 0.101408s before and 0.020081s after: about 5x less
processing time. Known transcript update frequency remains one second; new or
resumed hookless sessions may take up to five seconds to appear.

An isolated offscreen three-card test (hero + ring + ring, three providers)
reduced visual nodes from 944 to 404 (57%) and PSS from 62505 to 57253 KiB
(about 5.1 MiB). This is not a claim about total desktop RAM savings; live
compositor allocation, allocator reuse, and card counts vary.

See `omarchy/plugins/doji.desktop-widgets/tests/README.md` for regression checks.

## Optional macOS Dock patch

The backup workflow intentionally excludes `macos.dock`; it remains excluded.
`patches/macos-dock-trash-performance.patch` preserves the local optimization
without vendoring that plugin or changing the install policy.

It keeps the existing Trash directory watcher, slows its fallback poll from
5 to 30 seconds, and replaces the ls/head/grep pipeline with a quoted Bash
probe that handles dotfiles, spaces, and broken symlinks. It was validated
with the local dock's JavaScript, helper, process-guard, and QML test suites.

For a compatible installed fork, preview before applying:

```sh
patch_file="$HOME/omarchy-dotfiles/patches/macos-dock-trash-performance.patch"
git -C "$HOME/.config/omarchy/plugins/macos.dock" apply --check "$patch_file"
git -C "$HOME/.config/omarchy/plugins/macos.dock" apply "$patch_file"
omarchy-restart-shell
```

Do not reapply it if it is already installed. Upstream variants may differ;
stop if the check fails rather than forcing it. The patch is intentionally not
applied automatically by `restore.sh`.

## Existing observations

A pre-existing Desktop Widgets startup visibility-binding warning remains;
unproven lifecycle changes were reverted. No lifecycle changes, private local
backups, runtime state, or credentials are included in this commit.

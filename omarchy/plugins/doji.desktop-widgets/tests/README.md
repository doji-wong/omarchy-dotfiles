# Performance regression checks

From the repository root:

```sh
python -m unittest discover -s omarchy/plugins/doji.desktop-widgets/tests -v
bash omarchy/plugins/doji.desktop-widgets/tests/run-smoke.sh
```

The Python checks cover both deployed agent-status pollers: cached directory
discovery, fresh reads of known transcripts, resumed files, deleted files,
cache expiry, and conversation identity across providers.

The offscreen Quickshell test renders all four AI display modes, the `overview`
alias, hide/show, theme changes, and used/left changes. It asserts that exactly
one mode tree is instantiated while shown and none while hidden, and rejects
QML runtime errors. It requires `qs`, Qt's offscreen platform plugin, and the
installed Omarchy Commons and Ui modules. Offscreen compositor/portal warnings
are expected; no extra live desktop shell is started.

macOS Dock is intentionally not vendored here; its tested Trash optimization
is preserved as `patches/macos-dock-trash-performance.patch`.

#!/bin/bash
# Sync active theme's gtk.css to ~/.config/gtk-3.0 and ~/.config/gtk-4.0

THEME_DIR="$HOME/.local/state/omarchy/current/theme"
if [[ -f "$THEME_DIR/gtk.css" ]]; then
  mkdir -p "$HOME/.config/gtk-3.0" "$HOME/.config/gtk-4.0"
  cp -f "$THEME_DIR/gtk.css" "$HOME/.config/gtk-3.0/gtk.css"
  cp -f "$THEME_DIR/gtk.css" "$HOME/.config/gtk-4.0/gtk.css"
fi

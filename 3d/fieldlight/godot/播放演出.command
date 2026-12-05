#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -x "$HOME/.local/bin/godot" ]]; then
  engine="$HOME/.local/bin/godot"
elif [[ -x /Applications/Godot.app/Contents/MacOS/Godot ]]; then
  engine=/Applications/Godot.app/Contents/MacOS/Godot
else
  engine="$(command -v godot)"
fi
"$engine" --headless --editor --path "$PWD" --import
exec "$engine" --path "$PWD" --rendering-driver metal

#!/bin/bash
# Testlauf mit eigenem APPDATA, damit echte Einstellungen unberührt bleiben: ./run.sh NAME [Godot-Optionen] -- [Spieloptionen]
name=$1; shift
dir="$(cygpath -m "${TMPDIR:-/tmp}")/salzgrund-$name"; mkdir -p "$dir"
APPDATA="$dir" "${GODOT:-/d/DevCache/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe}" --path "$(cygpath -m "$(dirname "$0")/..")" "$@" 2>&1

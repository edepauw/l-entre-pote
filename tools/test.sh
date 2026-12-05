#!/bin/sh
# Runs one game test without touching the user's mouse or focus (they may be playing):
# Godot renders inside an off-screen host window that is never activated
# (tools/win/hote.ps1, --wid), and never captures the mouse while Tests run (hud.gd).
#   tools/test.sh <test> <out_prefix>
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G=/e/Godot_v4.7.2-stable_mono_win64/Godot_v4.7.2-stable_mono_win64_console.exe
FLAG="$(mktemp)"
HOUT="$(mktemp)"
HOTE_FLAG="$(cygpath -w "$FLAG")" powershell -NoProfile -Command "$(cat "$ROOT/tools/win/hote.ps1")" > "$HOUT" 2>&1 &
for i in $(seq 1 50); do [ -s "$HOUT" ] && break; sleep 0.2; done
WID="$(head -1 "$HOUT" | tr -d '\r')"
trap 'rm -f "$FLAG" "$HOUT"' EXIT
timeout 200 "$G" --path "$ROOT" --wid "$WID" --resolution 1600x900 -- --test="$1" --out="$2"

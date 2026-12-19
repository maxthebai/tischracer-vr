#!/usr/bin/env bash
# Lädt das OpenXR-Vendors-Plugin (nicht im Repo, da groß).
set -euo pipefail
cd "$(dirname "$0")/.."
V=5.2.1-stable
T=$(mktemp -d)
curl -fsSL -o "$T/v.zip" "https://github.com/GodotVR/godot_openxr_vendors/releases/download/$V/godotopenxrvendorsaddon.zip"
unzip -qo "$T/v.zip" -d "$T"
mkdir -p addons && rm -rf addons/godotopenxrvendors
cp -r "$T/asset/addons/godotopenxrvendors" addons/
echo "Plugin $V installiert."

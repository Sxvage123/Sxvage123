#!/bin/bash
# Reinstalls every tool this project needs on a fresh cloud machine. Safe to run twice.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
export PATH="/opt/tools/bin:$PATH"
python3 -c 'import bpy' 2>/dev/null || "$here/viaproxy.sh" pip install --break-system-packages -q bpy==5.3.1 numpy pillow
for tool in rojo stylua selene lune; do
	command -v "$tool" >/dev/null || "$here/viaproxy.sh" cargo install --locked --root /opt/tools "$tool"
done
rojo --version; stylua --version; selene --version; lune --version
python3 -c 'import bpy; print("Blender", bpy.app.version_string)'

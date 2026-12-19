#!/usr/bin/env bash
# XR-Test mit simuliertem Headset (Paket monado-service nötig)
cd "$(dirname "$0")/.."
cp project.godot /tmp/pg.bak; trap 'cp /tmp/pg.bak project.godot' EXIT
sed -i 's/openxr\/enabled.linuxbsd=false/openxr\/enabled.linuxbsd=true/' project.godot
export XDG_RUNTIME_DIR=/tmp/xrrun; mkdir -p $XDG_RUNTIME_DIR; chmod 700 $XDG_RUNTIME_DIR; rm -f $XDG_RUNTIME_DIR/monado*
XRT_COMPOSITOR_NULL=1 SIMULATED_ENABLE=1 timeout 100 xvfb-run -a -s "-screen 0 1280x800x24" bash -c '
(sleep 95 | timeout 90 monado-service >/tmp/mon.log 2>&1) & sleep 4
timeout 85 godot --path . --rendering-method gl_compatibility --audio-driver Dummy -s tools/xrtest.gd > /tmp/xr.log 2>&1'

#!/usr/bin/env bash
# sim/vdp/run.sh [frames] : GHDL run of the VDP wrapper; writes build/vdp/frame.txt and frame.png
set -euo pipefail
export PATH=/c/msys64/ucrt64/bin:$PATH
ROOT=$(cd "$(dirname "$0")/../.." && pwd); O=$ROOT/build/vdp; mkdir -p "$O"; cd "$O"
V=$ROOT/src/vdp18
ghdl -a --std=08 -frelaxed "$V/vdp18_pack-p.vhd" "$V/vdp18_col_pack-p.vhd" "$V"/vdp18_addr_mux.vhd "$V"/vdp18_clk_gen.vhd \
  "$V"/vdp18_col_mux.vhd "$V"/vdp18_cpuio.vhd "$V"/vdp18_ctrl.vhd "$V"/vdp18_hor_vert.vhd "$V"/vdp18_pattern.vhd \
  "$V"/vdp18_sprite.vhd "$V"/vdp18_core.vhd "$ROOT/src/coleco/coleco_vdp.vhd" "$ROOT/sim/vdp/tb_vdp.vhd"
ghdl -e --std=08 -frelaxed tb_vdp
ghdl -r --std=08 -frelaxed tb_vdp -gframes=${1:-4} --stop-time=2000ms
py -I "$ROOT/sim/vdp/render.py" frame.txt frame.ppm
py -I "$ROOT/sim/vdp/topng.py" frame.ppm frame.png

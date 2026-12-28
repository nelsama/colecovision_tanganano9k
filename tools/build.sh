#!/usr/bin/env bash
# tools/build.sh [pnr|syn]   Gowin command-line build into build/<mode>
#   pnr  full build, bitstream build/pnr/impl/pnr/coleco_top.fs
#   syn  coleco_sys netlist only (for sim/run_sys.sh)
set -euo pipefail
GW_SH=${GW_SH:-/c/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe}
ROOT=$(cd "$(dirname "$0")/.." && pwd); W=$(cd "$ROOT" && pwd -W); MODE=${1:-pnr}
OUT=$ROOT/build/$MODE; mkdir -p "$OUT"; cd "$OUT"
{
  echo "set_device GW1NR-LV9QN88PC6/I5 -device_version C"
  for f in T80_Pack T80_ALU T80_MCode T80_Reg T80 T80sed; do echo "add_file -type vhdl {$W/src/cpu/$f.vhd}"; done
  for f in "$W"/src/coleco/*.v "$W/src/board/coleco_sys.v" "$W/src/board/coleco2hdmi.v" "$W/src/board/hdmi_audio.v"; do echo "add_file -type verilog {$f}"; done
  for f in vdp18_pack-p vdp18_col_pack-p vdp18_addr_mux vdp18_clk_gen vdp18_col_mux vdp18_cpuio vdp18_ctrl vdp18_hor_vert vdp18_pattern vdp18_sprite vdp18_core; do echo "add_file -type vhdl {$W/src/vdp18/$f.vhd}"; done
  echo "add_file -type vhdl {$W/src/coleco/coleco_vdp.vhd}"
  echo "set_option -verilog_std sysv2017"
  echo "set_option -include_path {$W/src/board}"
  if [ "$MODE" = pnr ]; then
    echo "add_file -type verilog {$W/src/board/coleco_psport.v}"
    echo "add_file -type verilog {$W/src/board/genesis_pad.v}"
    echo "add_file -type verilog {$W/src/board/coleco_pad.v}"
    echo "add_file -type verilog {$W/src/board/coleco_top.v}"
    for f in "$W"/src/board/hdmi/*.vhd "$W"/src/memory/*.vhd; do echo "add_file -type vhdl {$f}"; done
    echo "add_file -type cst {$W/src/board/coleco_tn9k.cst}"
    echo "add_file -type sdc {$W/src/board/coleco_tn9k.sdc}"
    echo "set_option -top_module coleco_top"
    echo "set_option -output_base_name coleco_top"
    echo "set_option -use_sspi_as_gpio 1"
    echo "set_option -use_mspi_as_gpio 1"
    echo "set_option -timing_driven 1"
    echo "set_option -place_option 1"
    echo "set_option -route_option 1"
    echo "run all"
  else
    echo "set_option -top_module coleco_sys"
    echo "set_option -output_base_name coleco_sys"
    echo "set_option -disable_io_insertion 1"
    echo "run syn"
  fi
} > b.tcl
"$GW_SH" b.tcl > out.log 2>&1 || true
grep -E 'ERROR' out.log || true
tail -1 out.log
if [ -f impl/pnr/coleco_top.rpt.txt ]; then
  grep -E '^ +(Logic|Register|BSRAM|CLS|rPLL) ' impl/pnr/coleco_top.rpt.txt || true
fi
if [ -f impl/pnr/coleco_top_tr_content.html ] && [ "$MODE" = pnr ]; then
  grep -A1 'Violated Endpoints' impl/pnr/coleco_top_tr_content.html | sed 's/<[^>]*>/ /g' | tr -d '\n-'; echo
fi

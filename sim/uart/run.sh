#!/usr/bin/env bash
# sim/uart/run.sh : Verilator test of coleco_uart (small clock so it is fast)
set -euo pipefail
export PATH=/c/msys64/ucrt64/bin:$PATH
ROOT=$(cd "$(dirname "$0")/../.." && pwd); W=$(cd "$ROOT" && pwd -W); O=$ROOT/build/uart
export VERILATOR_ROOT=C:/msys64/ucrt64/share/verilator
V=C:/msys64/ucrt64/share/verilator/include
verilator_bin --cc --exe -Wno-fatal -GCLK_HZ=1152000 -GBAUD=115200 -GHOLD_MS=5 -GHOLD_K_MS=5 "$W/src/board/coleco_uart.v" \
  --top-module coleco_uart "$W/sim/uart/tb.cpp" -Mdir "$W/build/uart" > "$O.log" 2>&1 || { tail "$O.log"; exit 1; }
cd "$O"
g++ -O1 -I. -I$V -I$V/vltstd -DVERILATOR=1 -DVM_COVERAGE=0 -DVM_SC=0 -DVM_TIMING=0 -DVM_TRACE=0 -DVM_TRACE_FST=0 \
  -DVM_TRACE_VCD=0 -DVM_VPI=0 -faligned-new -w -o tb.exe "$W/sim/uart/tb.cpp" Vcoleco_uart__ALL.cpp $V/verilated.cpp $V/verilated_threads.cpp
./tb.exe

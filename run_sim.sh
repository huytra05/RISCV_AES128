#!/bin/sh
# ============================================================================
# run_sim.sh - Mo phong he thong RISCV_AES128_FPGA bang Icarus Verilog
#
#   sh run_sim.sh              (mac dinh = --quick: kiem tra nhanh)
#   sh run_sim.sh --quick      (13 unit + system + top board BIT=16 + NIST KAT/OpenSSL + core)
#   sh run_sim.sh --full       (toan bo --quick + NIST MCT 400x1000 + top board BIT=868)
#
#   Log luu trong: sim_out/<ten>.log
# ============================================================================
set -u
MODE="quick"
if [ "${1:-}" = "--full" ]; then
    MODE="full"
elif [ "${1:-}" = "--quick" ] || [ -z "${1:-}" ]; then
    MODE="quick"
else
    echo "Cach dung: sh run_sim.sh [--quick | --full]"
    exit 1
fi

ROOT=$(cd "$(dirname "$0")" && pwd)
if [ -z "${IV:-}" ]; then
    if command -v iverilog >/dev/null 2>&1; then IV=$(dirname "$(command -v iverilog)"); else IV=C:/iverilog/bin; fi
fi
[ -x "$IV/iverilog" ] || [ -x "$IV/iverilog.exe" ] || { echo "[LOI] khong tim thay iverilog (dat IV=...)"; exit 1; }
echo "Icarus: $("$IV/iverilog" -V 2>&1 | head -1)  [mode=$MODE]"
OUT="$ROOT/sim_out"; rm -rf "$OUT"; mkdir -p "$OUT"
RTL=$(ls "$ROOT"/rtl/*.v | grep -v "RISCV_ArtyA7_uart.v$")
TOPRTL="$ROOT/rtl/RISCV_ArtyA7_uart.v"
D="$ROOT/tb/data"

npass=0; nfail=0
ok()  { printf "  PASS  %s\n" "$1"; npass=$((npass+1)); }
bad() { printf "  FAIL  %s   (xem %s)\n" "$1" "$2"; nfail=$((nfail+1)); }
judge() {
    if grep -qE "TAT CA( TEST)? PASS" "$2" &&
       ! grep -qE "^ *\[?(FAIL|LOI)\]?|CO [0-9]+ (TEST FAIL|LOI)|CO LOI|TIMEOUT" "$2"; then ok "$1"; else bad "$1" "$2"; fi
}
sim() {     # $1 = file tb, $2 = log, $3 = extra RTL, $4 = extra iverilog flags, $5.. = plusargs
    tb=$1; log=$2; extra=$3; ivflags=$4; shift 4
    top=$(basename "$tb" .v)
    if ! "$IV/iverilog" -g2012 -Wno-timescale $ivflags -o "$OUT/$top.vvp" -s "$top" "$tb" $RTL $extra >"$log" 2>&1; then
        echo "[LOI] bien dich that bai" >>"$log"; return
    fi
    (cd "$OUT" && "$IV/vvp" -n "$OUT/$top.vvp" "$@" >>"$log" 2>&1)
}

echo "=== 1. UNIT ==="
for tb in "$ROOT"/tb/unit/*.v; do
    n=$(basename "$tb" .v); sim "$tb" "$OUT/$n.log" "" ""; judge "$n" "$OUT/$n.log"
done

echo "=== 2. SYSTEM ==="
sim "$ROOT/tb/system/tb_uart_loader.v" "$OUT/tb_uart_loader.log" "$TOPRTL" ""
judge "tb_uart_loader (RISCV_ArtyA7_uart + BTN1)" "$OUT/tb_uart_loader.log"

P="$D/prog_uart_demo"
sim "$ROOT/tb/system/tb_uart_pipeline.v" "$OUT/tb_uart_pipeline.log" "" "" +IMEM="$P/imem.hex" +DMEM="$P/dmem.hex"
if grep -q "main() tra ve 5050" "$OUT/tb_uart_pipeline.log" && ! grep -q "\[LOI\]" "$OUT/tb_uart_pipeline.log"
then ok "tb_uart_pipeline (uart_demo.c)"; else bad "tb_uart_pipeline (uart_demo.c)" "$OUT/tb_uart_pipeline.log"; fi

P="$D/prog_aes_hw_test"
sim "$ROOT/tb/system/tb_aes_pipeline.v" "$OUT/tb_aes_pipeline.log" "" "" +IMEM="$P/imem.hex" +DMEM="$P/dmem.hex" +EXPECT=1
judge "tb_aes_pipeline (aes_hw_test.c)" "$OUT/tb_aes_pipeline.log"

sim "$ROOT/tb/system/tb_board_flow.v" "$OUT/tb_board_flow.log" "$TOPRTL" "" +HEX="$P/imem_board.hex"
judge "tb_board_flow (nap aes_hw_test qua UART)" "$OUT/tb_board_flow.log"

sim "$ROOT/tb/system/tb_board_uart_full.v" "$OUT/tb_board_uart_full_16.log" "$TOPRTL" "-Ptb_board_uart_full.BIT=16"
judge "tb_board_uart_full (TC01..TC11, BIT=16)" "$OUT/tb_board_uart_full_16.log"

for v in nist_kat openssl_ref; do
    sim "$ROOT/tb/system/tb_aes_vectors.v" "$OUT/aes_$v.log" "" "" +VEC="$D/aes_vectors/$v.vec"
    judge "tb_aes_vectors ($v)" "$OUT/aes_$v.log"
done

P="$D/prog_aes_bench"
sim "$ROOT/tb/system/tb_aes_bench.v" "$OUT/tb_aes_bench.log" "" "" +IMEM="$P/imem.hex" +DMEM="$P/dmem.hex"
judge "tb_aes_bench (SW vs HW ECB)" "$OUT/tb_aes_bench.log"

sim "$ROOT/tb/system/tb_aes_edge.v" "$OUT/tb_aes_edge.log" "" ""
judge "tb_aes_edge (KEY_READY, gop co, CTR wrap, sync rst)" "$OUT/tb_aes_edge.log"

sim "$ROOT/tb/system/tb_imem_overflow.v" "$OUT/tb_imem_overflow.log" "$TOPRTL" ""
judge "tb_imem_overflow (chan tran 1024 tu IMEM)" "$OUT/tb_imem_overflow.log"

if [ "$MODE" = "full" ]; then
    echo "=== 2B. FULL REGRESSION (NIST MCT + UART 868 cycles/bit) ==="
    sim "$ROOT/tb/system/tb_aes_vectors.v" "$OUT/aes_nist_mct.log" "" "" +VEC="$D/aes_vectors/nist_mct.vec"
    judge "tb_aes_vectors (nist_mct 400x1000)" "$OUT/aes_nist_mct.log"

    sim "$ROOT/tb/system/tb_board_uart_full.v" "$OUT/tb_board_uart_full_868.log" "$TOPRTL" "-Ptb_board_uart_full.BIT=868"
    judge "tb_board_uart_full (TC08, BIT=868)" "$OUT/tb_board_uart_full_868.log"
fi

echo "=== 3. CORE ==="
sim "$ROOT/tb/core/tb_RISCV_pipeline.v" "$OUT/tb_RISCV_pipeline.log" "$ROOT/tb/core/RISCV_PIPELINE.v" ""
judge "tb_RISCV_pipeline" "$OUT/tb_RISCV_pipeline.log"

echo "================================"
echo "  TONG ($MODE): $npass PASS, $nfail FAIL"
echo "================================"
[ $nfail -eq 0 ]

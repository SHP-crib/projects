#!/bin/sh
# Runs every testbench with Icarus Verilog. Usage: ./run_tests.sh
set -e
cd "$(dirname "$0")"
mkdir -p build
R=rtl
run() {
    name=$1; shift
    echo "##### $name"
    iverilog -Wall -o build/$name.vvp tb/$name.v "$@"
    (cd build && vvp -n $name.vvp) | grep -v -e VCD -e '\$finish'
}
run tb_clk_div   $R/clk_div.v
run tb_sync_fifo $R/sync_fifo.v
run tb_spi_shift $R/clk_div.v $R/spi_shift.v
run tb_spi_top   $R/clk_div.v $R/sync_fifo.v $R/spi_shift.v $R/spi_fsm.v $R/spi_top.v

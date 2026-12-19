# Non-project Vivado build for the Basys 3 SPI loopback test.
# From this folder:  vivado -mode batch -source build.tcl
# Output: build/fpga_top.bit plus utilization and timing reports.
set here [file dirname [file normalize [info script]]]
set rtl  [file normalize "$here/../../rtl"]
set out  "$here/build"
file mkdir $out

read_verilog [list \
    $rtl/clk_div.v $rtl/sync_fifo.v $rtl/spi_shift.v \
    $rtl/spi_fsm.v $rtl/spi_top.v $here/fpga_top.v]
read_xdc $here/basys3.xdc

synth_design -top fpga_top -part xc7a35tcpg236-1
opt_design
place_design
route_design

report_utilization    -file $out/utilization.rpt
report_timing_summary -file $out/timing.rpt
write_bitstream -force $out/fpga_top.bit
puts "Bitstream: $out/fpga_top.bit"

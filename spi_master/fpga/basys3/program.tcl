# Loads build/fpga_top.bit into the Basys 3 over USB (lost at power-off).
# From this folder:  vivado -mode batch -source program.tcl
set bit [file normalize "[file dirname [info script]]/build/fpga_top.bit"]
open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
current_hw_device $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
puts "Programmed $dev with $bit"
close_hw_manager

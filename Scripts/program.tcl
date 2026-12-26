# Programs the PL over JTAG (USB PROG UART, J8) and prints the VIO status.
# vivado -mode batch -source Scripts/program.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
set out  [file join $root Output]

open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7z020*] 0]
if {$dev eq ""} { error "No xc7z020 device found on JTAG" }
current_hw_device $dev
set_property PROGRAM.FILE [file join $out pynq_z2_top.bit] $dev
set_property PROBES.FILE  [file join $out pynq_z2_top.ltx] $dev
set_property FULL_PROBES.FILE [file join $out pynq_z2_top.ltx] $dev
program_hw_devices $dev
refresh_hw_device $dev

set vio [get_hw_vios -of_objects $dev]
refresh_hw_vio $vio
foreach p [get_hw_probes -of_objects $vio -filter {TYPE == vio_input}] {
  puts "[get_property NAME $p] = [get_property INPUT_VALUE $p]"
}
close_hw_manager

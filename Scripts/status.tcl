# Prints the live VIO status of a programmed board.
# vivado -mode batch -source Scripts/status.tcl
set out [file join [file dirname [file normalize [info script]]] .. Output]

open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7z020*] 0]
if {$dev eq ""} { error "No xc7z020 device found on JTAG" }
current_hw_device $dev
set_property PROBES.FILE      [file join $out pynq_z2_top.ltx] $dev
set_property FULL_PROBES.FILE [file join $out pynq_z2_top.ltx] $dev
refresh_hw_device $dev

# The frame counter must keep growing by about 60 per second
set vio [get_hw_vios -of_objects $dev]
for {set i 0} {$i < 20} {incr i} {
  refresh_hw_vio $vio
  set line [clock milliseconds]
  foreach p [get_hw_probes -of_objects $vio -filter {TYPE == vio_input}] {
    append line "  [get_property NAME $p]=[get_property INPUT_VALUE $p]"
  }
  puts $line
  after 500
}
close_hw_manager

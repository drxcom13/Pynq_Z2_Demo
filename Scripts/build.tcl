# Synthesis, implementation, bitstream and PS init script to Output, reports to Doc/reports.
# vivado -mode batch -source Scripts/build.tcl [-tclargs C:/working/folder]
set root [file normalize [file join [file dirname [info script]] ..]]
set work [expr {$argc > 0 ? [file normalize [lindex $argv 0]] : [file join $root Work_Dir]}]
open_project [file join $work Pynq_Z2_Demo.xpr]

foreach r [get_runs -filter {IS_SYNTHESIS}] { reset_run $r }
launch_runs impl_1 -to_step write_bitstream -jobs 2
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
  error "Build failed: [get_property STATUS [get_runs impl_1]]"
}

open_run impl_1
set rep [file join $root Doc reports]
file mkdir $rep
report_timing_summary -file [file join $rep timing.rpt]
report_utilization    -file [file join $rep utilization.rpt]
report_drc            -file [file join $rep drc.rpt]
report_cdc -details   -file [file join $rep cdc.rpt]

set wns [get_property SLACK [get_timing_paths -setup]]
set whs [get_property SLACK [get_timing_paths -hold]]
puts "WNS = $wns ns, WHS = $whs ns"
if {$wns < 0 || $whs < 0} { error "Timing not met" }

set out [file join $root Output]
file mkdir $out
foreach ext {bit ltx} {
  file copy -force [file join [get_property DIRECTORY [get_runs impl_1]] pynq_z2_top.$ext] $out
}
file copy -force [lindex [glob -directory [file join $work Pynq_Z2_Demo.gen sources_1 bd ps_system ip] */ps7_init.tcl] 0] $out
puts "BITSTREAM: [file join $out pynq_z2_top.bit]"

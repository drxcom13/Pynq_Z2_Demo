# Starts the PS clocks and programs the PL over JTAG (USB PROG UART, J8).
# Run with XSCT from Vitis: xsct.bat Scripts/program.tcl
set out [file join [file dirname [file normalize [info script]]] .. Output]

connect -url tcp:127.0.0.1:3121
targets -set -nocase -filter {name =~ "APU*"}
rst -system
after 1000
source [file join $out ps7_init.tcl]
ps7_init

targets -set -nocase -filter {name =~ "xc7z020*"}
fpga -file [file join $out pynq_z2_top.bit]

# Opens the PS-PL level shifters, so the PS clock reaches the PL
targets -set -nocase -filter {name =~ "APU*"}
ps7_post_config
disconnect
puts "PROGRAMMED"

# Recreates the Pynq_Z2_Demo.xpr project from sources.
# vivado -mode batch -source Scripts/create_project.tcl [-tclargs C:/working/folder]
# Without an argument the project goes to Work_Dir. Build outside OneDrive (see README).
set root [file normalize [file join [file dirname [info script]] ..]]
set name Pynq_Z2_Demo
set work [expr {$argc > 0 ? [file normalize [lindex $argv 0]] : [file join $root Work_Dir]}]

# OneDrive can lock files for a moment, so retry deleting the old project
foreach d [glob -nocomplain -directory $work $name.*] {
  for {set i 0} {$i < 10 && [catch {file delete -force $d}]} {incr i} { after 2000 }
}
create_project -force $name $work -part xc7z020clg400-1
if {![llength [get_board_parts -quiet tul.com.tw:pynq-z2:part0:1.0]]} {
  error "PYNQ-Z2 board files are not installed in Vivado (tul.com.tw:pynq-z2:part0:1.0)"
}
set_property board_part tul.com.tw:pynq-z2:part0:1.0 [current_project]
set_property target_language VHDL [current_project]
set_property simulator_language Mixed [current_project]

add_files -norecurse [glob -directory [file join $root RTL] *.vhd]
add_files -fileset constrs_1 -norecurse [glob [file join $root Constraints]/*.xdc]
set_property -dict {USED_IN_SYNTHESIS false PROCESSING_ORDER LATE} [get_files clock_crossing.xdc]
add_files -fileset sim_1 -norecurse [glob -directory [file join $root Testbenches] *.vhd]
set_property file_type {VHDL 2008} [get_files {tb_top.vhd tb_edid.vhd tb_hdmi_in.vhd tb_camera.vhd}]
set_property top pynq_z2_top [current_fileset]
set_property top tb_top [get_filesets sim_1]
set_property -name xsim.simulate.runtime -value all -objects [get_filesets sim_1]

# Processing system with the board preset, used as the 100 MHz and 200 MHz clock source
create_bd_design ps_system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps7]
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
  -config {make_external "FIXED_IO, DDR" apply_board_preset "1"} $ps
set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 0 CONFIG.PCW_EN_CLK0_PORT 1 \
  CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ 100 \
  CONFIG.PCW_EN_CLK1_PORT 1 CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ 200] $ps
create_bd_port -dir O -type clk clk_100
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] [get_bd_ports clk_100]
create_bd_port -dir O -type clk clk_200
connect_bd_net [get_bd_pins ps7/FCLK_CLK1] [get_bd_ports clk_200]
validate_bd_design
save_bd_design
set bd [get_files ps_system.bd]
generate_target all $bd
add_files -norecurse [list [make_wrapper -files $bd -top]]

# VIO: live status and control from Vivado
create_ip -name vio -vendor xilinx.com -library ip -module_name vio_debug
set_property -dict [list \
  CONFIG.C_NUM_PROBE_IN 19 CONFIG.C_NUM_PROBE_OUT 10 \
  CONFIG.C_PROBE_IN0_WIDTH 1 CONFIG.C_PROBE_IN1_WIDTH 1 CONFIG.C_PROBE_IN2_WIDTH 2 \
  CONFIG.C_PROBE_IN3_WIDTH 3 CONFIG.C_PROBE_IN4_WIDTH 1 CONFIG.C_PROBE_IN5_WIDTH 16 \
  CONFIG.C_PROBE_IN6_WIDTH 7 CONFIG.C_PROBE_IN7_WIDTH 12 CONFIG.C_PROBE_IN8_WIDTH 12 \
  CONFIG.C_PROBE_IN9_WIDTH 15 CONFIG.C_PROBE_IN10_WIDTH 18 CONFIG.C_PROBE_IN11_WIDTH 16 \
  CONFIG.C_PROBE_IN12_WIDTH 4 CONFIG.C_PROBE_IN13_WIDTH 16 CONFIG.C_PROBE_IN14_WIDTH 12 \
  CONFIG.C_PROBE_IN15_WIDTH 12 CONFIG.C_PROBE_IN16_WIDTH 8 CONFIG.C_PROBE_IN17_WIDTH 16 \
  CONFIG.C_PROBE_IN18_WIDTH 11 \
  CONFIG.C_PROBE_OUT7_WIDTH 1 CONFIG.C_PROBE_OUT8_WIDTH 1 CONFIG.C_PROBE_OUT9_WIDTH 1 \
  CONFIG.C_PROBE_OUT5_WIDTH 1 CONFIG.C_PROBE_OUT6_WIDTH 1 \
  CONFIG.C_PROBE_OUT0_WIDTH 2 CONFIG.C_PROBE_OUT1_WIDTH 1 CONFIG.C_PROBE_OUT2_WIDTH 3 \
  CONFIG.C_PROBE_OUT3_WIDTH 1 CONFIG.C_PROBE_OUT4_WIDTH 4] [get_ips vio_debug]

# ILA: video signal analyser, 4096 samples (more than 2 lines)
create_ip -name ila -vendor xilinx.com -library ip -module_name ila_video
set_property -dict [list \
  CONFIG.C_NUM_OF_PROBES 8 CONFIG.C_DATA_DEPTH 4096 \
  CONFIG.C_PROBE0_WIDTH 11 CONFIG.C_PROBE1_WIDTH 11 CONFIG.C_PROBE2_WIDTH 1 \
  CONFIG.C_PROBE3_WIDTH 1 CONFIG.C_PROBE4_WIDTH 1 CONFIG.C_PROBE5_WIDTH 24 \
  CONFIG.C_PROBE6_WIDTH 2 CONFIG.C_PROBE7_WIDTH 1] [get_ips ila_video]

generate_target all [get_ips {vio_debug ila_video}]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "PROJECT: [file join $work $name.xpr]"

## Pins from PYNQ-Z2 v1.0.xdc, port names as in the vendor file

## Buttons BTN0, BTN1
set_property -dict { PACKAGE_PIN D19 IOSTANDARD LVCMOS33 } [get_ports {btn[0]}]
set_property -dict { PACKAGE_PIN D20 IOSTANDARD LVCMOS33 } [get_ports {btn[1]}]

## LEDs LD0..LD3
set_property -dict { PACKAGE_PIN R14 IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN P14 IOSTANDARD LVCMOS33 } [get_ports {led[1]}]
set_property -dict { PACKAGE_PIN N16 IOSTANDARD LVCMOS33 } [get_ports {led[2]}]
set_property -dict { PACKAGE_PIN M14 IOSTANDARD LVCMOS33 } [get_ports {led[3]}]

## RGB LEDs LD4, LD5
set_property -dict { PACKAGE_PIN N15 IOSTANDARD LVCMOS33 } [get_ports led4_r]
set_property -dict { PACKAGE_PIN G17 IOSTANDARD LVCMOS33 } [get_ports led4_g]
set_property -dict { PACKAGE_PIN L15 IOSTANDARD LVCMOS33 } [get_ports led4_b]
set_property -dict { PACKAGE_PIN M15 IOSTANDARD LVCMOS33 } [get_ports led5_r]
set_property -dict { PACKAGE_PIN L14 IOSTANDARD LVCMOS33 } [get_ports led5_g]
set_property -dict { PACKAGE_PIN G14 IOSTANDARD LVCMOS33 } [get_ports led5_b]

## HDMI TX (connector J11)
set_property -dict { PACKAGE_PIN L16 IOSTANDARD TMDS_33 } [get_ports hdmi_tx_clk_p]
set_property -dict { PACKAGE_PIN L17 IOSTANDARD TMDS_33 } [get_ports hdmi_tx_clk_n]
set_property -dict { PACKAGE_PIN K17 IOSTANDARD TMDS_33 } [get_ports {hdmi_tx_d_p[0]}]
set_property -dict { PACKAGE_PIN K18 IOSTANDARD TMDS_33 } [get_ports {hdmi_tx_d_n[0]}]
set_property -dict { PACKAGE_PIN K19 IOSTANDARD TMDS_33 } [get_ports {hdmi_tx_d_p[1]}]
set_property -dict { PACKAGE_PIN J19 IOSTANDARD TMDS_33 } [get_ports {hdmi_tx_d_n[1]}]
set_property -dict { PACKAGE_PIN J18 IOSTANDARD TMDS_33 } [get_ports {hdmi_tx_d_p[2]}]
set_property -dict { PACKAGE_PIN H18 IOSTANDARD TMDS_33 } [get_ports {hdmi_tx_d_n[2]}]
set_property -dict { PACKAGE_PIN R19 IOSTANDARD LVCMOS33 } [get_ports hdmi_tx_hpdn]

## HDMI RX (connector J10)
set_property -dict { PACKAGE_PIN N18 IOSTANDARD TMDS_33 } [get_ports hdmi_rx_clk_p]
set_property -dict { PACKAGE_PIN P19 IOSTANDARD TMDS_33 } [get_ports hdmi_rx_clk_n]
set_property -dict { PACKAGE_PIN V20 IOSTANDARD TMDS_33 } [get_ports {hdmi_rx_d_p[0]}]
set_property -dict { PACKAGE_PIN W20 IOSTANDARD TMDS_33 } [get_ports {hdmi_rx_d_n[0]}]
set_property -dict { PACKAGE_PIN T20 IOSTANDARD TMDS_33 } [get_ports {hdmi_rx_d_p[1]}]
set_property -dict { PACKAGE_PIN U20 IOSTANDARD TMDS_33 } [get_ports {hdmi_rx_d_n[1]}]
set_property -dict { PACKAGE_PIN N20 IOSTANDARD TMDS_33 } [get_ports {hdmi_rx_d_p[2]}]
set_property -dict { PACKAGE_PIN P20 IOSTANDARD TMDS_33 } [get_ports {hdmi_rx_d_n[2]}]
set_property -dict { PACKAGE_PIN T19 IOSTANDARD LVCMOS33 } [get_ports hdmi_rx_hpd]
set_property -dict { PACKAGE_PIN U14 IOSTANDARD LVCMOS33 } [get_ports hdmi_rx_scl]
set_property -dict { PACKAGE_PIN U15 IOSTANDARD LVCMOS33 } [get_ports hdmi_rx_sda]

## OV7670 camera on the Raspberry Pi header. U19, W18, W19, Y16, Y18 and Y19 are shared
## with PMOD A, so PMOD A must stay empty.
set_property -dict { PACKAGE_PIN W19 IOSTANDARD LVCMOS33 DRIVE 8 SLEW SLOW } [get_ports cam_scl]
set_property -dict { PACKAGE_PIN W18 IOSTANDARD LVCMOS33 PULLUP TRUE } [get_ports cam_sda]
set_property -dict { PACKAGE_PIN Y6 IOSTANDARD LVCMOS33 DRIVE 8 SLEW SLOW } [get_ports cam_xclk]
set_property -dict { PACKAGE_PIN W10 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports cam_pclk]
set_property -dict { PACKAGE_PIN V6 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports cam_vsync]
set_property -dict { PACKAGE_PIN Y18 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports cam_href]
set_property -dict { PACKAGE_PIN V10 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[7]}]
set_property -dict { PACKAGE_PIN V8 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[6]}]
set_property -dict { PACKAGE_PIN U19 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[5]}]
set_property -dict { PACKAGE_PIN F19 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[4]}]
set_property -dict { PACKAGE_PIN Y19 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[3]}]
set_property -dict { PACKAGE_PIN Y16 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[2]}]
set_property -dict { PACKAGE_PIN B20 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[1]}]
set_property -dict { PACKAGE_PIN W8 IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports {cam_d[0]}]

## Slide switches SW0 and SW1
set_property -dict { PACKAGE_PIN M20 IOSTANDARD LVCMOS33 } [get_ports sw]
set_property -dict { PACKAGE_PIN M19 IOSTANDARD LVCMOS33 } [get_ports sw_cam]

## HDMI input clock at 720p60. The sampling point is found at run time.
create_clock -name hdmi_rx_clk -period 13.468 [get_ports hdmi_rx_clk_p]
set_false_path -from [get_ports {hdmi_rx_d_p[*]}]

## Slow signals, asynchronous to the clock
set_false_path -from [get_ports {btn[*] sw sw_cam cam_sda cam_pclk cam_vsync cam_href cam_d[*] hdmi_tx_hpdn hdmi_rx_scl hdmi_rx_sda}]
set_false_path -to   [get_ports {led[*] led4_* led5_* hdmi_rx_hpd hdmi_rx_sda cam_scl cam_sda cam_xclk}]

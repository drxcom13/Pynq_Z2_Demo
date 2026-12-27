## Used in implementation only: the PS clocks do not exist yet during synthesis

## Internal clocks, HDMI input clocks and the delay reference are unrelated
set_clock_groups -asynchronous \
  -group [get_clocks -include_generated_clocks clk_fpga_0] \
  -group [get_clocks -include_generated_clocks hdmi_rx_clk] \
  -group [get_clocks clk_fpga_1]

## The output clock is switched while the output is held in reset
set_false_path -to [get_pins {u_core/u_tx_clk/u_pix/S0 u_core/u_tx_clk/u_pix/S1 u_core/u_tx_clk/u_x5/S0 u_core/u_tx_clk/u_x5/S1}]

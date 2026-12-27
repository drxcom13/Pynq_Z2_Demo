-- 1:10 DDR deserializer (ISERDESE2 pair) with adjustable input delay.
-- One delay tap is about 78 ps with the 200 MHz IDELAYCTRL reference.
library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

entity tmds_deserializer is
  port (
    clk_pix  : in  std_logic;
    clk_x5   : in  std_logic;
    rst      : in  std_logic;
    d_p      : in  std_logic;
    d_n      : in  std_logic;
    tap      : in  std_logic_vector(4 downto 0);
    tap_load : in  std_logic;
    q        : out std_logic_vector(9 downto 0) -- bit 0 was received first
  );
end entity;

architecture rtl of tmds_deserializer is
  signal d_ibuf, d_dly, sh1, sh2, clk_x5_n : std_logic;
begin

  clk_x5_n <= not clk_x5;

  u_ibuf : IBUFDS
    generic map (IOSTANDARD => "TMDS_33")
    port map (I => d_p, IB => d_n, O => d_ibuf);

  u_delay : IDELAYE2
    generic map (
      CINVCTRL_SEL => "FALSE", DELAY_SRC => "IDATAIN", HIGH_PERFORMANCE_MODE => "TRUE",
      IDELAY_TYPE => "VAR_LOAD", IDELAY_VALUE => 0, PIPE_SEL => "FALSE",
      REFCLK_FREQUENCY => 200.0, SIGNAL_PATTERN => "DATA")
    port map (
      C => clk_pix, CE => '0', INC => '0', LD => tap_load, LDPIPEEN => '0', REGRST => '0',
      CINVCTRL => '0', CNTVALUEIN => tap, CNTVALUEOUT => open,
      DATAIN => '0', IDATAIN => d_ibuf, DATAOUT => d_dly);

  u_master : ISERDESE2
    generic map (
      DATA_RATE => "DDR", DATA_WIDTH => 10, INTERFACE_TYPE => "NETWORKING",
      IOBDELAY => "IFD", NUM_CE => 1, SERDES_MODE => "MASTER")
    port map (
      CLK => clk_x5, CLKB => clk_x5_n, CLKDIV => clk_pix, CLKDIVP => '0', RST => rst,
      CE1 => '1', CE2 => '1', BITSLIP => '0', D => '0', DDLY => d_dly,
      DYNCLKDIVSEL => '0', DYNCLKSEL => '0', OCLK => '0', OCLKB => '0', OFB => '0', O => open,
      Q1 => q(9), Q2 => q(8), Q3 => q(7), Q4 => q(6),
      Q5 => q(5), Q6 => q(4), Q7 => q(3), Q8 => q(2),
      SHIFTIN1 => '0', SHIFTIN2 => '0', SHIFTOUT1 => sh1, SHIFTOUT2 => sh2);

  u_slave : ISERDESE2
    generic map (
      DATA_RATE => "DDR", DATA_WIDTH => 10, INTERFACE_TYPE => "NETWORKING",
      IOBDELAY => "IFD", NUM_CE => 1, SERDES_MODE => "SLAVE")
    port map (
      CLK => clk_x5, CLKB => clk_x5_n, CLKDIV => clk_pix, CLKDIVP => '0', RST => rst,
      CE1 => '1', CE2 => '1', BITSLIP => '0', D => '0', DDLY => '0',
      DYNCLKDIVSEL => '0', DYNCLKSEL => '0', OCLK => '0', OCLKB => '0', OFB => '0', O => open,
      Q1 => open, Q2 => open, Q3 => q(1), Q4 => q(0),
      Q5 => open, Q6 => open, Q7 => open, Q8 => open,
      SHIFTIN1 => sh1, SHIFTIN2 => sh2, SHIFTOUT1 => open, SHIFTOUT2 => open);

end architecture;

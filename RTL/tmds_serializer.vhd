-- 10:1 DDR serializer (OSERDESE2 pair) with TMDS_33 differential output.
library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

entity tmds_serializer is
  port (
    clk_pix : in  std_logic;
    clk_x5  : in  std_logic;
    rst     : in  std_logic;
    d       : in  std_logic_vector(9 downto 0);
    q_p     : out std_logic;
    q_n     : out std_logic
  );
end entity;

architecture rtl of tmds_serializer is
  signal sh1, sh2, oq : std_logic;
begin

  u_master : OSERDESE2
    generic map (
      DATA_RATE_OQ => "DDR", DATA_RATE_TQ => "SDR", DATA_WIDTH => 10,
      SERDES_MODE  => "MASTER", TRISTATE_WIDTH => 1,
      TBYTE_CTL    => "FALSE", TBYTE_SRC => "FALSE")
    port map (
      CLK => clk_x5, CLKDIV => clk_pix, RST => rst, OCE => '1', TCE => '0',
      D1 => d(0), D2 => d(1), D3 => d(2), D4 => d(3),
      D5 => d(4), D6 => d(5), D7 => d(6), D8 => d(7),
      SHIFTIN1 => sh1, SHIFTIN2 => sh2, SHIFTOUT1 => open, SHIFTOUT2 => open,
      T1 => '0', T2 => '0', T3 => '0', T4 => '0', TBYTEIN => '0',
      OQ => oq, OFB => open, TQ => open, TFB => open, TBYTEOUT => open);

  u_slave : OSERDESE2
    generic map (
      DATA_RATE_OQ => "DDR", DATA_RATE_TQ => "SDR", DATA_WIDTH => 10,
      SERDES_MODE  => "SLAVE", TRISTATE_WIDTH => 1,
      TBYTE_CTL    => "FALSE", TBYTE_SRC => "FALSE")
    port map (
      CLK => clk_x5, CLKDIV => clk_pix, RST => rst, OCE => '1', TCE => '0',
      D1 => '0', D2 => '0', D3 => d(8), D4 => d(9),
      D5 => '0', D6 => '0', D7 => '0', D8 => '0',
      SHIFTIN1 => '0', SHIFTIN2 => '0', SHIFTOUT1 => sh1, SHIFTOUT2 => sh2,
      T1 => '0', T2 => '0', T3 => '0', T4 => '0', TBYTEIN => '0',
      OQ => open, OFB => open, TQ => open, TFB => open, TBYTEOUT => open);

  u_obuf : OBUFDS
    generic map (IOSTANDARD => "TMDS_33")
    port map (I => oq, O => q_p, OB => q_n);

end architecture;

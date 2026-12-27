-- HDMI input clocking: TMDS clock -> pixel clock and 5x clock.
-- VCO = TMDS clock * 10 (742.5 MHz at 720p60). The MMCM is reset again and
-- again while it is not locked, so it recovers when a source is plugged in.
library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

entity hdmi_rx_clk is
  generic (G_RETRY : positive := 742500); -- clk_sys cycles between MMCM resets (10 ms)
  port (
    clk_sys  : in  std_logic; -- free-running clock
    clk_p    : in  std_logic;
    clk_n    : in  std_logic;
    clk_raw  : out std_logic; -- TMDS clock before the MMCM, for measurement
    clk_pix  : out std_logic; -- to logic and deserializers
    clk_x5   : out std_logic; -- to deserializers
    pix_mmcm : out std_logic; -- unbuffered, for the output clock multiplexer
    x5_mmcm  : out std_logic;
    locked   : out std_logic
  );
end entity;

architecture rtl of hdmi_rx_clk is
  signal clk_ibuf, clk_in, fb, fb_buf, pix_u, x5_u, locked_i : std_logic;
  signal lock_sync : std_logic_vector(1 downto 0) := "00";
  signal mmcm_rst  : std_logic := '1';
  signal cnt       : natural range 0 to G_RETRY := 0;
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of lock_sync : signal is "TRUE";
begin

  u_ibuf : IBUFDS
    generic map (IOSTANDARD => "TMDS_33")
    port map (I => clk_p, IB => clk_n, O => clk_ibuf);
  u_bufg_in : BUFG port map (I => clk_ibuf, O => clk_in);

  u_mmcm : MMCME2_BASE
    generic map (
      BANDWIDTH        => "OPTIMIZED",
      CLKIN1_PERIOD    => 13.468,
      DIVCLK_DIVIDE    => 1,
      CLKFBOUT_MULT_F  => 10.0,
      CLKOUT0_DIVIDE_F => 10.0,
      CLKOUT1_DIVIDE   => 2
    )
    port map (
      CLKIN1    => clk_in,
      CLKFBIN   => fb_buf,
      CLKFBOUT  => fb,
      CLKFBOUTB => open,
      CLKOUT0   => pix_u,
      CLKOUT0B  => open,
      CLKOUT1   => x5_u,
      CLKOUT1B  => open,
      CLKOUT2   => open,
      CLKOUT2B  => open,
      CLKOUT3   => open,
      CLKOUT3B  => open,
      CLKOUT4   => open,
      CLKOUT5   => open,
      CLKOUT6   => open,
      LOCKED    => locked_i,
      PWRDWN    => '0',
      RST       => mmcm_rst
    );

  u_bufg_fb  : BUFG port map (I => fb,    O => fb_buf);
  u_bufg_pix : BUFG port map (I => pix_u, O => clk_pix);
  u_bufg_x5  : BUFG port map (I => x5_u,  O => clk_x5);

  process (clk_sys)
  begin
    if rising_edge(clk_sys) then
      lock_sync <= lock_sync(0) & locked_i;
      mmcm_rst  <= '0';
      if lock_sync(1) = '1' then
        cnt <= 0;
      elsif cnt = G_RETRY then -- start over with a new reset pulse
        cnt <= 0;
      else
        cnt <= cnt + 1;
        if cnt < 16 then mmcm_rst <= '1'; end if;
      end if;
    end if;
  end process;

  clk_raw  <= clk_in;
  pix_mmcm <= pix_u;
  x5_mmcm  <= x5_u;
  locked   <= locked_i;

end architecture;

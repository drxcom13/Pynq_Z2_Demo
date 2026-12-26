-- 125 MHz -> pixel clock and 5x clock for the TMDS serializers.
-- VCO = 125 / 5 * 29.75 = 743.75 MHz
-- pix = VCO / 10 = 74.375 MHz (nominal 74.25, error +0.17 %, 0.5 % allowed)
-- x5  = VCO / 2  = 371.875 MHz
library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

entity clk_rst is
  port (
    sysclk   : in  std_logic;
    clk_pix  : out std_logic;
    clk_x5   : out std_logic;
    rst_pix  : out std_logic; -- active high, released synchronously
    locked   : out std_logic
  );
end entity;

architecture rtl of clk_rst is
  signal clk_in, fb, fb_buf, pix_u, x5_u, pix_i, locked_i : std_logic;
  signal rst_sr : std_logic_vector(7 downto 0) := (others => '1');
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rst_sr : signal is "TRUE";
begin

  u_ibuf : IBUF port map (I => sysclk, O => clk_in);

  u_mmcm : MMCME2_BASE
    generic map (
      BANDWIDTH        => "OPTIMIZED",
      CLKIN1_PERIOD    => 8.0,
      DIVCLK_DIVIDE    => 5,
      CLKFBOUT_MULT_F  => 29.75,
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
      RST       => '0'
    );

  u_bufg_fb  : BUFG port map (I => fb,    O => fb_buf);
  u_bufg_pix : BUFG port map (I => pix_u, O => pix_i);
  u_bufg_x5  : BUFG port map (I => x5_u,  O => clk_x5);

  process (pix_i, locked_i)
  begin
    if locked_i = '0' then
      rst_sr <= (others => '1');
    elsif rising_edge(pix_i) then
      rst_sr <= rst_sr(rst_sr'high - 1 downto 0) & '0';
    end if;
  end process;

  clk_pix <= pix_i;
  rst_pix <= rst_sr(rst_sr'high);
  locked  <= locked_i;

end architecture;

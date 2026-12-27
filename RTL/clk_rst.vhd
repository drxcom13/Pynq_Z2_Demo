-- 100 MHz -> pixel clock and 5x clock for the TMDS serializers.
-- VCO = 100 / 5 * 37.125 = 742.5 MHz
-- pix = VCO / 10 = 74.25 MHz (exact 720p60 clock)
-- x5  = VCO / 2  = 371.25 MHz
library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

entity clk_rst is
  port (
    clk_100  : in  std_logic; -- already on a global buffer
    clk_pix  : out std_logic;
    pix_mmcm : out std_logic; -- unbuffered, for the output clock multiplexer
    x5_mmcm  : out std_logic;
    clk_cam  : out std_logic; -- 24.75 MHz camera clock
    rst_pix  : out std_logic; -- active high, released synchronously
    locked   : out std_logic
  );
end entity;

architecture rtl of clk_rst is
  signal fb, fb_buf, pix_u, x5_u, cam_u, pix_i, locked_i : std_logic;
  signal rst_sr : std_logic_vector(7 downto 0) := (others => '1');
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rst_sr : signal is "TRUE";
begin

  u_mmcm : MMCME2_BASE
    generic map (
      BANDWIDTH        => "OPTIMIZED",
      CLKIN1_PERIOD    => 10.0,
      DIVCLK_DIVIDE    => 5,
      CLKFBOUT_MULT_F  => 37.125,
      CLKOUT0_DIVIDE_F => 10.0,
      CLKOUT1_DIVIDE   => 2,
      CLKOUT2_DIVIDE   => 30
    )
    port map (
      CLKIN1    => clk_100,
      CLKFBIN   => fb_buf,
      CLKFBOUT  => fb,
      CLKFBOUTB => open,
      CLKOUT0   => pix_u,
      CLKOUT0B  => open,
      CLKOUT1   => x5_u,
      CLKOUT1B  => open,
      CLKOUT2   => cam_u,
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
  u_bufg_cam : BUFG port map (I => cam_u, O => clk_cam);
  u_bufg_pix : BUFG port map (I => pix_u, O => pix_i);

  process (pix_i, locked_i)
  begin
    if locked_i = '0' then
      rst_sr <= (others => '1');
    elsif rising_edge(pix_i) then
      rst_sr <= rst_sr(rst_sr'high - 1 downto 0) & '0';
    end if;
  end process;

  pix_mmcm <= pix_u;
  x5_mmcm  <= x5_u;
  clk_pix <= pix_i;
  rst_pix <= rst_sr(rst_sr'high);
  locked  <= locked_i;

end architecture;

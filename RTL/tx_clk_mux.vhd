-- Selects the HDMI output clocks: internal (sel = '0') or HDMI input ('1').
-- IGNORE is set, so the switch works even when the old clock has stopped.
-- The output must be held in reset while sel changes.
library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

entity tx_clk_mux is
  port (
    sel     : in  std_logic;
    rst_in  : in  std_logic; -- asynchronous
    pix_0   : in  std_logic;
    x5_0    : in  std_logic;
    pix_1   : in  std_logic;
    x5_1    : in  std_logic;
    clk_pix : out std_logic;
    clk_x5  : out std_logic;
    rst_out : out std_logic  -- released synchronously to clk_pix
  );
end entity;

architecture rtl of tx_clk_mux is
  signal sel_n, clk : std_logic;
  signal rst_sr : std_logic_vector(7 downto 0) := (others => '1');
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rst_sr : signal is "TRUE";
begin

  sel_n <= not sel;

  u_pix : BUFGCTRL
    generic map (INIT_OUT => 0, PRESELECT_I0 => true, PRESELECT_I1 => false)
    port map (I0 => pix_0, I1 => pix_1, S0 => sel_n, S1 => sel, CE0 => '1', CE1 => '1',
              IGNORE0 => '1', IGNORE1 => '1', O => clk);
  u_x5 : BUFGCTRL
    generic map (INIT_OUT => 0, PRESELECT_I0 => true, PRESELECT_I1 => false)
    port map (I0 => x5_0, I1 => x5_1, S0 => sel_n, S1 => sel, CE0 => '1', CE1 => '1',
              IGNORE0 => '1', IGNORE1 => '1', O => clk_x5);

  process (clk, rst_in)
  begin
    if rst_in = '1' then
      rst_sr <= (others => '1');
    elsif rising_edge(clk) then
      rst_sr <= rst_sr(6 downto 0) & '0';
    end if;
  end process;

  clk_pix <= clk;
  rst_out <= rst_sr(7);

end architecture;

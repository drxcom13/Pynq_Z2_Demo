-- Button synchroniser and debouncer (active high).
library ieee;
use ieee.std_logic_1164.all;

entity button is
  generic (G_STABLE : positive := 743750); -- 10 ms at 74.375 MHz
  port (
    clk     : in  std_logic;
    rst     : in  std_logic;
    btn     : in  std_logic;
    level   : out std_logic;
    pressed : out std_logic  -- 1-cycle pulse on press
  );
end entity;

architecture rtl of button is
  signal sync : std_logic_vector(1 downto 0) := "00";
  signal lvl  : std_logic := '0';
  signal cnt  : natural range 0 to G_STABLE - 1 := 0;
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of sync : signal is "TRUE";
begin

  process (clk)
  begin
    if rising_edge(clk) then
      sync    <= sync(0) & btn;
      pressed <= '0';
      if rst = '1' then
        lvl <= '0';
        cnt <= 0;
      elsif sync(1) = lvl then
        cnt <= 0;
      elsif cnt = G_STABLE - 1 then
        cnt     <= 0;
        lvl     <= sync(1);
        pressed <= sync(1);
      else
        cnt <= cnt + 1;
      end if;
    end if;
  end process;

  level <= lvl;

end architecture;

-- 640x480 frame buffer, 13 bits per pixel, in 113 block RAMs.
-- 9 bits are kept in blocks of 4K x 9 and 4 bits in blocks of 8K x 4, which
-- fits the RAM exactly. Read data is valid 3 clock cycles after rd_addr.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity frame_buffer is
  generic (G_DEPTH : positive := 640 * 480);
  port (
    clk     : in  std_logic;
    we      : in  std_logic;
    wr_addr : in  std_logic_vector(18 downto 0);
    wr_data : in  std_logic_vector(12 downto 0);
    rd_addr : in  std_logic_vector(18 downto 0);
    rd_data : out std_logic_vector(12 downto 0)
  );
end entity;

architecture rtl of frame_buffer is
  constant C_HI : positive := (G_DEPTH + 4095) / 4096;
  constant C_LO : positive := (G_DEPTH + 8191) / 8192;
  type t_hi is array (0 to C_HI - 1) of std_logic_vector(8 downto 0);
  type t_lo is array (0 to C_LO - 1) of std_logic_vector(3 downto 0);
  signal q_hi : t_hi := (others => (others => '0'));
  signal q_lo : t_lo := (others => (others => '0'));
  signal bank_1, bank_2 : unsigned(6 downto 0) := (others => '0');
begin

  g_hi : for i in 0 to C_HI - 1 generate
    type t_ram is array (0 to 4095) of std_logic_vector(8 downto 0);
    signal ram : t_ram := (others => (others => '0'));
    signal q   : std_logic_vector(8 downto 0) := (others => '0');
    attribute ram_style : string;
    attribute ram_style of ram : signal is "block";
  begin
    process (clk)
    begin
      if rising_edge(clk) then
        if we = '1' and unsigned(wr_addr(18 downto 12)) = i then
          ram(to_integer(unsigned(wr_addr(11 downto 0)))) <= wr_data(12 downto 4);
        end if;
        q       <= ram(to_integer(unsigned(rd_addr(11 downto 0))));
        q_hi(i) <= q;
      end if;
    end process;
  end generate;

  g_lo : for i in 0 to C_LO - 1 generate
    type t_ram is array (0 to 8191) of std_logic_vector(3 downto 0);
    signal ram : t_ram := (others => (others => '0'));
    signal q   : std_logic_vector(3 downto 0) := (others => '0');
    attribute ram_style : string;
    attribute ram_style of ram : signal is "block";
  begin
    process (clk)
    begin
      if rising_edge(clk) then
        if we = '1' and unsigned(wr_addr(18 downto 13)) = i then
          ram(to_integer(unsigned(wr_addr(12 downto 0)))) <= wr_data(3 downto 0);
        end if;
        q       <= ram(to_integer(unsigned(rd_addr(12 downto 0))));
        q_lo(i) <= q;
      end if;
    end process;
  end generate;

  process (clk)
  begin
    if rising_edge(clk) then
      bank_1 <= unsigned(rd_addr(18 downto 12));
      bank_2 <= bank_1;
      rd_data <= (others => '0');
      if bank_2 < C_HI then
        rd_data <= q_hi(to_integer(bank_2)) & q_lo(to_integer(bank_2(6 downto 1)));
      end if;
    end if;
  end process;

end architecture;

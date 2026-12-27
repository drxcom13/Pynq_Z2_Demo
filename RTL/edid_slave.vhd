-- I2C slave with a 128-byte EDID at address 0x50 (read only).
-- It describes a DVI display that supports only 1280x720 @ 60 Hz.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity edid_slave is
  port (
    clk     : in  std_logic; -- free-running, about 74 MHz
    rst     : in  std_logic;
    scl     : in  std_logic;
    sda     : in  std_logic;
    sda_low : out std_logic  -- '1' pulls SDA low
  );
end entity;

architecture rtl of edid_slave is
  type t_rom is array (0 to 127) of std_logic_vector(7 downto 0);

  function with_checksum(r : t_rom) return t_rom is
    variable v   : t_rom := r;
    variable sum : unsigned(7 downto 0) := (others => '0');
  begin
    for i in 0 to 126 loop sum := sum + unsigned(r(i)); end loop;
    v(127) := std_logic_vector(0 - sum);
    return v;
  end function;

  constant C_EDID : t_rom := with_checksum((
    x"00", x"FF", x"FF", x"FF", x"FF", x"FF", x"FF", x"00", -- header
    x"43", x"2E", x"01", x"00", x"01", x"00", x"00", x"00", -- vendor "PYN", product, serial
    x"01", x"24", x"01", x"03",                             -- 2026, EDID 1.3
    x"81", x"10", x"09", x"78", x"0A",                      -- digital, 16x9 cm, gamma 2.2, RGB
    x"EE", x"91", x"A3", x"54", x"4C", x"99", x"26", x"0F", x"50", x"54", -- sRGB colours
    x"00", x"00", x"00",                                    -- no established timings
    x"01", x"01", x"01", x"01", x"01", x"01", x"01", x"01", -- no standard timings
    x"01", x"01", x"01", x"01", x"01", x"01", x"01", x"01",
    -- 1280x720 @ 60 Hz, 74.25 MHz, positive syncs
    x"01", x"1D", x"00", x"72", x"51", x"D0", x"1E", x"20", x"6E",
    x"28", x"55", x"00", x"A0", x"5A", x"00", x"00", x"00", x"1E",
    -- name "PYNQ-Z2"
    x"00", x"00", x"00", x"FC", x"00", x"50", x"59", x"4E", x"51",
    x"2D", x"5A", x"32", x"0A", x"20", x"20", x"20", x"20", x"20",
    -- range limits: 59..61 Hz, 44..46 kHz, 80 MHz
    x"00", x"00", x"00", x"FD", x"00", x"3B", x"3D", x"2C", x"2E",
    x"08", x"00", x"0A", x"20", x"20", x"20", x"20", x"20", x"20",
    -- unused descriptor
    x"00", x"00", x"00", x"10", x"00", x"00", x"00", x"00", x"00",
    x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00",
    x"00", x"00"));                                         -- no extension, checksum

  type t_state is (IDLE, ADDR, ADDR_ACK, WR, WR_ACK, RD, RD_ACK);
  signal state : t_state := IDLE;
  signal scl_sr, sda_sr : std_logic_vector(9 downto 0) := (others => '1');
  signal scl_f, sda_f, scl_q, sda_q : std_logic := '1'; -- filtered lines
  signal sh    : std_logic_vector(7 downto 0) := (others => '0');
  signal cnt   : natural range 0 to 8 := 0;
  signal ptr   : unsigned(7 downto 0) := (others => '0');
  signal data  : std_logic_vector(7 downto 0) := (others => '0');
  signal first : std_logic := '0';
  signal nack  : std_logic := '0';
  signal low   : std_logic := '0';
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of scl_sr, sda_sr : signal is "TRUE";
begin

  data <= C_EDID(to_integer(ptr(6 downto 0)));

  process (clk)
    constant C_ONE  : std_logic_vector(7 downto 0) := (others => '1');
    constant C_ZERO : std_logic_vector(7 downto 0) := (others => '0');
  begin
    if rising_edge(clk) then
      -- a level counts when it is stable for 8 samples (about 100 ns)
      scl_sr <= scl_sr(8 downto 0) & scl;
      sda_sr <= sda_sr(8 downto 0) & sda;
      if scl_sr(9 downto 2) = C_ONE  then scl_f <= '1'; end if;
      if scl_sr(9 downto 2) = C_ZERO then scl_f <= '0'; end if;
      if sda_sr(9 downto 2) = C_ONE  then sda_f <= '1'; end if;
      if sda_sr(9 downto 2) = C_ZERO then sda_f <= '0'; end if;
      scl_q <= scl_f;
      sda_q <= sda_f;

      if scl_q = '1' and scl_f = '1' and sda_q = '1' and sda_f = '0' then    -- START
        state <= ADDR;
        cnt   <= 0;
        low   <= '0';
      elsif scl_q = '1' and scl_f = '1' and sda_q = '0' and sda_f = '1' then -- STOP
        state <= IDLE;
        low   <= '0';
      elsif scl_q = '0' and scl_f = '1' then -- SCL rising: sample
        case state is
          when ADDR | WR =>
            sh <= sh(6 downto 0) & sda_f;
            if cnt /= 8 then cnt <= cnt + 1; end if;
          when RD_ACK =>
            nack <= sda_f;
          when others => null;
        end case;
      elsif scl_q = '1' and scl_f = '0' then -- SCL falling: drive
        case state is
          when ADDR =>
            if cnt = 8 then
              if sh(7 downto 1) = "1010000" then
                low   <= '1';
                state <= ADDR_ACK;
              else
                state <= IDLE;
              end if;
            end if;
          when ADDR_ACK =>
            if sh(0) = '1' then
              low   <= not data(7);
              sh    <= data;
              ptr   <= ptr + 1;
              cnt   <= 1;
              state <= RD;
            else
              low   <= '0';
              cnt   <= 0;
              first <= '1';
              state <= WR;
            end if;
          when WR =>
            if cnt = 8 then
              if first = '1' then ptr <= unsigned(sh); end if; -- register address
              first <= '0';
              low   <= '1';
              state <= WR_ACK;
            end if;
          when WR_ACK =>
            low   <= '0';
            cnt   <= 0;
            state <= WR;
          when RD =>
            if cnt = 8 then
              low   <= '0';
              state <= RD_ACK;
            else
              low <= not sh(7 - cnt);
              cnt <= cnt + 1;
            end if;
          when RD_ACK =>
            if nack = '0' then
              low   <= not data(7);
              sh    <= data;
              ptr   <= ptr + 1;
              cnt   <= 1;
              state <= RD;
            else
              state <= IDLE;
            end if;
          when IDLE => null;
        end case;
      end if;

      if rst = '1' then
        state <= IDLE;
        low   <= '0';
      end if;
    end if;
  end process;

  sda_low <= low;

end architecture;

-- Reads the EDID over I2C like a video source and checks its contents.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;

entity tb_edid is end entity;

architecture sim of tb_edid is
  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal scl, sda, sda_low : std_logic;
  signal scl_m, sda_m : std_logic := 'Z';
  constant T : time := 2.5 us; -- quarter of a 100 kHz bit
begin
  clk <= not clk after 6.734 ns;
  rst <= '0' after 200 ns;
  scl <= 'H'; sda <= 'H';
  scl <= scl_m; sda <= sda_m;
  sda <= '0' when sda_low = '1' else 'Z';

  dut : entity work.edid_slave
    port map (clk => clk, rst => rst, scl => to_x01(scl), sda => to_x01(sda), sda_low => sda_low);

  process
    type t_mem is array (0 to 127) of integer range 0 to 255;
    variable m : t_mem;
    variable ack : std_logic;
    variable sum : natural := 0;
    procedure start is
    begin
      sda_m <= 'Z'; wait for T; scl_m <= 'Z'; wait for T;
      sda_m <= '0'; wait for T; scl_m <= '0'; wait for T;
    end procedure;
    procedure stop is
    begin
      sda_m <= '0'; wait for T; scl_m <= 'Z'; wait for T; sda_m <= 'Z'; wait for T;
    end procedure;
    procedure clock_bit(o : std_logic; i : out std_logic) is
    begin
      if o = '0' then sda_m <= '0'; else sda_m <= 'Z'; end if;
      wait for T; scl_m <= 'Z'; wait for T; i := to_x01(sda); wait for T; scl_m <= '0'; wait for T;
    end procedure;
    procedure put(b : std_logic_vector(7 downto 0); a : out std_logic) is
      variable x : std_logic;
    begin
      for k in 7 downto 0 loop clock_bit(b(k), x); end loop;
      clock_bit('1', a);
    end procedure;
    procedure get(last : boolean; b : out integer) is
      variable v : std_logic_vector(7 downto 0);
      variable x : std_logic;
    begin
      for k in 7 downto 0 loop clock_bit('1', v(k)); end loop;
      if last then clock_bit('1', x); else clock_bit('0', x); end if;
      b := to_integer(unsigned(v));
    end procedure;
  begin
    wait for 10 us;
    start; put(x"A2", ack); stop;
    assert ack = '1' report "answered a wrong address" severity failure;
    start; put(x"A0", ack); assert ack = '0' report "no ACK for 0xA0" severity failure;
    put(x"00", ack); assert ack = '0' report "no ACK for offset" severity failure;
    start; put(x"A1", ack); assert ack = '0' report "no ACK for 0xA1" severity failure;
    for i in 0 to 127 loop get(i = 127, m(i)); sum := sum + m(i); end loop;
    stop;
    assert m(0) = 0 and m(1) = 255 and m(6) = 255 and m(7) = 0 report "EDID header" severity failure;
    assert sum mod 256 = 0 report "EDID checksum" severity failure;
    assert m(54) + 256 * m(55) = 7425 report "EDID pixel clock" severity failure;
    assert m(56) + 256 * (m(58) / 16) = 1280 and m(59) + 256 * (m(61) / 16) = 720
      report "EDID picture size" severity failure;
    -- random access
    start; put(x"A0", ack); put(x"36", ack); start; put(x"A1", ack); get(true, m(0)); stop;
    assert m(0) = 1 report "EDID random access" severity failure;
    report "TB_EDID: ALL PASSED";
    finish;
  end process;
end architecture;

-- Demo core without ILA/VIO: TMDS receiver on the HDMI pins, buttons and LEDs.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use std.env.finish;

entity tb_top is end entity;

architecture sim of tb_top is
  signal clk_100 : std_logic := '0';
  signal clk_200 : std_logic := '0';
  signal btn : std_logic_vector(1 downto 0) := "00";
  signal led : std_logic_vector(3 downto 0);
  signal r4, g4, b4, r5, g5, b5, cp, cn : std_logic;
  signal dp, dn : std_logic_vector(2 downto 0);
  signal hpdn : std_logic := '1';
  signal hdmi_ok, btn_ok : boolean := false;
  type t_sym is array (0 to 2) of std_logic_vector(9 downto 0);

  function is_token(s : std_logic_vector(9 downto 0)) return boolean is
  begin
    return s = "1101010100" or s = "0010101011" or s = "0101010100" or s = "1010101011";
  end function;

  function decode(s : std_logic_vector(9 downto 0)) return std_logic_vector is
    variable d, r : std_logic_vector(7 downto 0);
  begin
    d := s(7 downto 0);
    if s(9) = '1' then d := not d; end if;
    r(0) := d(0);
    for i in 1 to 7 loop
      if s(8) = '1' then r(i) := d(i) xor d(i-1); else r(i) := d(i) xnor d(i-1); end if;
    end loop;
    return r;
  end function;

  type t_bars is array (0 to 7) of std_logic_vector(23 downto 0);
  constant C_BARS : t_bars := (x"FFFFFF", x"FFFF00", x"00FFFF", x"00FF00",
                               x"FF00FF", x"FF0000", x"0000FF", x"000000");
begin
  clk_100 <= not clk_100 after 5 ns;
  clk_200 <= not clk_200 after 2.5 ns;

  -- explicit finish, because the MMCM model never stops generating events
  process
  begin
    wait until hdmi_ok and btn_ok for 1 ms;
    assert hdmi_ok and btn_ok report "test timed out" severity failure;
    report "TB_TOP: ALL PASSED";
    finish;
  end process;

  dut : entity work.demo_core
    generic map (G_DEBUG => false, G_BTN_STABLE => 100)
    port map (clk_100 => clk_100, clk_200 => clk_200, btn => btn, sw => '1', led => led,
      led4_r => r4, led4_g => g4, led4_b => b4, led5_r => r5, led5_g => g5, led5_b => b5,
      hdmi_tx_clk_p => cp, hdmi_tx_clk_n => cn, hdmi_tx_d_p => dp, hdmi_tx_d_n => dn,
      hdmi_tx_hpdn => hpdn, hdmi_rx_clk_p => '0', hdmi_rx_clk_n => '1',
      hdmi_rx_d_p => "000", hdmi_rx_d_n => "111", hdmi_rx_hpd => open,
      hdmi_rx_scl => 'H', hdmi_rx_sda => open);

  -- SW0 is on but there is no input, so the patterns must still be shown

  -- receiver: bit 0 starts on the rising edge of the TMDS clock
  process
    variable t0, bit_t : time;
    variable s : t_sym;
    variable n, blank, lines : natural := 0;
    variable rgb : std_logic_vector(23 downto 0);
    variable seen_blank : boolean := false;
  begin
    wait until led(1) = '1';
    wait for 10 us; -- output reset released
    wait until rising_edge(cp); t0 := now;
    wait until rising_edge(cp); bit_t := (now - t0) / 10;
    report "pixel period = " & time'image(now - t0);
    loop
      wait until rising_edge(cp);
      wait for bit_t / 2;
      for b in 0 to 9 loop
        for i in 0 to 2 loop s(i)(b) := dp(i); end loop;
        if b < 9 then wait for bit_t; end if;
      end loop;
      assert dn = not dp report "differential pair mismatch" severity failure;
      if is_token(s(0)) and is_token(s(1)) and is_token(s(2)) then
        if n > 0 and seen_blank then
          assert n = 1280 report "pixels per line: " & integer'image(n) severity failure;
          lines := lines + 1;
        end if;
        if n > 0 then blank := 0; end if;
        n := 0;
        blank := blank + 1;
      else
        if n = 0 and blank > 0 and lines > 0 then
          assert blank = 370 report "blanking length: " & integer'image(blank) severity failure;
        end if;
        if blank > 0 then seen_blank := true; end if;
        if seen_blank then
          rgb := decode(s(2)) & decode(s(1)) & decode(s(0));
          assert rgb = C_BARS(n / 160)
            report "wrong colour at pixel " & integer'image(n) severity failure;
        end if;
        n := n + 1;
      end if;
      exit when lines = 5;
    end loop;
    report "HDMI: 5 colour bar lines received correctly";
    hdmi_ok <= true;
    wait;
  end process;

  process
    -- contact bounce, then a stable level
    procedure push(signal b : out std_logic; v : std_logic) is
    begin
      for i in 1 to 6 loop
        b <= v; wait for 300 ns;
        b <= not v; wait for 200 ns;
      end loop;
      b <= v; wait for 3 us;
    end procedure;
  begin
    wait until led(1) = '1';
    wait for 2 us;
    assert led(2) = '0' and led(3) = '0' report "initial LED state" severity failure;
    hpdn <= '0'; wait for 1 us;
    assert led(2) = '1' report "hot-plug LED" severity failure;
    push(btn(1), '1');
    assert led(3) = '1' report "BTN1: pause on" severity failure;
    push(btn(1), '0');
    assert led(3) = '1' report "releasing BTN1 must not change the state" severity failure;
    push(btn(1), '1');
    assert led(3) = '0' report "BTN1: pause off" severity failure;
    push(btn(1), '0');
    push(btn(0), '1');
    wait until b4 = '1' for 10 us;
    assert b4 = '1' and g4 = '0' and r4 = '0' report "BTN0: pattern 1" severity failure;
    push(btn(0), '0');
    report "BUTTONS AND LEDS: OK";
    btn_ok <= true;
    wait;
  end process;
end architecture;

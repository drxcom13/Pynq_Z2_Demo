-- HDMI input to output: a source with its own clock and skewed channels drives
-- the demo core. The picture is checked on the HDMI output pins.
-- A small picture is used to keep the simulation short.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;
use work.video_pkg.all;

entity tb_hdmi_in is end entity;

architecture sim of tb_hdmi_in is
  constant C_X5   : time := 2.694 ns;
  constant C_HA   : natural := 44;
  constant C_HT   : natural := 90;
  constant C_VA   : natural := 4;
  constant C_VT   : natural := 7;
  signal clk_100, clk_200, x5, pix : std_logic := '0';
  signal src_rst : std_logic := '1';
  signal src_on  : boolean := true;
  signal src     : t_video := C_VIDEO_IDLE;
  signal sp, sn, rp, rn, dp, dn : std_logic_vector(2 downto 0);
  signal scp, scn, rcp, rcn, cp, cn : std_logic;
  signal sw : std_logic := '0';
  signal led : std_logic_vector(3 downto 0);
  signal r4, g4, b4, r5, g5, b5, hpd : std_logic;
  signal sda : std_logic;
  signal check, checked : boolean := false;
  type t_sym is array (0 to 2) of std_logic_vector(9 downto 0);

  function colour(x, y : natural) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned((x * 7 + y) mod 256, 8)) &
           std_logic_vector(to_unsigned((x + y * 31) mod 256, 8)) &
           std_logic_vector(to_unsigned((255 - x * 3) mod 256, 8));
  end function;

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
begin
  clk_100 <= not clk_100 after 5 ns;
  clk_200 <= not clk_200 after 2.5 ns;

  -- source clocks, phase aligned
  process
  begin
    wait for 1.1 ns;
    loop
      for i in 0 to 4 loop
        x5 <= '1';
        if i = 0 then pix <= '1'; elsif i = 2 then pix <= '0'; end if;
        wait for C_X5 / 2;
        x5 <= '0';
        wait for C_X5 / 2;
      end loop;
    end loop;
  end process;
  src_rst <= '0' after 300 ns;

  process (pix)
    variable x, y : natural := 0;
  begin
    if rising_edge(pix) then
      src <= C_VIDEO_IDLE;
      if x < C_HA and y < C_VA then
        src.de  <= '1';
        src.rgb <= colour(x, y);
      end if;
      if x >= C_HA + 10 and x < C_HA + 20 then src.hs <= '1'; end if;
      if y >= C_VA + 1 and y < C_VA + 3 then src.vs <= '1'; end if;
      if x = C_HT - 1 then
        x := 0;
        if y = C_VT - 1 then y := 0; else y := y + 1; end if;
      else
        x := x + 1;
      end if;
    end if;
  end process;

  u_src : entity work.hdmi_tx
    port map (clk_pix => pix, clk_x5 => x5, rst => src_rst, video => src,
              clk_p => scp, clk_n => scn, d_p => sp, d_n => sn);

  -- cable: different delays, channel 2 is late by more than a pixel
  rcp   <= transport scp after 2.0 ns when src_on else '0';
  rcn   <= transport scn after 2.0 ns when src_on else '1';
  rp(0) <= transport sp(0) after 1.0 ns;  rn(0) <= transport sn(0) after 1.0 ns;
  rp(1) <= transport sp(1) after 2.7 ns;  rn(1) <= transport sn(1) after 2.7 ns;
  rp(2) <= transport sp(2) after 17.3 ns; rn(2) <= transport sn(2) after 17.3 ns;

  dut : entity work.demo_core
    generic map (G_DEBUG => false, G_BTN_STABLE => 100, G_HPD_DELAY => 100, G_RX_RETRY => 20000,
                 G_RX_WINDOW => 125, G_RX_RUN => 32, G_RX_STEP => 8, G_RX_EYE => 2)
    port map (clk_100 => clk_100, clk_200 => clk_200, btn => "00", sw => sw, led => led,
      led4_r => r4, led4_g => g4, led4_b => b4, led5_r => r5, led5_g => g5, led5_b => b5,
      hdmi_tx_clk_p => cp, hdmi_tx_clk_n => cn, hdmi_tx_d_p => dp, hdmi_tx_d_n => dn,
      hdmi_tx_hpdn => '0', hdmi_rx_clk_p => rcp, hdmi_rx_clk_n => rcn,
      hdmi_rx_d_p => rp, hdmi_rx_d_n => rn, hdmi_rx_hpd => hpd,
      hdmi_rx_scl => '1', hdmi_rx_sda => sda);

  -- monitor on the output pins
  process
    variable s : t_sym;
    variable x, y, blank, lines : natural := 0;
    variable synced : boolean := false;
  begin
    wait until check;
    loop
      wait until rising_edge(cp);
      wait for C_X5 / 4;
      for b in 0 to 9 loop
        for i in 0 to 2 loop s(i)(b) := dp(i); end loop;
        if b < 9 then wait for C_X5 / 2; end if;
      end loop;
      if is_token(s(0)) and is_token(s(1)) and is_token(s(2)) then
        if x > 0 and synced then
          assert x = C_HA report "pixels per line: " & integer'image(x) severity failure;
          y     := y + 1;
          lines := lines + 1;
        end if;
        x     := 0;
        blank := blank + 1;
        if blank > C_HT then -- vertical blanking
          if synced and y > 0 then
            assert y = C_VA report "lines per frame: " & integer'image(y) severity failure;
          end if;
          synced := true;
          y      := 0;
        end if;
      else
        blank := 0;
        if synced then
          assert decode(s(2)) & decode(s(1)) & decode(s(0)) = colour(x, y)
            report "wrong pixel at x=" & integer'image(x) & " y=" & integer'image(y) severity failure;
        end if;
        x := x + 1;
      end if;
      exit when lines = 3 * C_VA;
    end loop;
    checked <= true;
    wait;
  end process;

  process
  begin
    wait until r5 = '1' for 1 ms; -- LD5 red: valid input
    assert r5 = '1' report "no valid HDMI input" severity failure;
    report "input valid at " & time'image(now);
    assert hpd = '1' report "hot-plug to the source" severity failure;
    sw <= '1';
    wait for 15 us;               -- clock switch and output reset
    check <= true;
    wait until checked for 200 us;
    assert checked report "no picture on the output" severity failure;
    report "PASS-THROUGH: 3 frames correct";

    -- unplug the source: the output must return to the internal 74.25 MHz clock
    src_on <= false;
    wait for 30 us;
    for i in 0 to 20 loop
      wait until rising_edge(cp) for 100 ns;
      assert cp = '1' report "output clock stopped after unplugging" severity failure;
    end loop;
    report "TB_HDMI_IN: ALL PASSED";
    finish;
  end process;
end architecture;

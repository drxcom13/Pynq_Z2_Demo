-- Camera path: an OV7670 model checks the setup over SCCB and sends a small
-- picture, which is then checked on the enlarged video output. The full-size
-- frame buffer is tested at the borders of its RAM blocks.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;
use work.video_pkg.all;

entity tb_camera is end entity;

architecture sim of tb_camera is
  constant C_W : natural := 64;
  constant C_H : natural := 48;
  constant C_X0 : natural := (1280 - C_W * 3 / 2) / 2;
  constant C_Y0 : natural := (720 - C_H * 3 / 2) / 2;
  signal clk, clk_fast, pclk : std_logic := '0';
  signal rst  : std_logic := '1';
  signal test : std_logic := '0';
  signal timing : t_timing;
  signal video  : t_video;
  signal valid, ready, fe : std_logic;
  signal scl, sda, sda_low : std_logic;
  signal model_low : std_logic := '0';
  signal vsync, href : std_logic := '0';
  signal d  : std_logic_vector(7 downto 0) := (others => '0');
  signal id, khz : std_logic_vector(15 downto 0);
  signal width, height : std_logic_vector(11 downto 0);
  signal fps : std_logic_vector(7 downto 0);
  signal act : std_logic_vector(10 downto 0);
  type t_regs is array (0 to 255) of std_logic_vector(7 downto 0);
  signal regs : t_regs := (16#0A# => x"76", 16#0B# => x"73", 16#40# => x"C0", others => x"00");
  signal writes, resets : natural := 0;
  signal checked, fb_ok : boolean := false;

  signal fwe : std_logic := '0';
  signal fwa, fra : std_logic_vector(18 downto 0) := (others => '0');
  signal fwd, frd : std_logic_vector(12 downto 0) := (others => '0');

  function pixel(x, y : natural) return std_logic_vector is -- RGB565
  begin
    return std_logic_vector(to_unsigned((x + y) mod 32, 5)) &
           std_logic_vector(to_unsigned((x * 3 + y * 5) mod 64, 6)) &
           std_logic_vector(to_unsigned((x * 7 + y) mod 32, 5));
  end function;

  -- expected level difference is at most one step of the stored colour
  function near(a, b, tol : integer) return boolean is
  begin
    return abs (a - b) <= tol;
  end function;
begin
  clk      <= not clk after 6.734 ns;
  clk_fast <= not clk_fast after 2.5 ns;
  pclk     <= not pclk after 20.2 ns;
  rst      <= '0' after 200 ns;

  u_timing : entity work.video_timing
    port map (clk => clk, rst => rst, timing => timing, frame_end => fe);

  dut : entity work.camera
    generic map (G_W => C_W, G_H => C_H, G_TICK => 4, G_WAIT => 2000, G_SECOND => 1000000)
    port map (clk => clk, rst => rst, clk_fast => clk_fast, timing => timing, test => test,
      video => video, valid => valid, cam_scl => scl, cam_sda => to_x01(sda), sda_low => sda_low,
      cam_pclk => pclk, cam_vsync => vsync, cam_href => href, cam_d => d, ready => ready,
      id => id, width => width, height => height, fps => fps, pclk_khz => khz, activity => act);

  sda <= 'H';
  sda <= '0' when sda_low = '1' else 'Z';
  sda <= '0' when model_low = '1' else 'Z';

  -- SCCB slave model at address 0x42 / 0x43
  process
    variable b, reg : std_logic_vector(7 downto 0) := (others => '0');
    variable n : natural;
    type t_ev is (EV_BIT, EV_START, EV_STOP);
    variable ev : t_ev;
    variable v  : std_logic;
    procedure next_event is
    begin
      loop
        wait on scl, sda;
        if scl'event and scl = '1' then
          v := to_x01(sda);
          -- a START or STOP is a data change while SCL stays high
          wait on scl, sda;
          if scl'event then ev := EV_BIT; return; end if;
          if to_x01(sda) = '0' then ev := EV_START; else ev := EV_STOP; end if;
          return;
        elsif sda'event and scl = '1' then
          if to_x01(sda) = '0' then ev := EV_START; else ev := EV_STOP; end if;
          return;
        end if;
      end loop;
    end procedure;
    procedure get_byte(ok : out boolean) is
    begin
      ok := false;
      for i in 7 downto 0 loop
        next_event;
        if ev /= EV_BIT then return; end if;
        b(i) := v;
      end loop;
      model_low <= '1' after 50 ns; -- ACK
      next_event;
      model_low <= '0' after 50 ns;
      ok := true;
    end procedure;
    variable ok : boolean;
  begin
    next_event;
    loop
      while ev /= EV_START loop next_event; end loop;
      get_byte(ok);
      if ok and b = x"42" then
        get_byte(ok);
        if ok then
          reg := b;
          get_byte(ok);
          if ok then
            regs(to_integer(unsigned(reg))) <= b;
            writes <= writes + 1;
            if reg = x"12" and b = x"80" then
              resets <= resets + 1;
              regs(16#40#) <= x"C0";
              regs(16#42#) <= x"00";
            end if;
          end if;
        end if;
      elsif ok and b = x"43" then
        for i in 7 downto 0 loop
          model_low <= not regs(to_integer(unsigned(reg)))(i) after 50 ns;
          next_event;
        end loop;
        model_low <= '0' after 50 ns;
        next_event;
        assert v = '1' report "read must end with NACK" severity failure;
      else
        assert not ok report "wrong SCCB address" severity failure;
      end if;
    end loop;
  end process;

  -- picture source, data changes after the falling edge of PCLK
  process
    variable p : std_logic_vector(15 downto 0);
    procedure clocks(n : natural) is
    begin
      for i in 1 to n loop wait until falling_edge(pclk); end loop;
      wait for 5 ns;
    end procedure;
  begin
    clocks(1);
    vsync <= '1'; clocks(300); vsync <= '0'; clocks(600);
    for y in 0 to C_H - 1 loop
      for x in 0 to C_W - 1 loop
        p := pixel(x, y);
        href <= '1'; d <= p(15 downto 8); clocks(1);
        d <= p(7 downto 0); clocks(1);
      end loop;
      href <= '0'; d <= x"A5"; clocks(60);
    end loop;
    clocks(300);
  end process;

  -- picture check, from the start of the first output frame to below the picture
  process
    variable x, y, sx, sy : natural := 0;
    variable e : std_logic_vector(15 downto 0);
  begin
    while y < C_Y0 + C_H * 3 / 2 + 2 loop
      wait until rising_edge(clk);
      if video.de = '1' then
        if x >= C_X0 and x < C_X0 + C_W * 3 / 2 and y >= C_Y0 and y < C_Y0 + C_H * 3 / 2 then
          sx := (x - C_X0) * 2 / 3;
          sy := (y - C_Y0) * 2 / 3;
          e  := pixel(sx, sy);
          assert near(to_integer(unsigned(video.rgb(23 downto 20))) * 2, to_integer(unsigned(e(15 downto 11))), 1)
             and near(to_integer(unsigned(video.rgb(15 downto 11))) * 2, to_integer(unsigned(e(10 downto 5))), 1)
             and near(to_integer(unsigned(video.rgb(7 downto 4))) * 2, to_integer(unsigned(e(4 downto 0))), 1)
            report "wrong pixel at x=" & integer'image(x) & " y=" & integer'image(y) severity failure;
        else
          assert video.rgb = x"000000" report "border is not black" severity failure;
        end if;
        x := x + 1;
      elsif x /= 0 then
        assert x = 1280 report "line length" severity failure;
        x := 0;
        y := y + 1;
      end if;
    end loop;
    assert valid = '1' report "camera not valid" severity failure;
    report "PICTURE: OK";
    checked <= true;
    wait;
  end process;

  -- full-size frame buffer
  u_fb : entity work.frame_buffer
    port map (clk => clk, we => fwe, wr_addr => fwa, wr_data => fwd, rd_addr => fra, rd_data => frd);
  process
    type t_list is array (natural range <>) of natural;
    constant A : t_list := (0, 1, 4095, 4096, 8191, 8192, 12288, 131071, 131072, 262143, 262144,
                            303103, 303104, 307199);
  begin
    wait until rst = '0';
    for i in A'range loop
      wait until rising_edge(clk);
      fwe <= '1';
      fwa <= std_logic_vector(to_unsigned(A(i), 19));
      fwd <= std_logic_vector(to_unsigned(8191 - i * 293, 13));
    end loop;
    wait until rising_edge(clk);
    fwe <= '0';
    for i in A'range loop
      fra <= std_logic_vector(to_unsigned(A(i), 19));
      for k in 0 to 3 loop wait until rising_edge(clk); end loop;
      wait for 1 ns;
      assert to_integer(unsigned(frd)) = 8191 - i * 293
        report "frame buffer address " & integer'image(A(i)) severity failure;
    end loop;
    fb_ok <= true;
    wait;
  end process;

  process
  begin
    wait until ready = '1' for 5 ms;
    assert ready = '1' report "camera setup failed" severity failure;
    assert id = x"7673" and resets = 1 and writes > 100 report "setup sequence" severity failure;
    assert regs(16#12#) = x"04" and regs(16#40#) = x"D0" and regs(16#11#) = x"40"
      and regs(16#78#) = x"04" and regs(16#42#) = x"00" report "register values" severity failure;
    report "SETUP: OK, " & integer'image(writes) & " writes";
    test <= '1';
    wait until ready = '0' for 1 ms;
    wait until ready = '1' for 5 ms;
    assert ready = '1' and regs(16#42#) = x"08" and resets = 2 report "colour bar switch" severity failure;
    report "COLOUR BAR SWITCH: OK";
    if not checked then wait until checked for 60 ms; end if;
    assert checked and fb_ok report "picture or frame buffer not checked" severity failure;
    assert unsigned(width) = C_W and unsigned(height) = C_H report "measured size" severity failure;
    assert unsigned(khz) > 24600 and unsigned(khz) < 24900 report "PCLK frequency" severity failure;
    report "TB_CAMERA: ALL PASSED";
    finish;
  end process;
end architecture;

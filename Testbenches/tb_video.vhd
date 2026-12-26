-- Checks 720p timing, all 8 patterns and the TMDS encoder (by decoding it back).
-- Writes each pattern to pattern_N.ppm (every other pixel, 640x360).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.video_pkg.all;

entity tb_video is
  generic (G_FIRST : natural := 0; G_LAST : natural := 7); -- pattern range
end entity;

architecture sim of tb_video is
  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal done : boolean := false;
  signal timing : t_timing;
  signal frame_end : std_logic;
  signal video, v1, v2 : t_video := C_VIDEO_IDLE;
  signal pattern : std_logic_vector(2 downto 0) :=
    std_logic_vector(to_unsigned(G_FIRST, 3));
  type t_sym is array (0 to 2) of std_logic_vector(9 downto 0);
  signal sym : t_sym;
  type t_ctrl is array (0 to 2) of std_logic_vector(1 downto 0);
  signal ctrl : t_ctrl;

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

  function token(c : std_logic_vector(1 downto 0)) return std_logic_vector is
  begin
    case c is
      when "00" => return "1101010100";
      when "01" => return "0010101011";
      when "10" => return "0101010100";
      when others => return "1010101011";
    end case;
  end function;
begin
  clk <= not clk after 5 ns when not done else '0';
  rst <= '0' after 100 ns;

  u_t : entity work.video_timing port map (clk, rst, timing, frame_end);
  u_p : entity work.pattern_gen port map (clk, rst, timing, frame_end, pattern, '0', video);
  ctrl(0) <= video.vs & video.hs; ctrl(1) <= "00"; ctrl(2) <= "00";
  g : for i in 0 to 2 generate
    u_e : entity work.tmds_encoder
      port map (clk, rst, video.de, ctrl(i), video.rgb(8*i+7 downto 8*i), sym(i));
  end generate;

  -- encoder: decoded data must match and DC disparity must stay bounded
  process (clk)
    type t_int is array (0 to 2) of integer;
    variable run : t_int := (0, 0, 0);
    variable armed : boolean := false; -- DC sum is valid from the first blanking period
    variable c : t_ctrl;
  begin
    if rising_edge(clk) then
      v1 <= video; v2 <= v1;
      if rst = '0' and now > 200 ns then
        c(0) := v2.vs & v2.hs; c(1) := "00"; c(2) := "00";
        for i in 0 to 2 loop
          if v2.de = '1' then
            assert decode(sym(i)) = v2.rgb(8*i+7 downto 8*i)
              report "TMDS: wrong data on channel " & integer'image(i) severity failure;
            for b in 0 to 9 loop
              if sym(i)(b) = '1' then run(i) := run(i) + 1; else run(i) := run(i) - 1; end if;
            end loop;
            assert not armed or abs(run(i)) <= 10 report "TMDS: DC disparity out of range" severity failure;
          else
            run(i) := 0;
            armed := true;
            assert sym(i) = token(c(i)) report "TMDS: wrong control token" severity failure;
          end if;
        end loop;
      end if;
    end if;
  end process;

  -- frame geometry and image dump
  process
    file f : text;
    variable l : line;
    variable n_de, n_hs, n_vs, n_all, x, y : natural;
    variable hs_q : std_logic;
  begin
    wait until rst = '0';
    wait until rising_edge(clk) and frame_end = '1';
    for p in G_FIRST to G_LAST loop
      -- frame_end latches pattern p (set below or at start-up)
      file_open(f, "pattern_" & integer'image(p) & ".ppm", write_mode);
      write(l, string'("P3 640 360 255")); writeline(f, l);
      pattern <= std_logic_vector(to_unsigned((p + 1) mod 8, 3));
      n_de := 0; n_hs := 0; n_vs := 0; n_all := 0; x := 0; y := 0; hs_q := '0';
      loop
        wait until rising_edge(clk);
        n_all := n_all + 1;
        if video.de = '1' then
          if x mod 2 = 0 and y mod 2 = 0 then
            for i in 2 downto 0 loop
              write(l, to_integer(unsigned(video.rgb(8*i+7 downto 8*i))));
              write(l, ' ');
            end loop;
            writeline(f, l);
          end if;
          n_de := n_de + 1;
          if x = C_H_ACTIVE - 1 then x := 0; y := y + 1; else x := x + 1; end if;
        end if;
        if video.hs = '1' and hs_q = '0' then n_hs := n_hs + 1; end if;
        hs_q := video.hs;
        if video.vs = '1' then n_vs := n_vs + 1; end if;
        exit when frame_end = '1';
      end loop;
      file_close(f);
      assert n_all = 1650 * 750 report "wrong frame length" severity failure;
      assert n_de = 1280 * 720 report "wrong pixel count " & integer'image(n_de) severity failure;
      assert n_hs = 750 report "wrong HSYNC count" severity failure;
      assert n_vs = 5 * 1650 report "wrong VSYNC length" severity failure;
      report "pattern " & integer'image(p) & " OK";
    end loop;
    report "TB_VIDEO: ALL PASSED";
    done <= true;
    wait;
  end process;
end architecture;

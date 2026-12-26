-- Test pattern generator. Latency: 1 clock cycle.
--  0 colour bars           4 grid with 1 px border (overscan check)
--  1 grey gradient         5 bouncing square
--  2 R/G/B gradients       6 coloured XOR texture
--  3 moving checkerboard   7 solid white
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.video_pkg.all;

entity pattern_gen is
  port (
    clk       : in  std_logic;
    rst       : in  std_logic;
    timing    : in  t_timing;
    frame_end : in  std_logic;
    pattern   : in  std_logic_vector(2 downto 0);
    pause     : in  std_logic; -- '1' freezes the animation
    video     : out t_video
  );
end entity;

architecture rtl of pattern_gen is
  constant C_BOX   : natural := 128;
  constant C_STEP  : natural := 4;
  constant C_BAR_W : natural := C_H_ACTIVE / 8;

  type t_bars is array (0 to 7) of std_logic_vector(23 downto 0);
  constant C_BARS : t_bars := (
    x"FFFFFF", x"FFFF00", x"00FFFF", x"00FF00",
    x"FF00FF", x"FF0000", x"0000FF", x"000000");

  signal pat_q  : std_logic_vector(2 downto 0) := (others => '0');
  signal offset : unsigned(7 downto 0) := (others => '0');
  signal bx, by : unsigned(10 downto 0) := (others => '0');
  signal dx, dy : std_logic := '0'; -- '0' right/down, '1' left/up
begin

  -- Pattern and animation change only between frames, so there is no tearing
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        pat_q  <= (others => '0');
        offset <= (others => '0');
        bx     <= (others => '0');
        by     <= (others => '0');
        dx     <= '0';
        dy     <= '0';
      elsif frame_end = '1' then
        pat_q <= pattern;
        if pause = '0' then
          offset <= offset + 1;

          if dx = '0' then
            bx <= bx + C_STEP;
            if bx >= C_H_ACTIVE - C_BOX - C_STEP then dx <= '1'; end if;
          else
            bx <= bx - C_STEP;
            if bx <= C_STEP then dx <= '0'; end if;
          end if;

          if dy = '0' then
            by <= by + C_STEP;
            if by >= C_V_ACTIVE - C_BOX - C_STEP then dy <= '1'; end if;
          else
            by <= by - C_STEP;
            if by <= C_STEP then dy <= '0'; end if;
          end if;
        end if;
      end if;
    end if;
  end process;

  process (clk)
    variable x, y, xs : unsigned(10 downto 0);
    variable gray     : std_logic_vector(7 downto 0);
    variable tex      : unsigned(7 downto 0);
    variable c        : std_logic_vector(23 downto 0);
  begin
    if rising_edge(clk) then
      x    := timing.x;
      y    := timing.y;
      xs   := x + offset;
      gray := std_logic_vector(x(9 downto 2));
      c    := (others => '0');

      case pat_q is
        when "000" =>
          for i in 0 to 7 loop
            if x >= i * C_BAR_W and x < (i + 1) * C_BAR_W then
              c := C_BARS(i);
            end if;
          end loop;
        when "001" => -- full 0..255 range over 1024 px, then wraps
          c := gray & gray & gray;
        when "010" =>
          if y < 240 then
            c(23 downto 16) := gray;
          elsif y < 480 then
            c(15 downto 8) := gray;
          else
            c(7 downto 0) := gray;
          end if;
        when "011" =>
          if (xs(6) xor y(6)) = '1' then
            c := x"FFFFFF";
          end if;
        when "100" =>
          if x = 0 or x = C_H_ACTIVE - 1 or y = 0 or y = C_V_ACTIVE - 1 then
            c := x"FF0000";
          elsif x(5 downto 0) = 0 or y(5 downto 0) = 0 then
            c := x"FFFFFF";
          end if;
        when "101" =>
          c := x"001040";
          if x >= bx and x < bx + C_BOX and y >= by and y < by + C_BOX then
            c := x"FFA000";
          end if;
        when "110" =>
          tex := xs(7 downto 0) xor y(7 downto 0);
          c   := std_logic_vector(tex) & std_logic_vector(y(8 downto 1)) &
                 std_logic_vector(not tex);
        when others =>
          c := x"FFFFFF";
      end case;

      if timing.de = '0' then
        c := (others => '0');
      end if;

      video.de  <= timing.de;
      video.hs  <= timing.hs;
      video.vs  <= timing.vs;
      video.rgb <= c;
      if rst = '1' then
        video <= C_VIDEO_IDLE;
      end if;
    end if;
  end process;

end architecture;

-- Reads the frame buffer and enlarges the picture 1.5 times in the middle of
-- the screen (640x480 -> 960x720). Video is 5 clock cycles behind timing.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.video_pkg.all;

entity cam_display is
  generic (
    G_W : positive := 640; -- even
    G_H : positive := 480  -- even
  );
  port (
    clk     : in  std_logic;
    timing  : in  t_timing;
    rd_addr : out std_logic_vector(18 downto 0);
    rd_data : in  std_logic_vector(12 downto 0);
    video   : out t_video
  );
end entity;

architecture rtl of cam_display is
  constant C_X0 : natural := (C_H_ACTIVE - G_W * 3 / 2) / 2;
  constant C_X1 : natural := C_X0 + G_W * 3 / 2;
  constant C_Y0 : natural := (C_V_ACTIVE - G_H * 3 / 2) / 2;
  constant C_Y1 : natural := C_Y0 + G_H * 3 / 2;
  type t_ctl is record
    de, hs, vs, win : std_logic;
  end record;
  type t_pipe is array (1 to 4) of t_ctl;
  signal pipe   : t_pipe := (others => ('0', '0', '0', '0'));
  signal px, py : natural range 0 to 2 := 0; -- 3 screen pixels show 2 camera pixels
  signal sx     : unsigned(9 downto 0) := (others => '0');
  signal base   : unsigned(18 downto 0) := (others => '0');
  signal in_y   : std_logic := '0';
begin

  process (clk)
    variable win : std_logic;
    variable r, b : std_logic_vector(3 downto 0);
    variable g    : std_logic_vector(4 downto 0);
  begin
    if rising_edge(clk) then
      win := '0';
      if timing.de = '1' and timing.x >= C_X0 and timing.x < C_X1
        and timing.y >= C_Y0 and timing.y < C_Y1 then
        win := '1';
      end if;

      rd_addr <= std_logic_vector(base + sx);
      if win = '1' then
        in_y <= '1';
        if px = 2 then px <= 0; else px <= px + 1; end if;
        if px /= 0 then sx <= sx + 1; end if;
      elsif timing.de = '0' then
        px   <= 0;
        sx   <= (others => '0');
        in_y <= '0';
        if in_y = '1' then -- end of a picture line
          if py = 2 then py <= 0; else py <= py + 1; end if;
          if py /= 0 then base <= base + G_W; end if;
        end if;
      end if;
      if timing.vs = '1' then
        py   <= 0;
        base <= (others => '0');
      end if;

      pipe(1) <= (timing.de, timing.hs, timing.vs, win);
      pipe(2 to 4) <= pipe(1 to 3);

      video.de  <= pipe(4).de;
      video.hs  <= pipe(4).hs;
      video.vs  <= pipe(4).vs;
      video.rgb <= (others => '0');
      if pipe(4).win = '1' then
        r := rd_data(12 downto 9);
        g := rd_data(8 downto 4);
        b := rd_data(3 downto 0);
        video.rgb <= r & r & g & g(4 downto 2) & b & b;
      end if;
    end if;
  end process;

end architecture;

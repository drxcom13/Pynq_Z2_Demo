-- Shared video types and parameters.
-- Every video source (pattern generator, later HDMI input or camera) produces t_video
-- and every output (HDMI, later LCD) consumes t_video.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package video_pkg is

  -- 1280x720 @ 60 Hz (CEA-861), positive sync polarity
  constant C_H_ACTIVE : natural := 1280;
  constant C_H_FP     : natural := 110;
  constant C_H_SYNC   : natural := 40;
  constant C_H_BP     : natural := 220;
  constant C_H_TOTAL  : natural := C_H_ACTIVE + C_H_FP + C_H_SYNC + C_H_BP; -- 1650

  constant C_V_ACTIVE : natural := 720;
  constant C_V_FP     : natural := 5;
  constant C_V_SYNC   : natural := 5;
  constant C_V_BP     : natural := 20;
  constant C_V_TOTAL  : natural := C_V_ACTIVE + C_V_FP + C_V_SYNC + C_V_BP; -- 750

  type t_timing is record
    de : std_logic;
    hs : std_logic;
    vs : std_logic;
    x  : unsigned(10 downto 0);
    y  : unsigned(10 downto 0);
  end record;

  type t_video is record
    de  : std_logic;
    hs  : std_logic;
    vs  : std_logic;
    rgb : std_logic_vector(23 downto 0); -- R[23:16] G[15:8] B[7:0]
  end record;

  constant C_TIMING_IDLE : t_timing := ('0', '0', '0', (others => '0'), (others => '0'));
  constant C_VIDEO_IDLE  : t_video  := ('0', '0', '0', (others => '0'));

end package;

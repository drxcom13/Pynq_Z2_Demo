-- HDMI output in DVI mode (video only, no audio or InfoFrames).
library ieee;
use ieee.std_logic_1164.all;
use work.video_pkg.all;

entity hdmi_tx is
  port (
    clk_pix : in  std_logic;
    clk_x5  : in  std_logic;
    rst     : in  std_logic;
    video   : in  t_video;
    clk_p   : out std_logic;
    clk_n   : out std_logic;
    d_p     : out std_logic_vector(2 downto 0);
    d_n     : out std_logic_vector(2 downto 0)
  );
end entity;

architecture rtl of hdmi_tx is
  type t_sym  is array (0 to 2) of std_logic_vector(9 downto 0);
  type t_ctrl is array (0 to 2) of std_logic_vector(1 downto 0);
  signal sym  : t_sym;
  signal ctrl : t_ctrl;
begin

  -- channel 0 = B + syncs, channel 1 = G, channel 2 = R
  ctrl(0) <= video.vs & video.hs;
  ctrl(1) <= "00";
  ctrl(2) <= "00";

  g_ch : for i in 0 to 2 generate
    u_enc : entity work.tmds_encoder
      port map (clk => clk_pix, rst => rst, de => video.de, ctrl => ctrl(i),
                data => video.rgb(8 * i + 7 downto 8 * i), q => sym(i));
    u_ser : entity work.tmds_serializer
      port map (clk_pix => clk_pix, clk_x5 => clk_x5, rst => rst,
                d => sym(i), q_p => d_p(i), q_n => d_n(i));
  end generate;

  u_clk : entity work.tmds_serializer
    port map (clk_pix => clk_pix, clk_x5 => clk_x5, rst => rst,
              d => "0000011111", q_p => clk_p, q_n => clk_n);

end architecture;

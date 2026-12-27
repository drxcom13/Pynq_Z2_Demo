-- OV7670 camera: setup, capture, frame buffer and display as a t_video source.
-- One buffer is shared by writing (about 31 fps) and reading (60 fps), so fast
-- motion can show a horizontal tear.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.video_pkg.all;

entity camera is
  generic (
    G_W       : positive := 640;
    G_H       : positive := 480;
    G_TICK    : positive := 186;      -- see cam_config
    G_WAIT    : positive := 14850000;
    G_SECOND  : positive := 74250000  -- clk cycles per second
  );
  port (
    clk       : in  std_logic; -- pixel clock
    rst       : in  std_logic;
    clk_fast  : in  std_logic; -- 200 MHz
    timing    : in  t_timing;
    test      : in  std_logic; -- '1': camera colour bars
    video     : out t_video;   -- 5 cycles behind timing
    valid     : out std_logic; -- camera is set up and sends frames

    cam_scl   : out std_logic;
    cam_sda   : in  std_logic;
    sda_low   : out std_logic;
    cam_pclk  : in  std_logic;
    cam_vsync : in  std_logic;
    cam_href  : in  std_logic;
    cam_d     : in  std_logic_vector(7 downto 0);

    -- status, clk domain
    ready     : out std_logic;
    id        : out std_logic_vector(15 downto 0);
    width     : out std_logic_vector(11 downto 0);
    height    : out std_logic_vector(11 downto 0);
    fps       : out std_logic_vector(7 downto 0);
    pclk_khz  : out std_logic_vector(15 downto 0);
    activity  : out std_logic_vector(10 downto 0)
  );
end entity;

architecture rtl of camera is
  signal wr_toggle, frame, ready_i, we : std_logic;
  signal wr_addr, wr_addr_q, rd_addr   : std_logic_vector(18 downto 0);
  signal wr_data, wr_data_q, rd_data   : std_logic_vector(12 downto 0);
  signal width_f, height_f : std_logic_vector(11 downto 0);
  signal khz_f     : std_logic_vector(15 downto 0);
  signal act_f     : std_logic_vector(10 downto 0);
  signal tog_sync, frame_sync : std_logic_vector(2 downto 0) := "000";
  signal sec_cnt   : natural range 0 to G_SECOND - 1 := 0;
  signal fps_cnt   : unsigned(7 downto 0) := (others => '0');
  signal lost_cnt  : natural range 0 to G_SECOND / 4 := 0; -- time without frames
  signal frames_ok : std_logic := '0';
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of tog_sync   : signal is "TRUE";
  attribute ASYNC_REG of frame_sync : signal is "TRUE";
begin

  u_config : entity work.cam_config
    generic map (G_TICK => G_TICK, G_WAIT => G_WAIT)
    port map (clk => clk, rst => rst, test => test, scl => cam_scl, sda_in => cam_sda,
              sda_low => sda_low, id => id, ready => ready_i);

  u_capture : entity work.cam_capture
    generic map (G_W => G_W, G_H => G_H)
    port map (clk_fast => clk_fast, pclk => cam_pclk, vsync => cam_vsync, href => cam_href,
              d => cam_d, wr_toggle => wr_toggle, wr_addr => wr_addr, wr_data => wr_data,
              frame => frame, width => width_f, height => height_f, pclk_khz => khz_f,
              activity => act_f);

  process (clk)
  begin
    if rising_edge(clk) then
      -- address and data are stable long before and after the toggle is seen
      tog_sync  <= tog_sync(1 downto 0) & wr_toggle;
      we        <= tog_sync(2) xor tog_sync(1);
      wr_addr_q <= wr_addr;
      wr_data_q <= wr_data;

      frame_sync <= frame_sync(1 downto 0) & frame;
      if sec_cnt = G_SECOND - 1 then
        sec_cnt <= 0;
        fps     <= std_logic_vector(fps_cnt);
        fps_cnt <= (others => '0');
      else
        sec_cnt <= sec_cnt + 1;
        if frame_sync(2) /= frame_sync(1) then fps_cnt <= fps_cnt + 1; end if;
      end if;

      if rst = '1' then
        lost_cnt  <= G_SECOND / 4;
        frames_ok <= '0';
      elsif frame_sync(2) /= frame_sync(1) then
        lost_cnt  <= 0;
        frames_ok <= '1';
      elsif lost_cnt = G_SECOND / 4 then
        frames_ok <= '0';
      else
        lost_cnt <= lost_cnt + 1;
      end if;

      -- quasi-static values from the capture clock domain
      width    <= width_f;
      height   <= height_f;
      pclk_khz <= khz_f;
      activity <= act_f;
    end if;
  end process;

  u_buffer : entity work.frame_buffer
    generic map (G_DEPTH => G_W * G_H)
    port map (clk => clk, we => we, wr_addr => wr_addr_q, wr_data => wr_data_q,
              rd_addr => rd_addr, rd_data => rd_data);

  u_display : entity work.cam_display
    generic map (G_W => G_W, G_H => G_H)
    port map (clk => clk, timing => timing, rd_addr => rd_addr, rd_data => rd_data,
              video => video);

  ready <= ready_i;
  valid <= ready_i and frames_ok;

end architecture;

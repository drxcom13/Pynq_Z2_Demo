-- HDMI test patterns, camera and HDMI input pass-through, buttons, LEDs and debug over JTAG.
-- All logic of the design; the PS clock source is added in pynq_z2_top.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library unisim;
use unisim.vcomponents.all;
use work.video_pkg.all;

entity demo_core is
  generic (
    G_DEBUG      : boolean  := true;    -- false: no ILA/VIO cores (simulation)
    G_BTN_STABLE : positive := 742500;  -- 10 ms
    G_HPD_DELAY  : positive := 14850000; -- 200 ms hot-plug low pulse for the source
    G_RX_RETRY   : positive := 742500;  -- HDMI input settings, see hdmi_rx
    G_RX_WINDOW  : positive := 4096;
    G_RX_RUN     : positive := 64;
    G_RX_STEP    : positive := 1;
    G_RX_EYE     : positive := 6
  );
  port (
    clk_100       : in  std_logic;                    -- 100 MHz from the PS
    clk_200       : in  std_logic;                    -- 200 MHz from the PS
    btn           : in  std_logic_vector(1 downto 0);
    sw            : in  std_logic;                    -- SW0: '1' shows the HDMI input
    led           : out std_logic_vector(3 downto 0);
    led4_r, led4_g, led4_b : out std_logic;
    led5_r, led5_g, led5_b : out std_logic;
    hdmi_tx_clk_p : out std_logic;
    hdmi_tx_clk_n : out std_logic;
    hdmi_tx_d_p   : out std_logic_vector(2 downto 0);
    hdmi_tx_d_n   : out std_logic_vector(2 downto 0);
    hdmi_tx_hpdn  : in  std_logic;                    -- hot-plug detect, inverted on the board
    hdmi_rx_clk_p : in  std_logic;
    hdmi_rx_clk_n : in  std_logic;
    hdmi_rx_d_p   : in  std_logic_vector(2 downto 0);
    hdmi_rx_d_n   : in  std_logic_vector(2 downto 0);
    hdmi_rx_hpd   : out std_logic;                    -- hot-plug to the source
    hdmi_rx_scl   : in  std_logic;                    -- EDID I2C bus
    hdmi_rx_sda   : inout std_logic;
    sw_cam        : in  std_logic := '0';             -- SW1: '1' shows the camera
    cam_xclk      : out std_logic;                    -- OV7670 camera
    cam_scl       : out std_logic;
    cam_sda       : inout std_logic;
    cam_pclk      : in  std_logic := '0';
    cam_vsync     : in  std_logic := '0';
    cam_href      : in  std_logic := '0';
    cam_d         : in  std_logic_vector(7 downto 0) := (others => '0')
  );
end entity;

architecture rtl of demo_core is

  component vio_debug
    port (
      clk        : in  std_logic;
      probe_in0  : in  std_logic_vector(0 downto 0);
      probe_in1  : in  std_logic_vector(0 downto 0);
      probe_in2  : in  std_logic_vector(1 downto 0);
      probe_in3  : in  std_logic_vector(2 downto 0);
      probe_in4  : in  std_logic_vector(0 downto 0);
      probe_in5  : in  std_logic_vector(15 downto 0);
      probe_in6  : in  std_logic_vector(6 downto 0);
      probe_in7  : in  std_logic_vector(11 downto 0);
      probe_in8  : in  std_logic_vector(11 downto 0);
      probe_in9  : in  std_logic_vector(14 downto 0);
      probe_in10 : in  std_logic_vector(17 downto 0);
      probe_in11 : in  std_logic_vector(15 downto 0);
      probe_in12 : in  std_logic_vector(3 downto 0);
      probe_in13 : in  std_logic_vector(15 downto 0);
      probe_in14 : in  std_logic_vector(11 downto 0);
      probe_in15 : in  std_logic_vector(11 downto 0);
      probe_in16 : in  std_logic_vector(7 downto 0);
      probe_in17 : in  std_logic_vector(15 downto 0);
      probe_in18 : in  std_logic_vector(10 downto 0);
      probe_out0 : out std_logic_vector(1 downto 0);
      probe_out1 : out std_logic_vector(0 downto 0);
      probe_out2 : out std_logic_vector(2 downto 0);
      probe_out3 : out std_logic_vector(0 downto 0);
      probe_out4 : out std_logic_vector(3 downto 0);
      probe_out5 : out std_logic_vector(0 downto 0);
      probe_out6 : out std_logic_vector(0 downto 0);
      probe_out7 : out std_logic_vector(0 downto 0);
      probe_out8 : out std_logic_vector(0 downto 0);
      probe_out9 : out std_logic_vector(0 downto 0)
    );
  end component;

  component ila_video
    port (
      clk    : in std_logic;
      probe0 : in std_logic_vector(10 downto 0);
      probe1 : in std_logic_vector(10 downto 0);
      probe2 : in std_logic_vector(0 downto 0);
      probe3 : in std_logic_vector(0 downto 0);
      probe4 : in std_logic_vector(0 downto 0);
      probe5 : in std_logic_vector(23 downto 0);
      probe6 : in std_logic_vector(1 downto 0);
      probe7 : in std_logic_vector(0 downto 0)
    );
  end component;

  signal clk_pix, rst, locked : std_logic; -- internal pixel clock domain
  signal pix_0, x5_0, pix_1, x5_1 : std_logic;
  signal timing    : t_timing;
  signal video     : t_video := C_VIDEO_IDLE; -- internal source: pattern or camera

  -- the pattern is delayed to match the camera path (5 cycles after timing)
  type t_timing_dly is array (1 to 6) of t_timing;
  type t_video_dly  is array (1 to 4) of t_video;
  signal timing_dly : t_timing_dly := (others => C_TIMING_IDLE);
  signal pat_dly    : t_video_dly := (others => C_VIDEO_IDLE);
  signal pat_video, cam_video : t_video;

  -- camera
  signal clk_cam, cam_sda_low, cam_valid, cam_ready : std_logic;
  signal cam_id, cam_khz : std_logic_vector(15 downto 0);
  signal cam_width, cam_height : std_logic_vector(11 downto 0);
  signal cam_fps    : std_logic_vector(7 downto 0);
  signal cam_act    : std_logic_vector(10 downto 0);
  signal sw_cam_sync : std_logic_vector(1 downto 0) := "00";
  signal cam_sel    : std_logic := '0'; -- '1' = camera instead of the pattern
  signal vio_cam_en, vio_cam, vio_cam_test : std_logic_vector(0 downto 0) := "0";
  signal frame_end : std_logic;

  signal btn_level, btn_press : std_logic_vector(1 downto 0);
  signal hpd_sync  : std_logic_vector(1 downto 0) := "00";
  signal vbtn_q    : std_logic_vector(1 downto 0) := "00";
  signal press     : std_logic_vector(1 downto 0) := "00"; -- physical or virtual
  signal pattern   : unsigned(2 downto 0) := (others => '0');
  signal pat_sel   : std_logic_vector(2 downto 0) := (others => '0');
  signal pause     : std_logic := '0';
  signal frame_cnt : unsigned(15 downto 0) := (others => '0');
  signal led_auto  : std_logic_vector(3 downto 0);
  signal pwm_cnt   : unsigned(7 downto 0) := (others => '0');
  signal pwm       : std_logic := '0';

  signal vio_btn    : std_logic_vector(1 downto 0) := "00";
  signal vio_pat_en : std_logic_vector(0 downto 0) := "0";
  signal vio_pat    : std_logic_vector(2 downto 0) := "000";
  signal vio_led_en : std_logic_vector(0 downto 0) := "0";
  signal vio_led    : std_logic_vector(3 downto 0) := "0000";

  signal vio_src_en : std_logic_vector(0 downto 0) := "0";
  signal vio_src    : std_logic_vector(0 downto 0) := "0";

  -- HDMI input
  type t_sync is array (0 to 1) of std_logic_vector(4 downto 0);
  signal clk_rx, clk_rx_raw, rx_locked, rx_valid : std_logic;
  signal rx_aligned : std_logic_vector(2 downto 0);
  signal rx_video   : t_video;
  signal rx_width, rx_height : std_logic_vector(11 downto 0);
  signal rx_taps    : std_logic_vector(14 downto 0);
  signal rx_eyes    : std_logic_vector(17 downto 0);
  signal rx_sync    : t_sync := (others => (others => '0')); -- aligned, valid, locked
  signal rx_ok      : std_logic := '0';
  signal sw_sync    : std_logic_vector(1 downto 0) := "00";
  signal sda_low    : std_logic;
  signal hpd_cnt    : natural range 0 to G_HPD_DELAY := 0;
  signal hpd_out    : std_logic := '0';

  -- frequency meter: input clock / 16 counted for 1 ms, one unit is 16 kHz
  signal rx_div     : unsigned(3 downto 0) := (others => '0');
  signal div_sync   : std_logic_vector(2 downto 0) := "000";
  signal ms_cnt     : natural range 0 to 74249 := 0;
  signal freq_cnt, rx_freq : unsigned(15 downto 0) := (others => '0');

  -- output source selection
  signal src_want, src_sel : std_logic := '0'; -- '1' = HDMI input
  signal tx_hold    : std_logic := '1';
  signal hold_cnt   : unsigned(8 downto 0) := (others => '0');
  signal clk_tx, clk_tx_x5, rst_tx : std_logic;
  signal tx_video   : t_video := C_VIDEO_IDLE;

  attribute ASYNC_REG : string;
  attribute ASYNC_REG of hpd_sync : signal is "TRUE";
  attribute ASYNC_REG of rx_sync  : signal is "TRUE";
  attribute ASYNC_REG of sw_sync  : signal is "TRUE";
  attribute ASYNC_REG of div_sync : signal is "TRUE";
  attribute ASYNC_REG of sw_cam_sync : signal is "TRUE";
begin

  u_clk : entity work.clk_rst
    port map (clk_100 => clk_100, clk_pix => clk_pix, pix_mmcm => pix_0, x5_mmcm => x5_0, clk_cam => clk_cam,
              rst_pix => rst, locked => locked);

  ---------------------------------------------------------------- video
  u_timing : entity work.video_timing
    port map (clk => clk_pix, rst => rst, timing => timing, frame_end => frame_end);

  u_pattern : entity work.pattern_gen
    port map (clk => clk_pix, rst => rst, timing => timing, frame_end => frame_end,
              pattern => pat_sel, pause => pause, video => pat_video);

  ---------------------------------------------------------------- camera
  u_camera : entity work.camera
    port map (clk => clk_pix, rst => rst, clk_fast => clk_200, timing => timing,
              test => vio_cam_test(0), video => cam_video, valid => cam_valid,
              cam_scl => cam_scl, cam_sda => cam_sda, sda_low => cam_sda_low,
              cam_pclk => cam_pclk, cam_vsync => cam_vsync, cam_href => cam_href, cam_d => cam_d,
              ready => cam_ready, id => cam_id, width => cam_width, height => cam_height,
              fps => cam_fps, pclk_khz => cam_khz, activity => cam_act);
  cam_sda <= '0' when cam_sda_low = '1' else 'Z';

  u_xclk : ODDR
    generic map (DDR_CLK_EDGE => "SAME_EDGE")
    port map (C => clk_cam, CE => '1', D1 => '1', D2 => '0', R => '0', S => '0', Q => cam_xclk);

  -- SW1 selects the camera. The source changes between frames, and the pattern
  -- is shown while there is no camera picture.
  process (clk_pix)
  begin
    if rising_edge(clk_pix) then
      sw_cam_sync <= sw_cam_sync(0) & sw_cam;
      timing_dly  <= timing & timing_dly(1 to 5);
      pat_dly     <= pat_video & pat_dly(1 to 3);
      if timing.vs = '1' then
        if vio_cam_en = "1" then
          cam_sel <= vio_cam(0) and cam_valid;
        else
          cam_sel <= sw_cam_sync(1) and cam_valid;
        end if;
      end if;
      if cam_sel = '1' then video <= cam_video; else video <= pat_dly(4); end if;
    end if;
  end process;

  ---------------------------------------------------------------- HDMI input
  u_rx : entity work.hdmi_rx
    generic map (G_RETRY => G_RX_RETRY, G_WINDOW => G_RX_WINDOW, G_RUN => G_RX_RUN,
                 G_TAP_STEP => G_RX_STEP, G_MIN_EYE => G_RX_EYE)
    port map (clk_sys => clk_pix, clk_200 => clk_200, rst_sys => rst,
              clk_p => hdmi_rx_clk_p, clk_n => hdmi_rx_clk_n,
              d_p => hdmi_rx_d_p, d_n => hdmi_rx_d_n,
              clk_raw => clk_rx_raw, clk_pix => clk_rx, pix_mmcm => pix_1, x5_mmcm => x5_1,
              locked => rx_locked, video => rx_video, valid => rx_valid, aligned => rx_aligned,
              width => rx_width, height => rx_height, taps => rx_taps, eyes => rx_eyes);

  u_edid : entity work.edid_slave
    port map (clk => clk_pix, rst => rst, scl => hdmi_rx_scl, sda => hdmi_rx_sda,
              sda_low => sda_low);
  hdmi_rx_sda <= '0' when sda_low = '1' else 'Z';
  hdmi_rx_hpd <= hpd_out;

  process (clk_rx_raw)
  begin
    if rising_edge(clk_rx_raw) then
      rx_div <= rx_div + 1;
    end if;
  end process;

  process (clk_pix)
  begin
    if rising_edge(clk_pix) then
      -- hot-plug goes high once the EDID is ready, so the source reads it again
      if rst = '1' then
        hpd_cnt <= 0;
        hpd_out <= '0';
      elsif hpd_cnt = G_HPD_DELAY then
        hpd_out <= '1';
      else
        hpd_cnt <= hpd_cnt + 1;
      end if;

      div_sync <= div_sync(1 downto 0) & rx_div(3);
      if ms_cnt = 74249 then
        ms_cnt   <= 0;
        rx_freq  <= freq_cnt;
        freq_cnt <= (others => '0');
      else
        ms_cnt <= ms_cnt + 1;
        if div_sync(2) = '0' and div_sync(1) = '1' then freq_cnt <= freq_cnt + 1; end if;
      end if;
    end if;
  end process;

  ---------------------------------------------------------------- output source
  -- SW0 selects the HDMI input. Without a valid input the patterns are shown.
  -- The output is held in reset while its clock is switched.
  process (clk_pix)
  begin
    if rising_edge(clk_pix) then
      rx_sync <= (0 => rx_aligned & rx_valid & rx_locked, 1 => rx_sync(0));
      sw_sync <= sw_sync(0) & sw;
      rx_ok   <= rx_sync(1)(0) and rx_sync(1)(1);
      if vio_src_en = "1" then
        src_want <= vio_src(0) and rx_ok;
      else
        src_want <= sw_sync(1) and rx_ok;
      end if;

      if rst = '1' then
        src_sel  <= '0';
        tx_hold  <= '1';
        hold_cnt <= (others => '0');
      elsif tx_hold = '0' then
        if src_want /= src_sel then
          tx_hold  <= '1';
          hold_cnt <= (others => '0');
        end if;
      else
        hold_cnt <= hold_cnt + 1;
        if hold_cnt = 63 then src_sel <= src_want; end if;
        if hold_cnt = 511 then tx_hold <= '0'; end if;
      end if;
    end if;
  end process;

  u_tx_clk : entity work.tx_clk_mux
    port map (sel => src_sel, rst_in => tx_hold, pix_0 => pix_0, x5_0 => x5_0,
              pix_1 => pix_1, x5_1 => x5_1,
              clk_pix => clk_tx, clk_x5 => clk_tx_x5, rst_out => rst_tx);

  process (clk_tx)
  begin
    if rising_edge(clk_tx) then
      if src_sel = '1' then tx_video <= rx_video; else tx_video <= video; end if;
    end if;
  end process;

  u_hdmi : entity work.hdmi_tx
    port map (clk_pix => clk_tx, clk_x5 => clk_tx_x5, rst => rst_tx, video => tx_video,
              clk_p => hdmi_tx_clk_p, clk_n => hdmi_tx_clk_n,
              d_p => hdmi_tx_d_p, d_n => hdmi_tx_d_n);

  ---------------------------------------------------------------- buttons
  g_btn : for i in 0 to 1 generate
    u_btn : entity work.button
      generic map (G_STABLE => G_BTN_STABLE)
      port map (clk => clk_pix, rst => rst, btn => btn(i),
                level => btn_level(i), pressed => btn_press(i));
  end generate;

  process (clk_pix)
  begin
    if rising_edge(clk_pix) then
      hpd_sync <= hpd_sync(0) & (not hdmi_tx_hpdn);
      vbtn_q   <= vio_btn;
      press    <= btn_press or (vio_btn and not vbtn_q);
      pwm_cnt  <= pwm_cnt + 1;
      if pwm_cnt < 24 then pwm <= '1'; else pwm <= '0'; end if;

      if rst = '1' then
        pattern   <= (others => '0');
        pause     <= '0';
        frame_cnt <= (others => '0');
      else
        if press(0) = '1' then pattern <= pattern + 1; end if;
        if press(1) = '1' then pause <= not pause; end if;
        if frame_end = '1' then frame_cnt <= frame_cnt + 1; end if;
      end if;

      if vio_pat_en = "1" then
        pat_sel <= vio_pat;
      else
        pat_sel <= std_logic_vector(pattern);
      end if;
    end if;
  end process;

  ---------------------------------------------------------------- LEDs
  led_auto(0) <= frame_cnt(5);  -- blinks at about 1 Hz: video is being generated
  led_auto(1) <= locked;        -- clocks locked
  led_auto(2) <= hpd_sync(1);   -- monitor connected
  led_auto(3) <= pause;         -- animation paused
  led <= vio_led when vio_led_en = "1" else led_auto;

  -- LD4: pattern number as a colour (R = bit 2, G = bit 1, B = bit 0)
  led4_r <= pwm and pat_sel(2);
  led4_g <= pwm and pat_sel(1);
  led4_b <= pwm and pat_sel(0);
  -- LD5: red = valid picture on the HDMI input, green = BTN0, blue = BTN1 pressed
  led5_r <= pwm and rx_ok;
  led5_g <= pwm and btn_level(0);
  led5_b <= pwm and btn_level(1);

  ---------------------------------------------------------------- debug (JTAG)
  gen_debug : if G_DEBUG generate
    signal locked_v, hpd_v, pause_v, de_v, hs_v, vs_v, fe_v : std_logic_vector(0 downto 0);
    signal x_v, y_v : std_logic_vector(10 downto 0);
    signal pat_v    : std_logic_vector(2 downto 0);
    signal frame_v  : std_logic_vector(15 downto 0);
    -- quasi-static values from the input clock domain
    signal rx_state_v : std_logic_vector(6 downto 0);
    signal rx_width_v, rx_height_v : std_logic_vector(11 downto 0);
    signal rx_taps_v : std_logic_vector(14 downto 0);
    signal rx_eyes_v : std_logic_vector(17 downto 0);
    signal rx_freq_v : std_logic_vector(15 downto 0);
    signal cam_state_v : std_logic_vector(3 downto 0);
    signal cam_id_v, cam_khz_v : std_logic_vector(15 downto 0);
    signal cam_width_v, cam_height_v : std_logic_vector(11 downto 0);
    signal cam_fps_v : std_logic_vector(7 downto 0);
    signal cam_act_v : std_logic_vector(10 downto 0);
  begin
    locked_v(0) <= locked;
    hpd_v(0)    <= hpd_sync(1);
    pause_v(0)  <= pause;
    de_v(0)     <= video.de;
    hs_v(0)     <= video.hs;
    vs_v(0)     <= video.vs;
    fe_v(0)     <= frame_end;
    x_v         <= std_logic_vector(timing_dly(6).x);
    y_v         <= std_logic_vector(timing_dly(6).y);
    pat_v       <= pat_sel;
    frame_v     <= std_logic_vector(frame_cnt);

    rx_freq_v   <= std_logic_vector(rx_freq);
    process (clk_pix)
    begin
      if rising_edge(clk_pix) then
        -- shown source, SW0, aligned 2..0, valid, clock locked
        rx_state_v  <= src_sel & sw_sync(1) & rx_sync(1);
        rx_width_v  <= rx_width;
        rx_height_v <= rx_height;
        rx_taps_v   <= rx_taps;
        rx_eyes_v   <= rx_eyes;
        cam_state_v <= cam_sel & sw_cam_sync(1) & cam_ready & cam_valid;
      end if;
    end process;

    cam_id_v     <= cam_id;
    cam_khz_v    <= cam_khz;
    cam_width_v  <= cam_width;
    cam_height_v <= cam_height;
    cam_fps_v    <= cam_fps;
    cam_act_v    <= cam_act;

    u_vio : vio_debug
      port map (
        clk => clk_pix,
        probe_in0 => locked_v, probe_in1 => hpd_v, probe_in2 => btn_level,
        probe_in3 => pat_v, probe_in4 => pause_v, probe_in5 => frame_v,
        probe_in6 => rx_state_v, probe_in7 => rx_width_v, probe_in8 => rx_height_v,
        probe_in9 => rx_taps_v, probe_in10 => rx_eyes_v, probe_in11 => rx_freq_v,
        probe_in12 => cam_state_v, probe_in13 => cam_id_v, probe_in14 => cam_width_v,
        probe_in15 => cam_height_v, probe_in16 => cam_fps_v, probe_in17 => cam_khz_v,
        probe_in18 => cam_act_v,
        probe_out0 => vio_btn, probe_out1 => vio_pat_en, probe_out2 => vio_pat,
        probe_out3 => vio_led_en, probe_out4 => vio_led,
        probe_out5 => vio_src_en, probe_out6 => vio_src,
        probe_out7 => vio_cam_en, probe_out8 => vio_cam, probe_out9 => vio_cam_test);

    u_ila : ila_video
      port map (
        clk => clk_pix,
        probe0 => x_v, probe1 => y_v, probe2 => de_v, probe3 => hs_v,
        probe4 => vs_v, probe5 => video.rgb, probe6 => press, probe7 => fe_v);
  end generate;

end architecture;

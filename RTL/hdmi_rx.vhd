-- HDMI input in DVI mode: three TMDS channels -> t_video in the clk_pix domain.
-- Data islands (audio, InfoFrames) are not decoded; the EDID asks for DVI.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library unisim;
use unisim.vcomponents.all;
use work.video_pkg.all;

entity hdmi_rx is
  generic (
    G_RETRY    : positive := 742500;
    G_WINDOW   : positive := 4096;
    G_RUN      : positive := 64;
    G_TAP_STEP : positive := 1;
    G_MIN_EYE  : positive := 6
  );
  port (
    clk_sys  : in  std_logic; -- free-running clock
    clk_200  : in  std_logic; -- IDELAYCTRL reference
    rst_sys  : in  std_logic;
    clk_p    : in  std_logic;
    clk_n    : in  std_logic;
    d_p      : in  std_logic_vector(2 downto 0);
    d_n      : in  std_logic_vector(2 downto 0);

    clk_raw  : out std_logic;
    clk_pix  : out std_logic;
    pix_mmcm : out std_logic;
    x5_mmcm  : out std_logic;
    locked   : out std_logic;
    video    : out t_video;                       -- clk_pix domain
    valid    : out std_logic;                     -- picture size is stable
    aligned  : out std_logic_vector(2 downto 0);
    width    : out std_logic_vector(11 downto 0); -- measured active pixels per line
    height   : out std_logic_vector(11 downto 0); -- measured active lines per frame
    taps     : out std_logic_vector(14 downto 0); -- channel 2, 1, 0
    eyes     : out std_logic_vector(17 downto 0)  -- channel 2, 1, 0
  );
end entity;

architecture rtl of hdmi_rx is
  type t_sym  is array (0 to 2) of std_logic_vector(9 downto 0);
  type t_line is array (0 to 3) of std_logic_vector(10 downto 0); -- token & symbol
  type t_lines is array (0 to 2) of t_line;
  type t_skew is array (0 to 2) of natural range 0 to 3;

  signal clk, clk_x5, locked_i : std_logic;
  signal rst_sr   : std_logic_vector(7 downto 0) := (others => '1');
  signal rst      : std_logic;
  signal raw, sym : t_sym;
  signal token, aligned_i, tap_load : std_logic_vector(2 downto 0);
  signal token_q  : std_logic_vector(2 downto 0) := "000";
  signal hist     : t_lines := (others => (others => (others => '0')));
  signal skew     : t_skew := (0, 0, 0);
  signal arrival  : t_skew := (0, 0, 0);
  signal seen     : std_logic_vector(2 downto 0) := "000";
  signal t        : natural range 0 to 3 := 0;
  signal bonded   : std_logic := '0';
  signal vid      : t_video := C_VIDEO_IDLE;
  signal de_q, vs_q, line_seen : std_logic := '0';
  signal x_cnt, y_cnt, width_i, height_i, width_f : unsigned(11 downto 0) := (others => '0');
  signal good     : unsigned(1 downto 0) := "00";
  signal size_ok  : std_logic := '1';
  signal valid_i  : std_logic := '0';
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rst_sr : signal is "TRUE";

  function decode(s : std_logic_vector(9 downto 0)) return std_logic_vector is
    variable d, r : std_logic_vector(7 downto 0);
  begin
    d := s(7 downto 0);
    if s(9) = '1' then d := not d; end if;
    r(0) := d(0);
    for i in 1 to 7 loop
      if s(8) = '1' then r(i) := d(i) xor d(i - 1); else r(i) := d(i) xnor d(i - 1); end if;
    end loop;
    return r;
  end function;
begin

  u_clk : entity work.hdmi_rx_clk
    generic map (G_RETRY => G_RETRY)
    port map (clk_sys => clk_sys, clk_p => clk_p, clk_n => clk_n, clk_raw => clk_raw,
              clk_pix => clk, clk_x5 => clk_x5, pix_mmcm => pix_mmcm, x5_mmcm => x5_mmcm,
              locked => locked_i);

  u_idelayctrl : IDELAYCTRL port map (REFCLK => clk_200, RST => rst_sys, RDY => open);

  process (clk, locked_i)
  begin
    if locked_i = '0' then
      rst_sr <= (others => '1');
    elsif rising_edge(clk) then
      rst_sr <= rst_sr(6 downto 0) & '0';
    end if;
  end process;
  rst <= rst_sr(7);

  g_ch : for i in 0 to 2 generate
    signal tap : std_logic_vector(4 downto 0);
  begin
    u_des : entity work.tmds_deserializer
      port map (clk_pix => clk, clk_x5 => clk_x5, rst => rst, d_p => d_p(i), d_n => d_n(i),
                tap => tap, tap_load => tap_load(i), q => raw(i));
    u_align : entity work.tmds_aligner
      generic map (G_WINDOW => G_WINDOW, G_RUN => G_RUN, G_TAP_STEP => G_TAP_STEP,
                   G_MIN_EYE => G_MIN_EYE)
      port map (clk => clk, rst => rst, raw => raw(i), tap => tap, tap_load => tap_load(i),
                sym => sym(i), token => token(i), aligned => aligned_i(i),
                eye => eyes(6 * i + 5 downto 6 * i));
    taps(5 * i + 4 downto 5 * i) <= tap;
  end generate;

  -- Channel bonding: the end of blanking must reach all channels together.
  -- Channels that arrive early are delayed by up to 3 pixels.
  process (clk)
    variable start, now_seen : std_logic_vector(2 downto 0);
    variable arr : t_skew;
  begin
    if rising_edge(clk) then
      token_q <= token;
      for i in 0 to 2 loop
        hist(i) <= (token(i) & sym(i)) & hist(i)(0 to 2);
      end loop;

      start    := token_q and not token;
      now_seen := seen;
      arr      := arrival;
      for i in 0 to 2 loop
        if start(i) = '1' and seen(i) = '0' then
          now_seen(i) := '1';
          arr(i)      := t;
        end if;
      end loop;
      arrival <= arr;

      if now_seen = "111" then
        for i in 0 to 2 loop
          skew(i) <= t - arr(i);
        end loop;
        bonded <= '1';
        seen   <= "000";
        t      <= 0;
      elsif now_seen = "000" then
        seen <= "000";
        t    <= 0;
      elsif t = 3 then -- more than 3 pixels apart
        bonded <= '0';
        seen   <= "000";
        t      <= 0;
      else
        seen <= now_seen;
        t    <= t + 1;
      end if;

      if aligned_i /= "111" then
        bonded <= '0';
        seen   <= "000";
        t      <= 0;
      end if;
    end if;
  end process;

  -- Decoding
  process (clk)
    variable s : std_logic_vector(10 downto 0);
    variable tk : std_logic_vector(2 downto 0);
  begin
    if rising_edge(clk) then
      for i in 0 to 2 loop
        s     := hist(i)(skew(i));
        tk(i) := s(10);
        vid.rgb(8 * i + 7 downto 8 * i) <= decode(s(9 downto 0));
        if i = 0 and s(10) = '1' then
          case s(9 downto 0) is
            when "1101010100" => vid.vs <= '0'; vid.hs <= '0';
            when "0010101011" => vid.vs <= '0'; vid.hs <= '1';
            when "0101010100" => vid.vs <= '1'; vid.hs <= '0';
            when others       => vid.vs <= '1'; vid.hs <= '1';
          end case;
        end if;
      end loop;
      if tk = "000" and bonded = '1' then
        vid.de <= '1';
      else
        vid.de  <= '0';
        vid.rgb <= (others => '0');
      end if;
    end if;
  end process;

  -- Picture size measurement. Three equal frames in a row make the input valid.
  process (clk)
  begin
    if rising_edge(clk) then
      if good = 3 then valid_i <= '1'; else valid_i <= '0'; end if;
      de_q <= vid.de;
      vs_q <= vid.vs;

      if vid.de = '1' then
        x_cnt <= x_cnt + 1;
      elsif de_q = '1' then
        x_cnt     <= (others => '0');
        y_cnt     <= y_cnt + 1;
        width_i   <= x_cnt;
        line_seen <= '1';
        if line_seen = '1' and x_cnt /= width_i then size_ok <= '0'; end if;
      end if;

      if vid.vs /= vs_q and y_cnt /= 0 then -- vertical sync after active lines
        height_i  <= y_cnt;
        width_f   <= width_i;
        y_cnt     <= (others => '0');
        line_seen <= '0';
        size_ok   <= '1';
        if size_ok = '1' and y_cnt = height_i and width_i = width_f then
          if good /= 3 then good <= good + 1; end if;
        else
          good <= "00";
        end if;
      end if;

      if rst = '1' or bonded = '0' then
        good      <= "00";
        x_cnt     <= (others => '0');
        y_cnt     <= (others => '0');
        line_seen <= '0';
        size_ok   <= '1';
      end if;
    end if;
  end process;

  clk_pix <= clk;
  locked  <= locked_i;
  video   <= vid;
  valid   <= valid_i;
  aligned <= aligned_i;
  width   <= std_logic_vector(width_f);
  height  <= std_logic_vector(height_i);

end architecture;

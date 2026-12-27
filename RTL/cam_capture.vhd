-- OV7670 parallel input, RGB565. PCLK is on a pin without a clock input, so all
-- lines are sampled with a 200 MHz clock (about 8 samples per PCLK period).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity cam_capture is
  generic (
    G_W : positive := 640;
    G_H : positive := 480
  );
  port (
    clk_fast  : in  std_logic; -- 200 MHz
    pclk      : in  std_logic;
    vsync     : in  std_logic;
    href      : in  std_logic;
    d         : in  std_logic_vector(7 downto 0);
    -- clk_fast domain; stable for a whole pixel (two PCLK periods)
    wr_toggle : out std_logic; -- changes with every pixel
    wr_addr   : out std_logic_vector(18 downto 0);
    wr_data   : out std_logic_vector(12 downto 0); -- R4 G5 B4
    frame     : out std_logic; -- changes with every frame
    width     : out std_logic_vector(11 downto 0);
    height    : out std_logic_vector(11 downto 0);
    pclk_khz  : out std_logic_vector(15 downto 0);
    activity  : out std_logic_vector(10 downto 0)  -- PCLK VSYNC HREF D7..D0: line toggles
  );
end entity;

architecture rtl of cam_capture is
  type t_hist is array (0 to 4) of std_logic_vector(10 downto 0); -- PCLK VSYNC HREF D
  signal pins    : std_logic_vector(10 downto 0);
  signal s       : t_hist := (others => (others => '0'));
  signal pix_en  : std_logic := '0';
  signal cur     : std_logic_vector(9 downto 0) := (others => '0'); -- VSYNC HREF D
  signal vs_q    : std_logic := '0';
  signal second  : std_logic := '0';
  signal first_d : std_logic_vector(7 downto 0) := (others => '0');
  signal x, y    : unsigned(11 downto 0) := (others => '0');
  signal base    : unsigned(18 downto 0) := (others => '0');
  signal tog, frame_i : std_logic := '0';
  signal ms_cnt  : natural range 0 to 199999 := 0;
  signal act_cnt : natural range 0 to 127 := 0;
  signal khz     : unsigned(15 downto 0) := (others => '0');
  signal act     : std_logic_vector(10 downto 0) := (others => '0');
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of s : signal is "TRUE";

  -- One bit less per colour; a checkerboard rounds up and down to hide the steps
  function reduce(v : std_logic_vector; up : std_logic) return std_logic_vector is
    variable u : unsigned(v'length - 1 downto 0) := unsigned(v);
  begin
    if up = '1' and u /= (u'range => '1') then u := u + 1; end if;
    return std_logic_vector(u(u'high downto 1));
  end function;
begin

  pins <= pclk & vsync & href & d;

  process (clk_fast)
    variable rgb : std_logic_vector(15 downto 0);
    variable up  : std_logic;
  begin
    if rising_edge(clk_fast) then
      s <= pins & s(0 to 3);

      -- rising PCLK edge between samples 3 and 2; sample 3 still has valid data
      pix_en <= s(1)(10) and s(2)(10) and not s(3)(10) and not s(4)(10);
      cur    <= s(3)(9 downto 0);

      if pix_en = '1' then
        vs_q <= cur(9);
        if cur(9) = '1' then
          if vs_q = '0' then -- frame finished
            frame_i <= not frame_i;
            height  <= std_logic_vector(y);
          end if;
          x      <= (others => '0');
          y      <= (others => '0');
          base   <= (others => '0');
          second <= '0';
        elsif cur(8) = '1' then
          second <= not second;
          if second = '0' then
            first_d <= cur(7 downto 0);
          else
            rgb := first_d & cur(7 downto 0);
            up  := x(0) xor y(0);
            if x < G_W and y < G_H then
              wr_addr <= std_logic_vector(base + x);
              wr_data <= reduce(rgb(15 downto 11), up) & reduce(rgb(10 downto 5), up)
                         & reduce(rgb(4 downto 0), up);
              tog     <= not tog;
            end if;
            if x /= 4095 then x <= x + 1; end if;
          end if;
        else
          second <= '0';
          if x /= 0 then -- line finished
            width <= std_logic_vector(x);
            x     <= (others => '0');
            if y < G_H then base <= base + G_W; end if;
            if y /= 4095 then y <= y + 1; end if;
          end if;
        end if;
      end if;

      -- diagnostics: PCLK pulses in 1 ms, lines that changed within 128 ms
      act <= act or (s(2) xor s(3));
      if pix_en = '1' then khz <= khz + 1; end if;
      if ms_cnt = 199999 then
        ms_cnt   <= 0;
        pclk_khz <= std_logic_vector(khz);
        khz      <= (others => '0');
        if act_cnt = 127 then
          act_cnt  <= 0;
          activity <= act;
          act      <= (others => '0');
        else
          act_cnt <= act_cnt + 1;
        end if;
      else
        ms_cnt <= ms_cnt + 1;
      end if;
    end if;
  end process;

  wr_toggle <= tog;
  frame     <= frame_i;

end architecture;

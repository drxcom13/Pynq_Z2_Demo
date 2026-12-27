-- Finds the word boundary and the best sampling point of one TMDS channel.
-- Every word offset (0..9) is tried with every delay tap. A setting passes when
-- a long run of control tokens (blanking) is received within the time window.
-- The middle of the widest group of passing taps is then used.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tmds_aligner is
  generic (
    G_WINDOW   : positive := 4096; -- pixels per setting, must exceed one video line
    G_RUN      : positive := 64;   -- required consecutive control tokens
    G_TAP_STEP : positive := 1;
    G_MIN_EYE  : positive := 6     -- required number of passing settings in a row
  );
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;
    raw      : in  std_logic_vector(9 downto 0);
    tap      : out std_logic_vector(4 downto 0);
    tap_load : out std_logic;
    sym      : out std_logic_vector(9 downto 0);
    token    : out std_logic; -- sym is a control token
    aligned  : out std_logic;
    eye      : out std_logic_vector(5 downto 0) -- width of the eye in tap steps
  );
end entity;

architecture rtl of tmds_aligner is
  type t_state is (SETTLE, WATCH, NEXT_SETTING, DECIDE, TRACK);
  signal state  : t_state := SETTLE;
  signal prev   : std_logic_vector(9 downto 0) := (others => '0');
  signal sym_i  : std_logic_vector(9 downto 0) := (others => '0');
  signal tok_i  : std_logic := '0';
  signal offset : natural range 0 to 9 := 0;
  signal tap_i  : natural range 0 to 31 := 0;
  signal run    : natural range 0 to G_RUN := 0;
  signal hit    : std_logic := '0';
  signal cnt    : natural range 0 to 4 * G_WINDOW := 0;
  signal pass_n, best_n         : natural range 0 to 32 := 0;
  signal pass_start, best_start : natural range 0 to 31 := 0;
  signal best_offset            : natural range 0 to 9 := 0;

  function is_token(s : std_logic_vector(9 downto 0)) return std_logic is
  begin
    if s = "1101010100" or s = "0010101011" or s = "0101010100" or s = "1010101011" then
      return '1';
    end if;
    return '0';
  end function;
begin

  process (clk)
    variable w : std_logic_vector(19 downto 0);
    variable s : std_logic_vector(9 downto 0);
    variable n : natural range 0 to 32;
  begin
    if rising_edge(clk) then
      -- word selection
      prev  <= raw;
      w     := raw & prev;
      s     := w(offset + 9 downto offset);
      sym_i <= s;
      tok_i <= is_token(s);

      -- control token run length
      hit <= '0';
      if tok_i = '0' or state = SETTLE then
        run <= 0;
      elsif run = G_RUN then
        hit <= '1';
      else
        run <= run + 1;
      end if;

      tap_load <= '0';
      aligned  <= '0';

      case state is
        when SETTLE =>
          tap_load <= '1';
          if cnt = 15 then
            cnt   <= 0;
            state <= WATCH;
          else
            cnt <= cnt + 1;
          end if;

        when WATCH =>
          if hit = '1' or cnt = G_WINDOW then
            cnt <= 0;
            n   := 0;
            if hit = '1' then
              n := pass_n + 1;
              if pass_n = 0 then pass_start <= tap_i; end if;
            end if;
            pass_n <= n;
            state  <= NEXT_SETTING;
          else
            cnt <= cnt + 1;
          end if;

        when NEXT_SETTING =>
          if pass_n > best_n then
            best_n      <= pass_n;
            best_start  <= pass_start;
            best_offset <= offset;
          end if;
          state <= SETTLE;
          if tap_i + G_TAP_STEP <= 31 then
            tap_i <= tap_i + G_TAP_STEP;
          else
            tap_i  <= 0;
            pass_n <= 0;
            if offset = 9 then
              offset <= 0;
              state  <= DECIDE;
            else
              offset <= offset + 1;
            end if;
          end if;

        when DECIDE =>
          eye    <= std_logic_vector(to_unsigned(best_n, 6));
          best_n <= 0;
          cnt    <= 0;
          if best_n >= G_MIN_EYE then
            offset <= best_offset;
            tap_i  <= best_start + (best_n - 1) * G_TAP_STEP / 2;
            state  <= TRACK;
          else
            state <= SETTLE;
          end if;

        when TRACK =>
          tap_load <= '1';
          if hit = '1' then
            cnt <= 0;
          elsif cnt = 4 * G_WINDOW then -- blanking lost: search again
            cnt    <= 0;
            tap_i  <= 0;
            offset <= 0;
            pass_n <= 0;
            state  <= SETTLE;
          else
            cnt <= cnt + 1;
          end if;
          aligned <= '1';
      end case;

      if rst = '1' then
        state   <= SETTLE;
        cnt     <= 0;
        tap_i   <= 0;
        offset  <= 0;
        pass_n  <= 0;
        best_n  <= 0;
        eye     <= (others => '0');
        aligned <= '0';
      end if;
    end if;
  end process;

  tap   <= std_logic_vector(to_unsigned(tap_i, 5));
  sym   <= sym_i;
  token <= tok_i;

end architecture;

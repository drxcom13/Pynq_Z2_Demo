-- Video counters and sync signals.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.video_pkg.all;

entity video_timing is
  port (
    clk       : in  std_logic;
    rst       : in  std_logic;
    timing    : out t_timing;
    frame_end : out std_logic -- 1-cycle pulse right after the last active pixel
  );
end entity;

architecture rtl of video_timing is
  signal h : unsigned(10 downto 0) := (others => '0');
  signal v : unsigned(10 downto 0) := (others => '0');
begin

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        h         <= (others => '0');
        v         <= (others => '0');
        timing    <= C_TIMING_IDLE;
        frame_end <= '0';
      else
        if h = C_H_TOTAL - 1 then
          h <= (others => '0');
          if v = C_V_TOTAL - 1 then
            v <= (others => '0');
          else
            v <= v + 1;
          end if;
        else
          h <= h + 1;
        end if;

        timing <= C_TIMING_IDLE;
        timing.x <= h;
        timing.y <= v;
        if h < C_H_ACTIVE and v < C_V_ACTIVE then
          timing.de <= '1';
        end if;
        if h >= C_H_ACTIVE + C_H_FP and h < C_H_ACTIVE + C_H_FP + C_H_SYNC then
          timing.hs <= '1';
        end if;
        -- VSYNC changes together with the HSYNC leading edge, as CEA-861 requires
        if (v = C_V_ACTIVE + C_V_FP and h >= C_H_ACTIVE + C_H_FP) or
           (v > C_V_ACTIVE + C_V_FP and v < C_V_ACTIVE + C_V_FP + C_V_SYNC) or
           (v = C_V_ACTIVE + C_V_FP + C_V_SYNC and h < C_H_ACTIVE + C_H_FP) then
          timing.vs <= '1';
        end if;

        frame_end <= '0';
        if h = C_H_ACTIVE and v = C_V_ACTIVE - 1 then
          frame_end <= '1';
        end if;
      end if;
    end if;
  end process;

end architecture;

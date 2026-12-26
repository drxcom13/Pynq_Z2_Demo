-- TMDS 8b/10b encoder (DVI 1.0, section 3.2.2). Latency: 2 clock cycles.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tmds_encoder is
  port (
    clk  : in  std_logic;
    rst  : in  std_logic;
    de   : in  std_logic;
    ctrl : in  std_logic_vector(1 downto 0); -- C1 C0
    data : in  std_logic_vector(7 downto 0);
    q    : out std_logic_vector(9 downto 0)  -- bit 0 is sent first
  );
end entity;

architecture rtl of tmds_encoder is
  signal qm     : std_logic_vector(8 downto 0) := (others => '0');
  signal de_q   : std_logic := '0';
  signal ctrl_q : std_logic_vector(1 downto 0) := "00";
  signal disp   : signed(4 downto 0) := (others => '0');

  function ones(v : std_logic_vector) return natural is
    variable n : natural range 0 to v'length := 0;
  begin
    for i in v'range loop
      if v(i) = '1' then n := n + 1; end if;
    end loop;
    return n;
  end function;
begin

  process (clk)
    variable n1 : natural range 0 to 8;
    variable m  : std_logic_vector(8 downto 0);
  begin
    if rising_edge(clk) then
      n1   := ones(data);
      m(0) := data(0);
      if n1 > 4 or (n1 = 4 and data(0) = '0') then
        for i in 1 to 7 loop m(i) := m(i - 1) xnor data(i); end loop;
        m(8) := '0';
      else
        for i in 1 to 7 loop m(i) := m(i - 1) xor data(i); end loop;
        m(8) := '1';
      end if;
      qm     <= m;
      de_q   <= de;
      ctrl_q <= ctrl;
    end if;
  end process;

  process (clk)
    variable d : signed(4 downto 0); -- (ones - zeros) in qm[7:0]
  begin
    if rising_edge(clk) then
      if rst = '1' or de_q = '0' then
        disp <= (others => '0');
        case ctrl_q is
          when "00"   => q <= "1101010100";
          when "01"   => q <= "0010101011";
          when "10"   => q <= "0101010100";
          when others => q <= "1010101011";
        end case;
      else
        d := to_signed(2 * ones(qm(7 downto 0)) - 8, 5);
        if disp = 0 or d = 0 then
          q(9) <= not qm(8);
          q(8) <= qm(8);
          if qm(8) = '1' then
            q(7 downto 0) <= qm(7 downto 0);
            disp <= disp + d;
          else
            q(7 downto 0) <= not qm(7 downto 0);
            disp <= disp - d;
          end if;
        elsif (disp > 0) = (d > 0) then
          q(9) <= '1';
          q(8) <= qm(8);
          q(7 downto 0) <= not qm(7 downto 0);
          if qm(8) = '1' then
            disp <= disp + 2 - d;
          else
            disp <= disp - d;
          end if;
        else
          q(9) <= '0';
          q(8) <= qm(8);
          q(7 downto 0) <= qm(7 downto 0);
          if qm(8) = '1' then
            disp <= disp + d;
          else
            disp <= disp + d - 2;
          end if;
        end if;
      end if;
    end if;
  end process;

end architecture;

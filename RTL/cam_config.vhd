-- OV7670 setup over SCCB (I2C-like, 7-bit address 0x21, about 100 kHz).
-- The camera is polled a few times per second. When it answers but is not set
-- up yet (first start, or reconnected), the whole register table is written.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity cam_config is
  generic (
    G_TICK : positive := 186;      -- clk cycles per quarter of an SCCB bit
    G_WAIT : positive := 14850000  -- clk cycles between polls (200 ms), > 1 ms
  );
  port (
    clk     : in  std_logic;
    rst     : in  std_logic;
    test    : in  std_logic;                     -- '1': camera colour bars
    scl     : out std_logic;
    sda_in  : in  std_logic;
    sda_low : out std_logic;                     -- '1' pulls SIO_D low
    id      : out std_logic_vector(15 downto 0); -- PID & VER, 0x7673 for OV7670
    ready   : out std_logic                      -- camera found and set up
  );
end entity;

architecture rtl of cam_config is
  type t_table is array (natural range <>) of std_logic_vector(15 downto 0); -- register & value
  constant C_TABLE : t_table := (
    x"1140", -- CLKRC: internal clock = XCLK
    x"6B0A", -- DBLV: PLL bypassed
    x"3A04", -- TSLB: no automatic window
    x"1204", -- COM7: VGA, RGB
    x"8C00", -- RGB444 off
    x"40D0", -- COM15: RGB565, full range
    -- window 640x480
    x"1713", x"1801", x"32B6", x"1902", x"1A7A", x"030A",
    x"0C00", x"3E00", x"703A", x"7135", x"7211", x"73F0", x"A202", x"1500",
    -- gamma curve
    x"7A20", x"7B10", x"7C1E", x"7D35", x"7E5A", x"7F69", x"8076", x"8180",
    x"8288", x"838F", x"8496", x"85A3", x"86AF", x"87C4", x"88D7", x"89E8",
    -- automatic exposure and gain
    x"13E0", x"0000", x"1000", x"0D40", x"1438", x"A505", x"AB07", x"2495",
    x"2533", x"26E3", x"9F78", x"A068", x"A103", x"A6D8", x"A7D8", x"A8F0",
    x"A990", x"AA94", x"13E5",
    -- analogue and reserved settings recommended for this sensor
    x"0E61", x"0F4B", x"1602", x"1E07", x"2102", x"2291", x"2907", x"330B",
    x"350B", x"371D", x"3871", x"392A", x"3C78", x"4D40", x"4E20", x"6900",
    x"7410", x"8D4F", x"8E00", x"8F00", x"9000", x"9100", x"9600", x"9A00",
    x"B084", x"B10C", x"B20E", x"B382", x"B80A",
    -- automatic white balance
    x"430A", x"44F0", x"4534", x"4658", x"4728", x"483A", x"5988", x"5A88",
    x"5B44", x"5C67", x"5D49", x"5E0E", x"6C0A", x"6D55", x"6E11", x"6F9F",
    x"6A40", x"0140", x"0260", x"13E7",
    -- colour matrix for RGB
    x"4FB3", x"50B3", x"5100", x"523D", x"53A7", x"54E4", x"589E",
    x"3DC0", x"4108", x"3F00", x"7505", x"76E1", x"4C00", x"7701", x"4B09",
    x"C960", x"4138", x"5640",
    -- 50/60 Hz light flicker detection and banding filter
    x"3411", x"3B12", x"A488", x"9600", x"9730", x"9820", x"9930", x"9A84",
    x"9B29", x"9C03", x"9D4C", x"9E3F", x"7804");

  type t_state is (POWER_UP, CHECK, CHECK_DONE, SETUP, SETUP_DONE, IDLE, RUN);
  type t_phase is (P_START, P_BITS, P_STOP);
  signal state, ret : t_state := POWER_UP;
  signal phase  : t_phase := P_START;
  signal wait_n : natural range 0 to G_WAIT := 0;
  signal tick   : natural range 0 to G_TICK - 1 := 0;
  signal q      : unsigned(1 downto 0) := "00";
  signal tx     : std_logic_vector(26 downto 0) := (others => '1');
  signal rx     : std_logic_vector(7 downto 0) := (others => '1');
  signal bits   : natural range 0 to 27 := 0; -- length of the message
  signal bit_n  : natural range 0 to 27 := 0;
  signal step   : natural range 0 to 255 := 0;
  signal pid, ver, com15, com17 : std_logic_vector(7 downto 0) := (others => '0');
  signal sda_sync : std_logic_vector(1 downto 0) := "11";
  signal scl_i  : std_logic := '1';
  signal sda_i  : std_logic := '1';
  signal com17_want : std_logic_vector(7 downto 0) := (others => '0');
  signal ready_i : std_logic := '0';
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of sda_sync : signal is "TRUE";

  type t_regs is array (0 to 3) of std_logic_vector(7 downto 0);
  constant C_POLL : t_regs := (x"0A", x"0B", x"40", x"42"); -- PID, VER, COM15, COM17
begin

  process (clk)
    -- message bytes, each followed by a released acknowledge bit
    procedure send3(reg, val : std_logic_vector(7 downto 0)) is
    begin
      tx   <= x"42" & '1' & reg & '1' & val & '1';
      bits <= 27;
    end procedure;
  begin
    if rising_edge(clk) then
      sda_sync   <= sda_sync(0) & sda_in;
      com17_want <= "0000" & test & "000";

      case state is
        when POWER_UP | IDLE =>
          if wait_n = G_WAIT then
            wait_n <= 0;
            step   <= 0;
            state  <= CHECK;
          else
            wait_n <= wait_n + 1;
          end if;

        -- steps 0..7: write the register number, then read the value
        when CHECK =>
          if step mod 2 = 0 then
            tx   <= x"42" & '1' & C_POLL(step / 2) & '1' & "111111111";
            bits <= 18;
          else
            tx   <= x"43" & '1' & x"FF" & '1' & "111111111"; -- NACK ends the read
            bits <= 18;
          end if;
          ret   <= CHECK_DONE;
          state <= RUN;

        when CHECK_DONE =>
          case step is
            when 1      => pid   <= rx;
            when 3      => ver   <= rx;
            when 5      => com15 <= rx;
            when 7      => com17 <= rx;
            when others => null;
          end case;
          if step = 8 then
            step <= 0;
            if pid /= x"76" then
              ready_i <= '0';
              state   <= IDLE;
            elsif com15 /= x"D0" or (com17 and x"08") /= com17_want then
              ready_i <= '0';
              state   <= SETUP;
            else
              ready_i <= '1';
              state   <= IDLE;
            end if;
          else
            step <= step + 1;
            if step /= 7 then state <= CHECK; end if;
          end if;

        -- step 0: reset, step 1: colour bars on or off, then the table
        when SETUP =>
          if step = 0 then
            send3(x"12", x"80");
          elsif step = 1 then
            send3(x"42", com17_want);
          else
            send3(C_TABLE(step - 2)(15 downto 8), C_TABLE(step - 2)(7 downto 0));
          end if;
          ret   <= SETUP_DONE;
          state <= RUN;

        when SETUP_DONE =>
          if step = 0 and wait_n /= G_WAIT / 20 then -- settle after reset
            wait_n <= wait_n + 1;
          else
            wait_n <= 0;
            if step = C_TABLE'length + 1 then
              step  <= 0;
              state <= IDLE;
            else
              step  <= step + 1;
              state <= SETUP;
            end if;
          end if;

        when RUN =>
          if tick /= G_TICK - 1 then
            tick <= tick + 1;
          else
            tick <= 0;
            q    <= q + 1;
            case phase is
              when P_START => -- SIO_D falls while SIO_C is high
                case q is
                  when "00"   => scl_i <= '1'; sda_i <= '1';
                  when "01"   => null;
                  when "10"   => sda_i <= '0';
                  when others => scl_i <= '0'; phase <= P_BITS; bit_n <= 0;
                end case;
              when P_BITS =>
                case q is
                  when "00"   => sda_i <= tx(26); tx <= tx(25 downto 0) & '1';
                  when "01"   => scl_i <= '1';
                  when "10"   =>
                    if bit_n >= 9 and bit_n < 17 then -- second byte
                      rx <= rx(6 downto 0) & sda_sync(1);
                    end if;
                  when others =>
                    scl_i <= '0';
                    if bit_n = bits - 1 then phase <= P_STOP; else bit_n <= bit_n + 1; end if;
                end case;
              when P_STOP => -- SIO_D rises while SIO_C is high
                case q is
                  when "00"   => sda_i <= '0';
                  when "01"   => scl_i <= '1';
                  when "10"   => sda_i <= '1';
                  when others => phase <= P_START; state <= ret;
                end case;
            end case;
          end if;
      end case;

      if rst = '1' then
        state   <= POWER_UP;
        phase   <= P_START;
        wait_n  <= 0;
        tick    <= 0;
        q       <= "00";
        step    <= 0;
        scl_i   <= '1';
        sda_i   <= '1';
        ready_i <= '0';
      end if;
    end if;
  end process;

  scl     <= scl_i;
  sda_low <= not sda_i;
  id      <= pid & ver;
  ready   <= ready_i;

end architecture;

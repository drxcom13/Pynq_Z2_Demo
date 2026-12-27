-- PYNQ-Z2 top level: processing system (clock source) and the demo core.
-- The PS supplies stable 100 MHz and 200 MHz clocks. The 125 MHz clock on pin H16 comes
-- from the Ethernet PHY and drops out periodically while no network link is up.
library ieee;
use ieee.std_logic_1164.all;

entity pynq_z2_top is
  port (
    btn           : in    std_logic_vector(1 downto 0);
    led           : out   std_logic_vector(3 downto 0);
    led4_r, led4_g, led4_b : out std_logic;
    led5_r, led5_g, led5_b : out std_logic;
    hdmi_tx_clk_p : out   std_logic;
    hdmi_tx_clk_n : out   std_logic;
    hdmi_tx_d_p   : out   std_logic_vector(2 downto 0);
    hdmi_tx_d_n   : out   std_logic_vector(2 downto 0);
    hdmi_tx_hpdn  : in    std_logic;
    sw            : in    std_logic;
    hdmi_rx_clk_p : in    std_logic;
    hdmi_rx_clk_n : in    std_logic;
    hdmi_rx_d_p   : in    std_logic_vector(2 downto 0);
    hdmi_rx_d_n   : in    std_logic_vector(2 downto 0);
    hdmi_rx_hpd   : out   std_logic;
    hdmi_rx_scl   : in    std_logic;
    hdmi_rx_sda   : inout std_logic;
    sw_cam        : in    std_logic;
    cam_xclk      : out   std_logic;
    cam_scl       : out   std_logic;
    cam_sda       : inout std_logic;
    cam_pclk      : in    std_logic;
    cam_vsync     : in    std_logic;
    cam_href      : in    std_logic;
    cam_d         : in    std_logic_vector(7 downto 0);

    -- dedicated PS pins
    DDR_addr          : inout std_logic_vector(14 downto 0);
    DDR_ba            : inout std_logic_vector(2 downto 0);
    DDR_cas_n         : inout std_logic;
    DDR_ck_n          : inout std_logic;
    DDR_ck_p          : inout std_logic;
    DDR_cke           : inout std_logic;
    DDR_cs_n          : inout std_logic;
    DDR_dm            : inout std_logic_vector(3 downto 0);
    DDR_dq            : inout std_logic_vector(31 downto 0);
    DDR_dqs_n         : inout std_logic_vector(3 downto 0);
    DDR_dqs_p         : inout std_logic_vector(3 downto 0);
    DDR_odt           : inout std_logic;
    DDR_ras_n         : inout std_logic;
    DDR_reset_n       : inout std_logic;
    DDR_we_n          : inout std_logic;
    FIXED_IO_ddr_vrn  : inout std_logic;
    FIXED_IO_ddr_vrp  : inout std_logic;
    FIXED_IO_mio      : inout std_logic_vector(53 downto 0);
    FIXED_IO_ps_clk   : inout std_logic;
    FIXED_IO_ps_porb  : inout std_logic;
    FIXED_IO_ps_srstb : inout std_logic
  );
end entity;

architecture rtl of pynq_z2_top is
  signal clk_100, clk_200 : std_logic;
begin

  u_ps : entity work.ps_system_wrapper
    port map (
      clk_100           => clk_100,
      clk_200           => clk_200,
      DDR_addr          => DDR_addr,
      DDR_ba            => DDR_ba,
      DDR_cas_n         => DDR_cas_n,
      DDR_ck_n          => DDR_ck_n,
      DDR_ck_p          => DDR_ck_p,
      DDR_cke           => DDR_cke,
      DDR_cs_n          => DDR_cs_n,
      DDR_dm            => DDR_dm,
      DDR_dq            => DDR_dq,
      DDR_dqs_n         => DDR_dqs_n,
      DDR_dqs_p         => DDR_dqs_p,
      DDR_odt           => DDR_odt,
      DDR_ras_n         => DDR_ras_n,
      DDR_reset_n       => DDR_reset_n,
      DDR_we_n          => DDR_we_n,
      FIXED_IO_ddr_vrn  => FIXED_IO_ddr_vrn,
      FIXED_IO_ddr_vrp  => FIXED_IO_ddr_vrp,
      FIXED_IO_mio      => FIXED_IO_mio,
      FIXED_IO_ps_clk   => FIXED_IO_ps_clk,
      FIXED_IO_ps_porb  => FIXED_IO_ps_porb,
      FIXED_IO_ps_srstb => FIXED_IO_ps_srstb);

  u_core : entity work.demo_core
    port map (
      clk_100       => clk_100,
      clk_200       => clk_200,
      sw            => sw,
      btn           => btn,
      led           => led,
      led4_r        => led4_r,
      led4_g        => led4_g,
      led4_b        => led4_b,
      led5_r        => led5_r,
      led5_g        => led5_g,
      led5_b        => led5_b,
      hdmi_tx_clk_p => hdmi_tx_clk_p,
      hdmi_tx_clk_n => hdmi_tx_clk_n,
      hdmi_tx_d_p   => hdmi_tx_d_p,
      hdmi_tx_d_n   => hdmi_tx_d_n,
      hdmi_tx_hpdn  => hdmi_tx_hpdn,
      hdmi_rx_clk_p => hdmi_rx_clk_p,
      hdmi_rx_clk_n => hdmi_rx_clk_n,
      hdmi_rx_d_p   => hdmi_rx_d_p,
      hdmi_rx_d_n   => hdmi_rx_d_n,
      hdmi_rx_hpd   => hdmi_rx_hpd,
      hdmi_rx_scl   => hdmi_rx_scl,
      hdmi_rx_sda   => hdmi_rx_sda,
      sw_cam        => sw_cam,
      cam_xclk      => cam_xclk,
      cam_scl       => cam_scl,
      cam_sda       => cam_sda,
      cam_pclk      => cam_pclk,
      cam_vsync     => cam_vsync,
      cam_href      => cam_href,
      cam_d         => cam_d);

end architecture;

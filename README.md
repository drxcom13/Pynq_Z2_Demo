# Pynq_Z2_Demo

HDMI test patterns, HDMI input pass-through and an OV7670 camera, shown at 1280x720 @ 60 Hz on the PYNQ-Z2 board (xc7z020clg400-1), with buttons, LEDs and debug over JTAG. Built with Vivado 2021.2, written in VHDL. The video logic runs in the PL. The processor (PS) supplies the clocks and runs no program.

**Status:** working on the board. Picture on a monitor, hot-plug detection, pattern selection and a stable 60 Hz frame rate are confirmed on hardware. The HDMI input is confirmed with a real 1280x720 source. The camera is set up and delivers a stable 640x480 picture at 31 frames per second on hardware; picture quality on the monitor is still to be reviewed.

## Block diagram

![Block diagram](Doc/block_diagram.png)

- **Clock:** the block design `ps_system` holds the processor with the PYNQ-Z2 board preset (DDR, UART, Ethernet and other peripherals) and supplies 100 MHz and 200 MHz to the PL.
- **Video:** `video_timing` counts pixels and lines, `pattern_gen` draws the selected pattern, and `hdmi_tx` encodes it and drives the HDMI connector.
- **HDMI input:** `hdmi_rx` recovers the clock and pixels from HDMI IN, and `edid_slave` tells the source to send 1280x720 @ 60 Hz in DVI mode. SW0 selects this picture for HDMI OUT, which then runs from the input clock, so no frame buffer is needed.
- **Camera:** `camera` sets up the OV7670 over SCCB, stores its 640x480 picture in block RAM and shows it enlarged to 960x720. SW1 selects it instead of the test patterns.
- **Control:** the buttons select the pattern and pause the animation, and the LEDs show the status. The pattern changes between frames, so there is no tearing.
- **Debug:** VIO and ILA are reached from Vivado over the same USB cable that is used for programming.
- **Dashed lines:** planned extensions, not implemented yet.

The editable drawing is `Doc/block_diagram.svg`.

## Building

Run these commands in PowerShell from the repository folder:

```powershell
& C:\Xilinx\Vivado\2021.2\bin\vivado.bat -mode batch -source Scripts/create_project.tcl -tclargs C:/Vivado_Work/Pynq_Z2_Demo
```

```powershell
& C:\Xilinx\Vivado\2021.2\bin\vivado.bat -mode batch -source Scripts/build.tcl -tclargs C:/Vivado_Work/Pynq_Z2_Demo
```

`create_project.tcl` creates `C:/Vivado_Work/Pynq_Z2_Demo/Pynq_Z2_Demo.xpr`, which you can open in Vivado. It overwrites any existing project settings in that folder. The project uses the source files from this repository, so editing them in Vivado changes the files here.

`build.tcl` copies the bitstream, the debug probes file and the PS init script to `Output` and the reports to `Doc/reports`. If you build from the Vivado window instead, the bitstream is in `Pynq_Z2_Demo.runs/impl_1` in the working folder.

The working folder must be outside OneDrive. OneDrive marks Vivado folders as read-only during a run, and synthesis then fails with "is not writable". Without `-tclargs` the project goes to `Work_Dir` in this folder.

## Programming

1. Set jumper JP1 to JTAG, connect USB to PROG UART (J8) and a monitor to HDMI OUT (J11).
2. Run in PowerShell from the repository folder:

```powershell
& C:\Xilinx\Vitis\2021.2\bin\xsct.bat Scripts/program.tcl
```

The script configures the processor and its clocks, then programs the PL. Programming the bitstream alone from the Vivado Hardware Manager is not enough after power-up: the PS clock is not running yet, so LD1 stays off and the debug cores are not found. Once the script has run, later bitstreams can be loaded from the Hardware Manager until the board is powered off.

To print the live status (clocks, hot-plug, frame counter):

```powershell
& C:\Xilinx\Vivado\2021.2\bin\vivado.bat -mode batch -source Scripts/status.tcl
```

The configuration is lost when the board is powered off.

## Camera connection

OV7670 module on the Raspberry Pi header. Connect it with the board switched off.

| Camera | FPGA pin | Header pin | Camera | FPGA pin | Header pin |
|---|---|---|---|---|---|
| 3V3 | - | 1 | D7 | V10 | 21 |
| GND | - | 9 | D6 | V8 | 19 |
| RESET | 3.3 V | 17 | D5 | U19 | 26 |
| PWDN | GND | 25 | D4 | F19 | 24 |
| SIO_C | W19 | 5 | D3 | Y19 | 29 |
| SIO_D | W18 | 3 | D2 | Y16 | 27 |
| VSYNC | V6 | 8 | D1 | B20 | 32 |
| HREF | Y18 | 7 | D0 | W8 | 33 |
| PCLK | W10 | 23 | XCLK | Y6 | 10 |

Power the module from 3.3 V. Header pins 2 and 4 are 5 V, do not use them. U19, W18, W19, Y16, Y18 and Y19 are shared with PMOD A, so leave PMOD A empty. Keep the wires short. Skip RESET and PWDN if the module already ties them itself.

## Operation

| Element | Function |
|---|---|
| BTN0 | next pattern (8 patterns) |
| BTN1 | pause and resume the animation |
| SW0 | up: picture from HDMI IN (has priority over SW1) |
| SW1 | up: camera, down: test patterns |
| LD0 | blinks at about 1 Hz while video is being generated |
| LD1 | clocks locked |
| LD2 | monitor connected (hot-plug) |
| LD3 | animation paused |
| LD4 (RGB) | pattern number in binary: R = 4, G = 2, B = 1 |
| LD5 (RGB) | red: valid picture on HDMI IN, green: BTN0 pressed, blue: BTN1 pressed |

To use the input, connect a source such as a laptop to HDMI IN (J10), set it to 1280x720 at 60 Hz if it does not do so by itself, wait for LD5 red and move SW0 up. Without a valid input the picture selected by SW1 is shown whatever the SW0 position, and without a working camera the patterns are shown whatever the SW1 position.

![Test patterns](Doc/test_patterns.png)

Patterns, left to right, top to bottom: 0 colour bars, 1 grey gradient, 2 R/G/B gradients, 3 moving checkerboard, 4 grid with border, 5 bouncing square, 6 XOR texture, 7 solid white. The picture comes from simulation.

## Debug port

Debug uses the same USB cable as programming (JTAG). After programming, two cores appear in the Hardware Manager.

**VIO `u_core/gen_debug.u_vio`**, live status and control:

| Probe | Meaning |
|---|---|
| `locked_v`, `hpd_v`, `btn_level`, `pat_v`, `pause_v`, `frame_v` | clocks, monitor, buttons, pattern number, pause, frame counter |
| `rx_state_v` | bit 6 HDMI input shown, 5 SW0, 4..2 channels 2..0 aligned, 1 valid picture, 0 input clock locked |
| `rx_width_v`, `rx_height_v` | measured size of the input picture |
| `rx_freq_v` | input clock in units of 16 kHz (4641 = 74.25 MHz, shown as hex 1221) |
| `rx_taps_v`, `rx_eyes_v` | input delay (5 bits) and eye width (6 bits) for channels 2, 1, 0 |
| `vio_src_en`, `vio_src` | source override: 0 patterns, 1 HDMI input |
| `cam_state_v` | bit 3 camera selected, 2 SW1, 1 camera set up, 0 camera set up and sending frames |
| `cam_id_v` | camera identification, 7673 for OV7670, 0000 or FFFF when it does not answer |
| `cam_width_v`, `cam_height_v`, `cam_fps_v`, `cam_khz_v` | measured picture size (280 x 1E0 hex), frames per second, PCLK in kHz |
| `cam_act_v` | lines that change: bit 10 PCLK, 9 VSYNC, 8 HREF, 7..0 D7..D0; shows wiring faults |
| `vio_cam_en`, `vio_cam` | camera selection override |
| `vio_cam_test` | 1: colour bars generated by the camera |
| `vio_btn[1:0]` | virtual buttons (act on a 0 to 1 change) |
| `vio_pat_en`, `vio_pat` | pattern number override |
| `vio_led_en`, `vio_led` | LD0..LD3 override |

**ILA `u_core/gen_debug.u_ila`**, signal analyser of the pattern or camera picture, 4096 samples at the pixel clock: `x_v`, `y_v`, `de_v`, `hs_v`, `vs_v`, RGB, `press`, `fe_v` (end of frame). Example trigger: `fe_v = 1`.

There is no UART console. The UART on this connector is wired to the processor, so it needs a C program.

## Structure

| Folder | Contents |
|---|---|
| `RTL` | VHDL sources, top level `pynq_z2_top.vhd` (PS and `demo_core.vhd`) |
| `Testbenches` | `tb_video` (timing, patterns, TMDS encoder), `tb_top` (patterns, buttons, LEDs, output), `tb_edid` (EDID over I2C), `tb_hdmi_in` (HDMI input to output), `tb_camera` (camera setup, capture and display) |
| `Constraints` | `pynq_z2.xdc` pin assignments and input clock, `clock_crossing.xdc` unrelated clocks (implementation only) |
| `Scripts` | `create_project.tcl`, `build.tcl`, `program.tcl`, `status.tcl` |
| `Doc` | drawings; `Doc/reports` holds build reports |
| `Output` | bitstream, debug probes file and PS init script |

`Output`, `Doc/reports` and `Work_Dir` are generated and not kept in Git.

## Extending

Every video source produces the `t_video` type from `video_pkg.vhd`, and every output consumes it. The camera shows how to add a source with its own frame rate, using a frame buffer; the HDMI input shows a source that also supplies the output clock. Both are selected in `demo_core.vhd`. An LCD will be a further output. The camera buffer uses most of the block RAM, so another buffer would have to go to DDR through the PS.

## Notes

- No picture and LD2 off while LD1 is on means the monitor is not detected on HDMI OUT. Check the socket and try another cable first.
- The pixel clock is exactly 74.25 MHz, derived from the 100 MHz PS clock by one MMCM.
- Input and output are in DVI mode: video only, no audio. The input supports 1280x720 @ 60 Hz only and does not support HDCP, so protected content is not shown.
- The 125 MHz clock on pin H16 is not used. It comes from the Ethernet PHY and was measured to drop out about every 3 seconds with no processor code running, which reset the design each time.
- The camera sends RGB565 at about 31 frames per second. Colours are stored with 13 bits to fit the block RAM. There is one buffer, so fast motion can show a horizontal tear.
- The CDC report lists paths between `pix_0` and `pix_1` in the output stage as critical. Both clocks reach it through one clock multiplexer and never run there together.
- Vivado reports critical warnings about negative DDR DQS delays. They come from the vendor board preset; the DDR is not used by this design.

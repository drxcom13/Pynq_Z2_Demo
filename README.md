# Pynq_Z2_Demo

HDMI test patterns at 1280x720 @ 60 Hz on the PYNQ-Z2 board (xc7z020clg400-1), with buttons, LEDs and debug over JTAG. Built with Vivado 2021.2, written in VHDL. The video logic runs in the PL. The processor (PS) supplies the clock and runs no program.

**Status:** working on the board. Picture on a monitor, hot-plug detection, pattern selection and a stable 60 Hz frame rate are confirmed on hardware.

## Block diagram

![Block diagram](Doc/block_diagram.png)

- **Clock:** the block design `ps_system` holds the processor with the PYNQ-Z2 board preset (DDR, UART, Ethernet and other peripherals) and supplies 100 MHz to the PL.
- **Video:** `video_timing` counts pixels and lines, `pattern_gen` draws the selected pattern, and `hdmi_tx` encodes it and drives the HDMI connector.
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

## Operation

| Element | Function |
|---|---|
| BTN0 | next pattern (8 patterns) |
| BTN1 | pause and resume the animation |
| LD0 | blinks at about 1 Hz while video is being generated |
| LD1 | clocks locked |
| LD2 | monitor connected (hot-plug) |
| LD3 | animation paused |
| LD4 (RGB) | pattern number in binary: R = 4, G = 2, B = 1 |
| LD5 (RGB) | green: BTN0 pressed, blue: BTN1 pressed |

![Test patterns](Doc/test_patterns.png)

Patterns, left to right, top to bottom: 0 colour bars, 1 grey gradient, 2 R/G/B gradients, 3 moving checkerboard, 4 grid with border, 5 bouncing square, 6 XOR texture, 7 solid white. The picture comes from simulation.

## Debug port

Debug uses the same USB cable as programming (JTAG). After programming, two cores appear in the Hardware Manager.

**VIO `u_core/gen_debug.u_vio`**, live status and control:

| Probe | Meaning |
|---|---|
| `locked_v`, `hpd_v`, `btn_level`, `pat_v`, `pause_v`, `frame_v` | clocks, monitor, buttons, pattern number, pause, frame counter |
| `vio_btn[1:0]` | virtual buttons (act on a 0 to 1 change) |
| `vio_pat_en`, `vio_pat` | pattern number override |
| `vio_led_en`, `vio_led` | LD0..LD3 override |

**ILA `u_core/gen_debug.u_ila`**, signal analyser, 4096 samples at the pixel clock: `x_v`, `y_v`, `de_v`, `hs_v`, `vs_v`, RGB, `press`, `fe_v` (end of frame). Example trigger: `fe_v = 1`.

There is no UART console. The UART on this connector is wired to the processor, so it needs a C program.

## Structure

| Folder | Contents |
|---|---|
| `RTL` | VHDL sources, top level `pynq_z2_top.vhd` (PS and `demo_core.vhd`) |
| `Testbenches` | `tb_video` (timing, patterns, TMDS encoder), `tb_top` (full design) |
| `Constraints` | pin assignments |
| `Scripts` | `create_project.tcl`, `build.tcl`, `program.tcl`, `status.tcl` |
| `Doc` | drawings; `Doc/reports` holds build reports |
| `Output` | bitstream, debug probes file and PS init script |

`Output`, `Doc/reports` and `Work_Dir` are generated and not kept in Git.

## Extending

Every video source produces the `t_video` type from `video_pkg.vhd`, and every output consumes it. HDMI input and a camera will be added as further sources in front of `u_hdmi` (the place is marked in `demo_core.vhd`), and an LCD as a further output. Sources with their own clock will need a frame buffer, most likely in DDR through the PS.

## Notes

- No picture and LD2 off while LD1 is on means the monitor is not detected on HDMI OUT. Check the socket and try another cable first.
- The pixel clock is exactly 74.25 MHz, derived from the 100 MHz PS clock by one MMCM.
- The signal is in DVI mode: video only, no audio.
- The 125 MHz clock on pin H16 is not used. It comes from the Ethernet PHY and was measured to drop out about every 3 seconds with no processor code running, which reset the design each time.
- Vivado reports critical warnings about negative DDR DQS delays. They come from the vendor board preset; the DDR is not used by this design.

# SPI master on a Digilent Basys 3

Loopback self-test for the SPI master on a Basys 3 (Artix-7 XC7A35T,
part `xc7a35tcpg236-1`, 100 MHz clock).

| File | Purpose |
|------|---------|
| `fpga_top.v`  | Board top level: reset/start buttons, switches, LEDs, self-test sequencer around `spi_top` |
| `basys3.xdc`  | Pin and timing constraints |
| `build.tcl`   | Optional one-command build (Vivado batch mode) |
| `program.tcl` | Optional one-command programming over USB |

`tb/tb_fpga_top.v` simulates the wrapper (run by `run_tests.sh` / `run_tests.bat`).

## Wiring

SPI is on Pmod JA, top row, in the standard Digilent SPI order:

| Pmod JA pin | FPGA pin | Signal |
|-------------|----------|--------|
| 1 | J1 | CS_N |
| 2 | L2 | MOSI |
| 3 | J2 | MISO (internal pull-up) |
| 4 | G2 | SCLK |
| 5 | - | GND |
| 6 | - | 3.3 V |

For the loopback test, put **one jumper wire between JA2 and JA3** (MOSI to
MISO). No wire? Turn on SW15 for an internal loopback inside the FPGA.

## Controls

| Control | Function |
|---------|----------|
| BTNC | Reset |
| BTNU | Run one test: send 8 bytes in one burst, read them back, compare |
| SW1:SW0 | SPI mode (`{cpol, cpha}`, 0 to 3) |
| SW2 | Off: SCLK 1 MHz. On: SCLK 195 kHz |
| SW15 | Internal loopback (ignores the JA3 pin) |
| LD0 | Test running (too short to see) |
| LD1 | **PASS**: all 8 bytes matched and no error flag |
| LD2 | **FAIL**: a byte differed, bytes were missing, or an error flag was set |
| LD7:LD3 | `err[4:0]` from the last test (LD3 = timeout ... LD7 = start_busy) |
| LD15:LD8 | First byte received in the last test |

The test pattern changes on every press, so LD15:LD8 changes each time
(`A6`, `A7`, `A8`... after reset). With the jumper removed and SW15 off,
MISO reads the pull-up: LD2 lights and LD15:LD8 shows `FF`. That is a good
check that the test really uses the pin.

With a logic analyser or scope on JA1, JA2 and JA4 you can see the 8-byte
burst (CS low for about 70 us at 1 MHz).

## Build and program on Windows (Vivado GUI)

Needs Vivado ML Standard (free); the Artix-7 device support is enough.

1. Open Vivado, **Create Project**, name it, choose **RTL Project**.
2. **Add Sources**: the five files in `spi_master/rtl/` and
   `spi_master/fpga/basys3/fpga_top.v`. Tick *Copy sources into project* off
   so edits in the repo are picked up.
3. **Add Constraints**: `spi_master/fpga/basys3/basys3.xdc`.
4. **Default Part**: type `xc7a35tcpg236-1` (or pick the Basys 3 board if
   the Digilent board files are installed).
5. Check that `fpga_top` is the top module (bold in *Sources*; otherwise
   right-click it, *Set as Top*).
6. Click **Generate Bitstream** and accept running synthesis and
   implementation. Takes a few minutes.
7. Plug in the Basys 3 with the micro-USB cable and switch it on.
8. **Open Hardware Manager**, **Open Target**, **Auto Connect**, then
   **Program Device** and accept the suggested `.bit` file.
9. Fit the JA2-JA3 jumper, press BTNC, then BTNU. LD1 should light.

The design is lost at power-off. To keep it, in *Settings > Bitstream* tick
`-bin_file`, rebuild, then in Hardware Manager right-click the device,
**Add Configuration Memory Device**, choose `s25fl032p-spi-x1_x2_x4`
(the Basys 3 flash; newer board revisions may list a different part, see
Digilent's reference manual), program the `.bin`, and set jumper JP1 to QSPI.

### Command-line alternative

Open *Vivado Tcl Shell* from the Start menu, then (use forward slashes):

```
cd C:/path/to/projects/spi_master/fpga/basys3
source build.tcl
source program.tcl
```

The bitstream and timing/utilization reports go to `build/`.

# Demo guide: SPI master

How to set up a laptop, run the tests, and walk a mentor through the design
in about 15 minutes.

## 1. Get the files

Either:

- Download `spi_master_demo.zip` and unzip it, or
- From GitHub: open https://github.com/SHP-crib/projects, click **Code >
  Download ZIP**, unzip, and use the `spi_master` folder. With git:
  `git clone https://github.com/SHP-crib/projects.git`.

Folder contents:

| Path | What it is |
|------|------------|
| `rtl/` | The design: `spi_top.v`, `spi_fsm.v`, `spi_shift.v`, `clk_div.v`, `sync_fifo.v` |
| `tb/` | Testbenches and the behavioural SPI slave model |
| `run_tests.sh` | Runs all tests (Linux / macOS / Git Bash) |
| `run_tests.bat` | Runs all tests (Windows Command Prompt) |
| `demo/*.gtkw` | GTKWave views with the right signals already added and zoomed |
| `waveforms/*.png` | Backup pictures of the same waveforms (zip only) |
| `README.md` | Interface, SPI modes, error flags |

## 2. Install Icarus Verilog and GTKWave

### Windows

1. Go to https://bleyer.org/icarus/ and download the newest
   `iverilog-v12-...-x64_setup.exe`.
2. Run it. Keep **GTKWave** ticked in the component list, and on the last
   page tick **Add executable folder(s) to the user PATH**.
3. Open a **new** Command Prompt and check:

   ```bat
   iverilog -V
   gtkwave --version
   ```

   If `gtkwave` is not found, use the full path
   `C:\iverilog\gtkwave\bin\gtkwave.exe` (default install folder).

### Linux (Ubuntu / Debian)

```sh
sudo apt-get update
sudo apt-get install iverilog gtkwave
```

## 3. Run the tests

Windows (Command Prompt, in the `spi_master` folder):

```bat
cd path\to\spi_master
run_tests.bat
```

Linux:

```sh
cd spi_master
sh run_tests.sh
```

Expected end of the output: 106 `PASS` lines in total, `Errors: 0`, and
`##### ALL TESTS PASSED`. The waveform files are written to `build/`
(`spi_top.vcd` is the one used in the demo).

You will also see `warning: timescale for ... inherited from another file`.
That is harmless: the RTL files have no `` `timescale `` line on purpose and
take the testbench's 1 ns / 1 ps.

Count the passes if the mentor asks: `find /c "PASS" build\all.log`
on Windows, `grep -c PASS build/all.log` on Linux.

## 4. Open the waveforms in GTKWave

Run the tests first, then from the `spi_master` folder:

```sh
gtkwave build/spi_top.vcd demo/1_burst.gtkw
```

(On Windows, backslashes work too: `gtkwave build\spi_top.vcd demo\1_burst.gtkw`.)
Each `.gtkw` file opens with the signals added and the right time window
shown. If you get lost, type a time range in the **From** / **To** boxes in
the toolbar (for example `60 us` and `60.4 us`).

| View | Time window | What to point at |
|------|-------------|------------------|
| `1_burst.gtkw` | 0 to 1.6 us | Host writes A0..A3 (`tx_wr`, `tx_data`), pulses `start` with `burst_len = 4`. `cs_n` goes low once and stays low for all 4 bytes. `sclk` = clk/4 because `div = 1`. `lead_tick`/`trail_tick` are the divider's edge pulses. `tx_byte` steps A0, A1, A2, A3 as `byte_start` pops the TX FIFO. MISO is looped back, so `rx_byte` returns the same bytes. `done` pulses after `cs_n` goes high, then the host reads RX (`rx_rd`, `rx_data`). |
| `2_timeout.gtkw` | 44.5 to 46.6 us | `burst_len = 4` but only 2 bytes were written, `timeout = 100`. After 2 bytes `tx_empty` goes high, SCLK stops, `stall_cnt` counts up to 99, `timed_out` fires, CS is released, `done` pulses and `err` becomes `01` (timeout bit), `error` = 1. |
| `3_errors.gtkw` | 57.4 to 58.6 us | Sticky flags. `rx_rd` while `rx_empty` sets `04` (rx_underflow). `start` with `burst_len = 0` sets `08` (bad_len). `start` while `busy` sets `10` (start_busy). Each flag stays set until `err_clr` pulses. At the end, rx_underflow arrives while start_busy is still set, so `err` shows `14` (both) until the final `err_clr`. |
| `4_modes.gtkw` | 59.9 to 60.4 us | Mode 0 burst against the slave model: master sends A0 on `mosi`, slave answers on `miso`, `rx_byte` ends at 5F. For modes 1, 2 and 3 type these windows into From/To: 85.3 to 85.7 us, 110.7 to 111.1 us, 136.0 to 136.4 us. Show that `sclk` idles low for CPOL = 0 and high for CPOL = 1, and that data changes half a clock earlier or later with CPHA. |

`err[4:0]` in hex: `01` timeout, `02` tx_overflow, `04` rx_underflow,
`08` bad_len, `10` start_busy. Several bits can be set at once (for example
`14` = start_busy + rx_underflow).

If GTKWave will not start on the demo laptop, show the PNGs in
`waveforms/` instead; they are the same windows.

## 5. Suggested talking order (about 15 minutes)

1. **Goal (1 min).** An SPI master with burst transfers, TX/RX FIFOs, a
   programmable clock divider, all four SPI modes, and timeout/error
   reporting, written in plain Verilog-2001.
2. **Architecture (3 min).** Open `README.md` or the report's block
   diagram. Host writes bytes into a 16-deep TX FIFO, `spi_fsm` controls CS
   and counts bytes, `clk_div` makes SCLK = clk / (2 x (div + 1)),
   `spi_shift` shifts one byte MSB first, received bytes go into the RX FIFO,
   and an error register collects sticky flags.
3. **Run the tests live (2 min).** Run the script, scroll to show the PASS
   lines per module and `ALL TESTS PASSED`. Mention 106 self-checking tests:
   clk_div 6, FIFO 11, shifter 16, top level 73.
4. **Normal burst (3 min).** `1_burst.gtkw`. Point at CS staying low for the
   whole burst, the SCLK rate set by `div`, bytes leaving the TX FIFO and
   arriving in the RX FIFO.
5. **SPI modes (2 min).** `4_modes.gtkw`, then step through the other three
   windows. Explain that the testbench uses an independent slave model that
   checks the SCLK idle level and that MOSI never changes on its sampling
   edge.
6. **Robustness (3 min).** `2_timeout.gtkw` (stalled burst is aborted, TX FIFO
   is flushed so stale bytes never go out next time, received bytes are kept),
   then `3_errors.gtkw` (sticky flags and `err_clr`).
7. **Limitations and next steps (1 min).** MSB first only (no LSB-first
   option), single slave select, simulation only so far. Next steps:
   synthesise for an FPGA board and talk to a real SPI device (for example a
   flash or ADC), add LSB-first and multiple CS lines.

### Questions a mentor may ask

- *Why FIFOs?* So the host can queue several bytes and the bus keeps running
  without the host reacting every 8 SCLK cycles.
- *How is SCLK made?* A counter in `clk_div` toggles SCLK every `div + 1`
  system clocks, and gives one-cycle `lead_tick` / `trail_tick` pulses that
  tell the shifter when to drive and when to sample.
- *What happens if the host is too slow?* The burst stalls with SCLK held;
  if `timeout` is non-zero the burst is aborted after that many cycles and
  the timeout flag is set.
- *How do you know it is correct?* Self-checking testbenches compare against
  expected values and a separate slave model, and the script fails if any
  check prints FAIL.

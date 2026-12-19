# SPI master (Verilog)

SPI master supporting all four SPI modes (MSB first), with burst transfers, 16-deep TX/RX FIFOs, a configurable clock
divider, and timeout/error reporting. Plain Verilog-2001.

## Modules (`rtl/`)

| File | Purpose |
|------|---------|
| `spi_top.v`   | Top level: FIFOs, controller, divider, shifter, sticky error register |
| `spi_fsm.v`   | Burst controller: CS setup/hold, byte sequencing, stall timeout |
| `spi_shift.v` | One-byte shifter, any CPHA, MSB first |
| `clk_div.v`   | SCLK generator: `SCLK = clk / (2*(div+1))`, idles at CPOL |
| `sync_fifo.v` | Synchronous FIFO with flush, default 8 bits x 16 |

## Host interface (`spi_top`)

- Write bytes with `tx_wr`/`tx_data`, then pulse `start` with `burst_len`
  (1 to 255), `div` and `timeout`. CS stays low for the whole burst. Bursts
  longer than the FIFO work if the host keeps TX fed and RX drained.
- `done` pulses when CS goes high again. Read received bytes with `rx_rd`
  (`rx_data` shows the oldest byte before the read).
- `timeout` is the number of clock cycles a burst may stall (TX empty or RX
  full) before it is aborted. `0` disables it.

### SPI mode

Set `cpol` and `cpha` (mode = `{cpol, cpha}`) before pulsing `start`. They
are sampled on `start` and held for the whole burst, like `div`.

| Mode | CPOL | CPHA | SCLK idle | MOSI changes | MISO sampled |
|------|------|------|-----------|--------------|--------------|
| 0 | 0 | 0 | low  | falling edge (first bit before first edge) | rising edge  |
| 1 | 0 | 1 | low  | rising edge  | falling edge |
| 2 | 1 | 0 | high | rising edge (first bit before first edge)  | falling edge |
| 3 | 1 | 1 | high | falling edge | rising edge  |

Between bursts SCLK idles at the current `cpol` input, so a new CPOL shows on
SCLK before CS goes low. Changing `cpol`/`cpha` during a burst has no effect
until it ends.

### Error flags

`err[4:0]` bits are sticky until `err_clr`; `error` is their OR. They are
valid when `done` pulses.

| Bit | Name | Meaning |
|-----|------|---------|
| 0 | timeout      | Burst stalled for `timeout` cycles and was aborted |
| 1 | tx_overflow  | `tx_wr` while `tx_full`, byte dropped |
| 2 | rx_underflow | `rx_rd` while `rx_empty`, read ignored |
| 3 | bad_len      | `start` with `burst_len == 0`, ignored |
| 4 | start_busy   | `start` while busy, ignored |

### FIFO flush

- On a timeout the TX FIFO is emptied automatically, in the cycle before
  `done`, so unsent bytes of the aborted burst never go out on the next one.
  Any byte written to TX before that `done` is dropped too. Bytes already
  received stay in the RX FIFO so the host can still read them.
- `tx_flush` / `rx_flush` empty a FIFO at any time (one-cycle pulse). A write
  or read in the same cycle is dropped. Flushing TX during a burst makes the
  burst stall, which ends in a timeout if one is set.

## Simulation

Needs Icarus Verilog (`apt-get install iverilog`, or the Windows installer
from https://bleyer.org/icarus/).

```sh
./run_tests.sh        # Linux / macOS
run_tests.bat         # Windows Command Prompt
```

It exits non-zero if any test prints `FAIL`. `tb/spi_slave_model.v` is a
behavioural slave used to check all four modes: it checks the SCLK idle level
at both CS edges and that MOSI never changes on its sampling edge.

## Demo

[DEMO.md](DEMO.md) covers installing the tools, running the tests and
opening the prepared GTKWave views in `demo/`, e.g.
`gtkwave build/spi_top.vcd demo/1_burst.gtkw`.

## FPGA board

[fpga/basys3/](fpga/basys3/README.md) has a Digilent Basys 3 top level with a
MOSI-to-MISO loopback self-test (buttons, switches, LEDs, SPI on Pmod JA), the
`.xdc` pin constraints, and Vivado build/program steps.

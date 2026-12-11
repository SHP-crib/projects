# SPI master (Verilog)

SPI master with burst transfers, 16-deep TX/RX FIFOs, a configurable clock
divider, and timeout/error reporting. Plain Verilog-2001.

## Modules (`rtl/`)

| File | Purpose |
|------|---------|
| `spi_top.v`   | Top level: FIFOs, controller, divider, shifter, sticky error register |
| `spi_fsm.v`   | Burst controller: CS setup/hold, byte sequencing, stall timeout |
| `spi_shift.v` | One-byte shifter, SPI mode 0 (CPOL=0, CPHA=0), MSB first |
| `clk_div.v`   | SCLK generator: `SCLK = clk / (2*(div+1))` |
| `sync_fifo.v` | Synchronous FIFO, default 8 bits x 16 |

## Host interface (`spi_top`)

- Write bytes with `tx_wr`/`tx_data`, then pulse `start` with `burst_len`
  (1 to 255), `div` and `timeout`. CS stays low for the whole burst. Bursts
  longer than the FIFO work if the host keeps TX fed and RX drained.
- `done` pulses when CS goes high again. Read received bytes with `rx_rd`
  (`rx_data` shows the oldest byte before the read).
- `timeout` is the number of clock cycles a burst may stall (TX empty or RX
  full) before it is aborted. `0` disables it.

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

After a timeout, unsent bytes stay in the TX FIFO and go out on the next burst.

## Simulation

Needs Icarus Verilog (`apt-get install iverilog`).

```sh
./run_tests.sh
```

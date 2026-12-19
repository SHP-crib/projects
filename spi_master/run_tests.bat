@echo off
rem Runs every testbench with Icarus Verilog on Windows. Usage: run_tests.bat
setlocal
cd /d "%~dp0"
if not exist build mkdir build
if exist build\all.log del build\all.log
call :run tb_clk_div   rtl\clk_div.v || goto :fail
call :run tb_sync_fifo rtl\sync_fifo.v || goto :fail
call :run tb_spi_shift rtl\clk_div.v rtl\spi_shift.v tb\spi_slave_model.v || goto :fail
call :run tb_spi_top   rtl\clk_div.v rtl\sync_fifo.v rtl\spi_shift.v rtl\spi_fsm.v rtl\spi_top.v tb\spi_slave_model.v || goto :fail
call :run tb_fpga_top  fpga\basys3\fpga_top.v rtl\clk_div.v rtl\sync_fifo.v rtl\spi_shift.v rtl\spi_fsm.v rtl\spi_top.v || goto :fail
findstr /b /c:"FAIL" build\all.log >nul && goto :fail
echo ##### ALL TESTS PASSED
exit /b 0
:fail
echo ##### SOME TESTS FAILED
exit /b 1

:run
set name=%1
echo ##### %name%
iverilog -Wall -o build\%name%.vvp tb\%name%.v %2 %3 %4 %5 %6 %7 %8 %9 || exit /b 1
pushd build
vvp -n %name%.vvp | findstr /v /c:"VCD info" /c:"$finish" > %name%.log
popd
type build\%name%.log
type build\%name%.log >> build\all.log
exit /b 0

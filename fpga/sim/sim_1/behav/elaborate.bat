@echo off
set xv_path=C:\\Xilinx\\Vivado\\2016.2\\bin
call %xv_path%/xelab  -wto 735e599b7eca4a68a231bd0ff6a0c867 -m64 --debug typical --relax --mt 2 -L xil_defaultlib -L secureip --snapshot testbench_lift_fsm_behav xil_defaultlib.testbench_lift_fsm -log elaborate.log
if "%errorlevel%"=="0" goto SUCCESS
if "%errorlevel%"=="1" goto END
:END
exit 1
:SUCCESS
exit 0

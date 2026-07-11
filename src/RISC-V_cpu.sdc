//Copyright (C)2014-2026 GOWIN Semiconductor Corporation.
//All rights reserved.
//File Title: Timing Constraints file
//Tool Version: V1.9.12.01 
//Created Time: 2026-06-06 19:57:20
create_clock -name clock -period 37.037 -waveform {0 18.518} [get_nets {clock}]
create_generated_clock -name chipclk -source [get_nets {clock}] -master_clock clock -divide_by 5 -multiply_by 59 -duty_cycle 0.5 [get_nets {chip_clock}]
create_generated_clock -name main_clk -source [get_nets {chip_clock}] -master_clock chipclk -divide_by 6 [get_nets {main_clock}]
create_generated_clock -name controller_clock -source [get_nets {chip_clock}] -master_clock chipclk -divide_by 4 [get_nets {controller_clock}]
set_false_path -from [get_clocks {controller_clock}] -to [get_clocks {chipclk}] 
set_false_path -from [get_clocks {main_clk}] -to [get_clocks {chipclk}] 
set_false_path -from [get_clocks {main_clk}] -to [get_clocks {controller_clock}] 


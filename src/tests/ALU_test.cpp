#include <cstdlib>
#include <iostream>
#include <fstream>
#include <format>
#include <cstdio>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <vector>
#include <cfenv>

//#include "Vtestcpu.h"
//#include "verilated.h"
#include "/home/Filip/.teroshdl/build/VALU.h"
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"

int cycle = 0;
VALU *tb;
VerilatedVcdC *m_trace;

int main(int argc, char **argv)
{
    Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);

	VALU *a_tb = new VALU;
	tb = a_tb;
	m_trace = new VerilatedVcdC;
	
	tb->trace(m_trace, 99);
	m_trace->open("dump.vcd");



	tb->val1 = 0xFFFFFFFFF;
	tb->val2 = 0xFFFFFFFF;
	tb->val1_signed = 1;
	tb->val2_signed = 1;
	tb->operation = 0;
	tb->return_high_bits = 0;

	tb->eval();
	tb->clk = tb->clk == 0 ? 1 : 0;

	tb->reset = 1;

    do
	{
    	tb->eval();
    	tb->clk = tb->clk == 0 ? 1 : 0;
		m_trace->dump(cycle);
		m_trace->flush();
		cycle++;

    	tb->reset = 0;

		if(cycle > 50000)
		{
			printf("Over 50K cycles taken. Exiting");
			exit(69);
		}
	} while (!tb->done);

	printf("Outval: %llu", tb->outval);

    m_trace->close();
	m_trace = nullptr;
    return 0;
}
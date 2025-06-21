#include <stdlib.h>
#include <iostream>
#include <fstream>
#include <format>
#include <stdio.h>
#include <cmath>
//#include "Vtestcpu.h"
//#include "verilated.h"
#include "/home/Filip/.teroshdl/build/VFP_tb.h"
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"
using namespace std;

int main(int argc, char **argv)
{
	Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);

    VFP_tb *tb = new VFP_tb;
    VerilatedVcdC	*m_trace;

    m_trace = new VerilatedVcdC;
	tb->trace(m_trace, 99);
	m_trace->open("dump.vcd");

	// Tick the clock until we are done
	int cycle = 1;

    float fval = -1;
    float fval2 = -2;

	tb->a_Clock = 0;
    tb->a_TestVal = *(unsigned int *)&fval;
    tb->a_TestVal2 = *(unsigned int *)&fval2;
    // fval > fval2
	while(!Verilated::gotFinish())
	{
		// cout << cycle << " - " << std::to_string(tb->a_Clock) << endl;
		tb->eval();
        tb->a_Clock = tb->a_Clock == 0 ? 1 : 0;
		m_trace->dump(cycle);
		m_trace->flush();
		cycle++;
        if(cycle == 500)
        {
        	break;
        }
    }
	m_trace->close();
	m_trace = nullptr;
}
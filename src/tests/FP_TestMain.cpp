#include <stdlib.h>
#include <iostream>
#include <fstream>
#include <format>
#include <stdio.h>
#include <cmath>
#include <filesystem>
#include <fstream>
//#include "Vtestcpu.h"
//#include "verilated.h"
#include "/home/Filip/.teroshdl/build/VFP_tb.h"
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"
using namespace std;
//using fs = std::filesystem
void ProcessFile(const char * str);
void ProcessLine(const char * line);
float GetFloat(string s);

union ieee754_float
{
    float f;

    /* This is the IEEE 754 single-precision format on a little-endian machine.  */
    struct
	{
		unsigned int mantissa:23;
		unsigned int exponent:8;
		unsigned int negative:1;
	} ieee;
};


int main(int argc, char **argv)
{
	const char * fptest = "/run/media/Filip/E_Volume/programming/verilog/ieee754-test-suite/Add-Shift.fptest";

	ProcessFile(fptest);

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

    float fval = 5;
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

void ProcessFile(const char * str)
{
	if(!std::filesystem::exists(str) || !std::filesystem::is_regular_file(str))
	{
		std::cout << "file not found: " << str << std::endl;
		return;
	}
	ifstream f(str);
	std::string line;
	while(std::getline(f, line))
	{
		ProcessLine(line.c_str());
	}
}

void ProcessLine(const char * line)
{
	if(strlen(line) == 0 || (line[0] != 'b' && line[0] != 'd'))
		return;
	// std::cout << line << std::endl;
	stringstream ss(line);

    string t;
	getline(ss, t, ' ');
	if(t.substr(0,3) == "b32")
	{
		string op = t.substr(3, 2);
		string rounding;
		getline(ss, t, ' ');
		rounding = t;
		string num1;
		getline(ss, num1, ' ');
		float tst = GetFloat(num1);
		std::cout << tst << std::endl;
	}

}



float GetFloat(string s)
{
	if(s.size() == 0)
	{
		std::cout << "ERROR" << std::endl;
		return 0;
	}

	int sign = s[0] == '+' ? 1 : -1;
	string hex = s.substr(3, s.find('P') - 3);
	string exp = s.substr(s.find('P') + 1, 4);
	int m =  stoi(hex, nullptr, 16);
	int e =  stoi(exp, nullptr, 10) + 127;

	// std::cout << e << " -*- " << m << " -*- " << hex << std::endl;

	ieee754_float fnl;
	fnl.ieee.negative = s[0] == '-';
	fnl.ieee.exponent = e;
	fnl.ieee.mantissa = m;
	return fnl.f;
}
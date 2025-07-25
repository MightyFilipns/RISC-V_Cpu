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
void ProcessLine(const char * line, int i, string filename);
float GetFloat(string s);

int cycle = 1;
VFP_tb *tb;
VerilatedVcdC *m_trace;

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
	std::cout << "START\n";
	
	const char * fptest = "/run/media/Filip/E_Volume/programming/verilog/ieee754-test-suite/Add-Shift.fptest";

	Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);



	VFP_tb *a_tb = new VFP_tb;
	tb = a_tb;
	m_trace = new VerilatedVcdC;
	
	tb->trace(m_trace, 99);
	m_trace->open("dump.vcd");

	ProcessFile(fptest);

	/*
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
	m_trace = nullptr;*/
}

float DoSim(float num1, float num2, int rounding)
{
	// Tick the clock until we are done
	
	tb->a_Clock = 0;
    tb->a_TestVal = *(unsigned int *)&num1;
    tb->a_TestVal2 = *(unsigned int *)&num2;
	tb->a_Rounding = rounding;

	tb->eval();
	tb->a_Clock = 1;
	tb->eval();

	// cout << cycle << " - " << std::to_string(tb->a_Clock) << endl;
	// tb->a_Clock = tb->a_Clock == 0 ? 1 : 0;

	m_trace->dump(cycle);
	m_trace->flush();
	cycle++;

	return *(float *)&tb->a_OutVal;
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
	int i = 0;
	while(std::getline(f, line))
	{
		ProcessLine(line.c_str(), i, str);
		i++;
	}
}

void AddFP(stringstream & to_parse, int i, string filename, int a_rounding_mode)
{
	string num1;
	getline(to_parse, num1, ' ');
	float f1 = GetFloat(num1);
	getline(to_parse, num1, ' ');
	float f2 = GetFloat(num1);
	getline(to_parse, num1, ' '); // skip the ->
	getline(to_parse, num1, ' ');
	float f3 = GetFloat(num1);
	float cpu_val = DoSim(f1, f2, a_rounding_mode);
	if(f3 != cpu_val)
	{
		std::cout << "Mismatched values at " << i - 3 << " in file " << filename;
		printf(" F1: %E F2: %E Expected f3: %E (%X) cpu_val: %E (%X) \n", f1, f2, f3, *(unsigned int*)&f3, cpu_val, *(unsigned int *)&cpu_val);
		// std::cout << " F1: " << f1 << " F2: " << f2 << " Expected f3: " << f3 << " cpu_val: " << cpu_val << "\n";
	}
	else
	{
		std::cout << "Success\n";
	}
}

void ProcessLine(const char * line, int i, string filename)
{
	typedef void (*FP_Handler)(stringstream & to_parse, int i, string filename, int a_rounding_mode);

	if(strlen(line) == 0 || (line[0] != 'b' && line[0] != 'd'))
		return;
	// std::cout << line << std::endl;
	stringstream ss(line);

	static const std::map<std::string_view, FP_Handler> FuncMap =
	{
		{"+", &AddFP}
	};

	static const std::map<std::string_view, int> RoundingMap =
	{
		{ ">", 0b011 },
		{ "<", 0b010 },
		{ "0", 0b001 },
		{ "=0", 0b000 },
		{ "=^", 0b100 }
	};

    string t;
	getline(ss, t, ' ');
	if(t.substr(0,3) == "b32")
	{
		string op = t.substr(3, 2);

		string rounding;
		getline(ss, t, ' ');
		rounding = t;
		int rounding_mode = 0;
		
		const auto rounding_res = RoundingMap.find(rounding);

		if(rounding_res == RoundingMap.end())
			printf("ERROR: unimplemented Rounding mode: %s", rounding.c_str());
		else
			rounding_mode = rounding_res->second;
		
		const auto res = FuncMap.find(op);
		
		if (res == FuncMap.end())
		{
			printf("ERROR: unimplemented operation: %s\n", op.c_str());
		}
		else
		{
			(*res->second)(ss, i, filename.substr(filename.find_last_of('/') + 1, string::npos), rounding_mode);
		}
	}
}



float GetFloat(string s)
{
	string s2 = s[0] + string("0x") + s.substr(1, string::npos);

	float f;
	sscanf(s2.c_str(), "%A", &f);

	// return f;
	
	if(s.size() == 0)
	{
		std::cout << "ERROR" << std::endl;
		return 0;
	}

	int sign = s[0] == '+' ? 1 : -1;
	string hex = s.substr(3, s.find('P') - 3);
	string exp = s.substr(s.find('P') + 1, 4);
	int m =  stoi(hex, nullptr, 16);
	int e = s[1] == '0' ? 0 : stoi(exp, nullptr, 10) + 127;

	// std::cout << e << " -*- " << m << " -*- " << hex << std::endl;

	ieee754_float fnl;
	fnl.ieee.negative = s[0] == '-';
	fnl.ieee.exponent = e;
	fnl.ieee.mantissa = m;
	return fnl.f;
}

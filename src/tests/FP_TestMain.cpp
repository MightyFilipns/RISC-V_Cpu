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
#include "/home/Filip/.teroshdl/build/VFP_tb.h"
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"
using namespace std;
//using fs = std::filesystem
void ProcessFile(const char * str);
void ProcessLine(const char * line, int i, string filename);
float GetFloat(string s);

enum Flags
{
	Inexact = 1,
	Underflow = 2,
	Overflow = 4,
	DivZero = 8,
	Invalid = 16
};

enum FP_Operation : unsigned char
{
	Addition,
	Subtraction,
	Multiplication,
	Divison,
	Squareroot,
	FusedMultiplyAdd,
	IntToFP,
	FPtoInt,
	FPtoIntUnsigned,
};
template <typename T, typename R>
R DoSim(T num1, T num2, int rounding, int * cpu_flags, FP_Operation op);

int cycle = 0;
VFP_tb *tb;
VerilatedVcdC *m_trace;
int test_passed = 0;
int tests_total = 0;

#define F_TO_I(arg1) *reinterpret_cast<uint32_t *>(&arg1)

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


void show_fe_current_rounding_direction(void)
{
	printf("current rounding direction:  ");
	switch (fegetround())
	{
		case FE_TONEAREST:  printf ("FE_TONEAREST");  break;
		case FE_DOWNWARD:   printf ("FE_DOWNWARD");   break;
		case FE_UPWARD:     printf ("FE_UPWARD");     break;
		case FE_TOWARDZERO: printf ("FE_TOWARDZERO"); break;
		default:            printf ("unknown");
	};
	printf("\n");
}

int64_t isqrt(int64_t n) {
    assert(("sqrt input should be non-negative", n > 0));

    // X_(n+1)
    int64_t x = n;

    // c_n
    int64_t c = 0;

    // d_n which starts at the highest power of four <= n
    int64_t d = 1L << 62L; // The second-to-top bit is set.
                         // Same as ((unsigned) INT32_MAX + 1) / 2.
    while (d > n) {
        d >>= 2L;
    }

	printf("C++ D: %lld\n", d);

    // for dₙ … d₀
    while (d != 0) {
		// printf("Cycle: %lld %lld %lld\n", x, c, d);
        if (x >= c + d) {      // if X_(m+1) ≥ Y_m then a_m = 2^m
            x -= c + d;        // X_m = X_(m+1) - Y_m
            c = (c >> 1L) + d;  // c_(m-1) = c_m/2 + d_m (a_m is 2^m)
        }
        else {
            c >>= 1;           // c_(m-1) = c_m/2      (aₘ is 0)
        }
        d >>= 2L;               // d_(m-1) = d_m/4
    }
    return c;                  // c_(-1)
}

int64_t squareRootMy(int64_t n, int64_t l)
{
    // Assuming the sqrt of n as n only
    int64_t x = n;

    // The closed guess will be stored in the root
    int64_t root;

    // To count the number of iterations
    int64_t count = 0;

    while (1) {
        count++;

        // Calculate more closed x
        root = 0.5 * (x + (n / x));

        // Check for closeness
        if (abs(root - x) < l)
            break;

        // Update root
        x = root;
    }

    return root;
}

int main(int argc, char **argv)
{
	std::cout << "START\n";

	printf("SQRT val: %d\n", isqrt(0b011000000000000000000000000000000000000000000000));

	// show_fe_current_rounding_direction();
	// std::feclearexcept(FE_ALL_EXCEPT);
	float f1 = 1, f2 = 0; //GetFloat("-1.000001P-28");
	// cout << "Underflow: " << (fetestexcept(FE_UNDERFLOW) == FE_UNDERFLOW) << "\n";

	int f = 0;

	const char * fptest = "/run/media/Filip/E_Volume/programming/verilog/ieee754-test-suite/Basic-Types-Inputs.fptest";

	Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);

	VFP_tb *a_tb = new VFP_tb;
	tb = a_tb;
	m_trace = new VerilatedVcdC;
	
	tb->trace(m_trace, 99);
	m_trace->open("dump.vcd");

	// float f3 = DoSim<int, float>(5656, 0, 0, &f, IntToFP);
	// printf("F3: %E (%X)\n", f3, *reinterpret_cast<unsigned int *>(&f3));
	// DoSim<float, float>(1.0, 2.0, 0, &f, Addition);

	/*
	int f4 = DoSim<float, int>(-5656.6F, 0, 0, &f, FPtoInt);
	printf("F3: %d (%X)\n", f4, f4);

	f4 = DoSim<float, int>(5656E32F, 0, 0, &f, FPtoInt);
	printf("F3: %d (%X)\n", f4, f4);
	*/

	ProcessFile(fptest);

	m_trace->close();
	m_trace = nullptr;
}

int GetFlags(string f)
{
	static const std::map<char, Flags> FlagMap
	{
		{'x', Inexact},
		{'u', Underflow},
		{'o', Overflow},
		{'z', DivZero},
		{'i', Invalid}
	};
	int ret = 0;
	for(char flg : f)
	{
		const auto flg_res = FlagMap.find(flg);
		if(flg_res == FlagMap.end())
			printf("Invalid flag %c", flg);
		else
			ret |= flg_res->second;
	}
	return ret;
}

template <typename T, typename R>
R DoSim(T num1, T num2, int rounding, int * cpu_flags, FP_Operation op)
{
	if (std::is_same_v<T, float>)
	{
		tb->a_TestVal = *reinterpret_cast<unsigned int *>(&num1);
		tb->a_TestVal2 = *reinterpret_cast<unsigned int *>(&num2);
	}
	else if (std::is_same_v<T, int>)
	{
		tb->a_TestVal = num1;
		tb->a_TestVal2 = num2;
	}
	else
	{
		printf("DoSim invalid args");
		exit(2);
	}

	// FIXXXXXXXXXXXXXXXXXXXXX

	tb->a_Rounding = rounding;
	tb->a_Operation = op;
	tb->a_done_signal = 0;

	tb->a_FlagClear = 1;
	// tb->reset = 1;
	tb->eval();
	tb->a_Clock = tb->a_Clock == 0 ? 1 : 0;
	do
	{
		tb->eval();
		tb->a_Clock = tb->a_Clock == 0 ? 1 : 0;
		// printf("Dumping at cycle %d", cycle);
		m_trace->dump(cycle);
		m_trace->flush();
		cycle++;

		// tb->reset = 0;
		tb->a_FlagClear = 0;
		// printf("Setting RESET to 0\n");
		if(cycle > 50000)
		{
			printf("Over 50K cycles taken. Exiting");
			exit(69);
		}
	} while (!tb->a_done_signal);

	
	*cpu_flags = tb->a_Flags;

	tb->eval();

	// cout << cycle << " - " << std::to_string(tb->a_Clock) << endl;
	// tb->a_Clock = tb->a_Clock == 0 ? 1 : 0;

	return *reinterpret_cast<R *>(&tb->a_OutVal);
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
	int i = 1;
	while(std::getline(f, line))
	{
		ProcessLine(line.c_str(), i, str);
		i++;
	}
	double percent_passed = (static_cast<float>(test_passed) / static_cast<float>(tests_total)) * 100;
	printf("Tests passed %d/%d (%.2f %%)", test_passed, tests_total, percent_passed);
}

void HandleLine(stringstream & to_parse, int i, string filename, int a_rounding_mode, FP_Operation op)
{
	vector<float> numbers {};
	string num1;
	int flags = 0;
	tests_total++;
	// if (i == 485)
	// 	__asm__ volatile("int $0x03");

	int trapped_flags = 0;

	while(true)
	{
		getline(to_parse, num1, ' ');
		const auto s = num1.c_str();
		if(s[0] != '-' && s[0] != '+' && s[0] != 'Q' && s[0] != 'S')
		{
			trapped_flags = GetFlags(num1);
			continue;
		}
		if(num1 == "->")
			break;
		numbers.push_back(GetFloat(num1));
	}

	getline(to_parse, num1, ' ');
	float result = 0;
	if(num1 != "#")
		result = GetFloat(num1);
	else
		result = numeric_limits<float>::quiet_NaN();

	getline(to_parse, num1, ' '); // flags
	flags |= GetFlags(num1);

	int cpu_flags = 0;
	float fnum1 = numbers[0];
	float fnum2 = numbers.size() >= 2 ? numbers[1] : 0;

	tb->a_line = i;
	float cpu_val = DoSim<float, float>(fnum1, fnum2, a_rounding_mode, &cpu_flags, op);
	if((result != cpu_val) ^ (std::isnan(result) && std::isnan(cpu_val)))
	{
		std::cout << "Mismatched values at " << i << " in file " << filename;
		for (float number : numbers)
		{
			printf(" F: %E (%X)", number, *reinterpret_cast<unsigned int *>(&number));
		}


		printf(" Expected result: %E (%X) cpu_val: %E (%X) \n",
					result,
					*reinterpret_cast<unsigned int *>(&result),
					cpu_val,
					*reinterpret_cast<unsigned int *>(&cpu_val));

		// printf(" F1: %E (%X) F2: %E (%X) Expected result: %E (%X) cpu_val: %E (%X) \n",
		// 	numbers[0],
		// 	*reinterpret_cast<unsigned int *>(&fnum1),
		// 	fnum2,
		// 	*reinterpret_cast<unsigned int *>(&fnum2),
		// 	result,
		// 	*reinterpret_cast<unsigned int *>(&result),
		// 	cpu_val,
		// 	*reinterpret_cast<unsigned int *>(&cpu_val));
	}
	else if(flags != cpu_flags)
	{
		printf("Mismatched flags at %d in file %s Expected flags: %d Cpu_flags: %d\n", i, filename.c_str(), flags, cpu_flags);
	}
	else
	{
		std::cout << "Success\n";
		test_passed++;
	}
}

void ProcessLine(const char * line, int i, string filename)
{
	if(strlen(line) == 0 || (line[0] != 'b' && line[0] != 'd'))
		return;
	// std::cout << line << std::endl;
	stringstream ss(line);

	static const std::map<std::string_view, FP_Operation> FuncMap =
	{
		// {"+", Addition},
		// {"-", Subtraction},
		{"*", Multiplication},
		// {"/", Divison},
		// {"V", Squareroot},
		// {"cif", IntToFP}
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
			// printf("ERROR: unimplemented operation: %s\n", op.c_str());
		}
		else
		{
			// printf("-----------------------------------------------------------------------------------------------------------------------------------------------\n");
			printf("Line: %d Op: %s RM: %s ", i, op.c_str(), rounding.c_str());
			HandleLine(ss, i, filename.substr(filename.find_last_of('/') + 1, string::npos), rounding_mode, res->second);
		}
	}
}



float GetFloat(string s)
{
	string s2 = s[0] + string("0x") + s.substr(1, string::npos);

	float f;
	sscanf(s2.c_str(), "%A", &f);

	// return f;
	
	if(s.empty())
	{
		std::cout << "ERROR" << std::endl;
		return 0;
	}

	const static map<string_view, float> SpecialValsMap
	{
		{"+Zero", 0.0f },
		{"-Zero", -0.0f },
		{"-Inf",  -numeric_limits<float>::infinity() },
		{"+Inf",  numeric_limits<float>::infinity() },
		{"Q",  numeric_limits<float>::quiet_NaN() },
		{"S",  numeric_limits<float>::signaling_NaN() }
	};

	const auto res = SpecialValsMap.find(s);
	if (res != SpecialValsMap.end())
	{
		return res->second;
	}

	// int sign = s[0] == '+' ? 1 : -1;
	string hex = s.substr(3, s.find('P') - 3);
	string exp = s.substr(s.find('P') + 1, 4);
	int m =  stoi(hex, nullptr, 16);
	int e = s[1] == '0' ? 0 : stoi(exp, nullptr, 10) + 127;

	// std::cout << e << " -*- " << m << " -*- " << hex << std::endl;

	ieee754_float fnl{};
	fnl.ieee.negative = s[0] == '-';
	fnl.ieee.exponent = e;
	fnl.ieee.mantissa = m;
	return fnl.f;
}

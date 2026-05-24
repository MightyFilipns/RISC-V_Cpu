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
#include <elfio/elfio.hpp>
#include <filesystem>
namespace fs = std::filesystem;


//#include "Vtestcpu.h"
//#include "verilated.h"
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"
#include "/home/Filip/.config/Code-OSS/User/workspaceStorage/f1c450fb8d77d404d259361fc841af19/teros-technology.teroshdl/teroshdl/RISCV_CPU_20260417104026_5c9d4f16d3ee4b62/VRISC_V_Cpu.h"
#include "/home/Filip/.config/Code-OSS/User/workspaceStorage/f1c450fb8d77d404d259361fc841af19/teros-technology.teroshdl/teroshdl/RISCV_CPU_20260417104026_5c9d4f16d3ee4b62/VRISC_V_Cpu___024root.h"
//#include "VRISC_V_Cpu.h"
//#include "VRISC_V_Cpu___024root.h"
using namespace std;

const int mem_size = 200000;
const uint offset_mem = 0x80000000;
void* cpu_memory = nullptr;

constexpr bool Single_test = true;
const char * file_to_read = "/run/media/Filip/E_Volume/programming/riscv-tests/isa/rv64ui-pt-add";

const char * test_dir = "/run/media/Filip/E_Volume/programming/riscv-tests/isa/";
// string test_prefix = "rv64um-p-";
string test_prefix = "rv64ui-v-";
int RunTest(const char * str, bool do_trace);
void RunAllTests();

int last_addr = 0;

int main(int argc, char **argv)
{
	cpu_memory = malloc(mem_size);

	memset(cpu_memory, 0, mem_size);

	Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);

	if (Single_test)
	{
		RunTest(file_to_read, true);
	}
	else
	{
		RunAllTests();
	}

	free(cpu_memory);
	exit(EXIT_SUCCESS);
}

void RunAllTests()
{
	for (const auto & entry : fs::directory_iterator(test_dir))
	{
		if (entry.is_directory())
			continue;
		if (entry.path().extension() == ".dump")
			continue;
		if (entry.path().filename().string().starts_with(test_prefix))
		{
			cout << "Running test: " << entry.path().filename() << " - ";
			int res = RunTest(entry.path().c_str(), false);
			if (res != 0)
			{
				// cout << "Test: " << entry.path().filename() << " Failed. Failed id: " << res << endl;
				return;
			}
		}
	}
	cout << "All tests successfully passed" << endl;
}

int RunTest(const char * str, bool do_trace)
{
	// Create an instance of our module under test
	VRISC_V_Cpu *tb = new VRISC_V_Cpu;
	VerilatedVcdC	*m_trace;
	if (do_trace)
	{
		m_trace = new VerilatedVcdC;
		tb->trace(m_trace, 99);
		m_trace->open("dump.vcd");
	}

	memset(cpu_memory, 0, mem_size);

	ELFIO::elfio reader;

	int to_host_addr = 0;

	if (reader.load(str))
	{
		for (auto & section : reader.sections)
		{
			if (section->get_size() == 0)
				continue;

			//cout << "Loading section: " << section->get_name() << endl;
			if (section->get_offset() + section->get_size() > mem_size)
			{
				cout << "Insufficient ram" << endl;
				abort();
			}

			if (section->get_data() == nullptr)
			{
				//cout << "No data to copy" << endl;
				continue;
			}

			if(strcmp(section->get_name().c_str(),".tohost") == 0)
			{
				to_host_addr = section->get_offset();
			}

			memcpy(static_cast<uint8_t*>(cpu_memory) + section->get_offset(), section->get_data(), section->get_size());
		}
	}

	// Tick the clock until we are done
	int cycle = 1;
	tb->clock = 0;

	bool max_cycle = false;
	while(!Verilated::gotFinish())
	{
		// cout << cycle << " - " << std::to_string(tb->a_Clock) << endl;
		tb->eval();
		uint32_t addr = tb->eff_addr;
		if (addr != 0)
		{
			addr -= offset_mem;
		}

		if (tb->load_done_in)
			tb->load_done_in = false;

		if (tb->store_done_in)
			tb->store_done_in = false;

		if (addr < 0 || addr >= mem_size)
		{
			// cout << "Address out of bounds: " << addr << endl;
		}
		else
		{
			if(tb->do_load_o)
			{
				switch(tb->DataSize)
				{
					case 8: tb->read_value_o = static_cast<uint8_t*>(cpu_memory)[addr]; break;
					case 16: tb->read_value_o = *reinterpret_cast<uint16_t*>(static_cast<char*>(cpu_memory) + addr); break;
					case 32: tb->read_value_o = *reinterpret_cast<uint32_t*>(static_cast<char*>(cpu_memory) + addr); break;
					case 64: tb->read_value_o = *reinterpret_cast<uint64_t*>(static_cast<char*>(cpu_memory) + addr); break;
					case 0: break;
					// default: cout << endl << "Data Size: " << to_string(tb->DataSize) << endl; m_trace->dump(cycle); m_trace->flush(); assert(0);
				}
				tb->load_done_in = true;
				if(addr > 0x5000 && last_addr != addr && false)
				{
					cout << "ACCESSED LOAD " << std::hex << addr << endl;
					last_addr = addr;
				}
			}
			if (tb->do_store_o)
			{
				switch(tb->DataSize)
				{
					case 8: static_cast<uint8_t*>(cpu_memory)[addr] = tb->write_value; break;
					case 16: *reinterpret_cast<uint16_t*>(static_cast<char*>(cpu_memory) + addr) = tb->write_value; break;
					case 32: *reinterpret_cast<uint32_t*>(static_cast<char*>(cpu_memory) + addr) = tb->write_value; break;
					case 64: *reinterpret_cast<uint64_t*>(static_cast<char*>(cpu_memory) + addr) = tb->write_value; break;
					case 0: break;
					// default: cout << endl << "Data Size: " << tb->DataSize << endl; m_trace->dump(cycle); m_trace->flush(); assert(0);
				}
				tb->store_done_in = true;
				if(addr > 0x5000 && last_addr != addr && false)
				{
					cout << "ACCESSED STORE " << std::hex << addr << " " << tb->write_value << endl;
					last_addr = addr;
				}
			}
		}

		if (do_trace)
		{
			m_trace->dump(cycle);
			m_trace->flush();
		}

		cycle++;
		tb->clock = tb->clock == 0 ? 1 : 0;
		if (addr == to_host_addr || addr == to_host_addr + 0x40)
		{
			// cout << "Reached end" << endl;
			break;
		}
        if(cycle == 150000)
        {
        	cout << "Max cycle count exceeded. Exiting " << endl;
			max_cycle = true;
        	break;
        }
	}

	int64_t res = tb->rootp->RISC_V_Cpu__DOT__registers[10];
	int64_t test_res = tb->rootp->RISC_V_Cpu__DOT__registers[17];
	int64_t gp = tb->rootp->RISC_V_Cpu__DOT__registers[3];

	int failed_test = gp >> 1;

	// cout << "Result: " << res << " Test res:" << test_res << " GP res: " << gp << " Failed test id: " << failed_test << endl;

	if(failed_test == 0 && !max_cycle)
	{
		cout << "TEST PASSED" << endl;
	}
	else
	{
		cout << "TEST FAILED - TEST ID: " << failed_test << endl;
	}

	if (do_trace)
	{
		m_trace->close();
		m_trace = nullptr;
	}

	return failed_test;
}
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
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"
#include "/home/Filip/.teroshdl/build/VRISC_V_Cpu.h"
#include "/home/Filip/.teroshdl/build/VRISC_V_Cpu___024root.h"
using namespace std;

//const char * cmd = "riscv64-unknown-elf-objcopy /run/media/Filip/E_Volume/programming/clion/RISC-V_test/cmake-build-debug-risc-v64/RISC_V_test --dump-section .text=/dev/stdout";
const char * cmd = "riscv64-unknown-elf-objcopy /run/media/Filip/E_Volume/programming/riscv-tests/isa/rv64ui-p-add --dump-section .text.init=/dev/stdout";
int main(int argc, char **argv)
{
	Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);

	// Create an instance of our module under test
	VRISC_V_Cpu *tb = new VRISC_V_Cpu;

	VerilatedVcdC	*m_trace;

	m_trace = new VerilatedVcdC;
	tb->trace(m_trace, 99);
	m_trace->open("dump.vcd");

	void* cpu_memory = malloc(5000);

	memset(cpu_memory, 0, 5000);

	std::array<char, 8192> buffer{};

	std::unique_ptr<FILE, int(*)(FILE*)> pipe(popen(cmd, "r"), pclose);
	if (!pipe)
		throw std::runtime_error("popen() failed!");

	std::size_t bytesread = fread(buffer.data(), sizeof(buffer.at(0)), sizeof(buffer), pipe.get());
	std::cout << "Bytes read: " << bytesread << "\n";

    memcpy(cpu_memory, buffer.data(), bytesread);

	//tb->rootp->RISC_V_Cpu__DOT__registers[10] = 69;
	// tb->rootp->RISC_V_Cpu__DOT__registers[11] = 12;
	// Tick the clock until we are done
	int cycle = 1;
	tb->clock = 0;
	while(!Verilated::gotFinish())
	{
		// cout << cycle << " - " << std::to_string(tb->a_Clock) << endl;
		tb->eval();
		uint32_t addr = tb->eff_addr;

		if (tb->load_done)
			tb->load_done = false;


		if (addr < 0 || addr >= 5000)
		{
			cout << "Address out of bounds: " << addr << endl;
		}
		else
		{
			if(tb->do_load)
			{
				switch(tb->DataSize)
				{
					case 8: tb->read_value = static_cast<uint8_t*>(cpu_memory)[addr]; break;
					case 16: tb->read_value = *reinterpret_cast<uint16_t*>(static_cast<char*>(cpu_memory) + addr); break;
					case 32: tb->read_value = *reinterpret_cast<uint32_t*>(static_cast<char*>(cpu_memory) + addr); break;
					case 64: tb->read_value = *reinterpret_cast<uint64_t*>(static_cast<char*>(cpu_memory) + addr); break;
					default: assert(0);
				}
				tb->load_done = true;
			}
			if (tb->do_store)
			{
				switch(tb->DataSize)
				{
					case 8: static_cast<uint8_t*>(cpu_memory)[addr] = tb->write_value; break;
					case 16: *reinterpret_cast<uint16_t*>(static_cast<char*>(cpu_memory) + addr) = tb->write_value; break;
					case 32: *reinterpret_cast<uint32_t*>(static_cast<char*>(cpu_memory) + addr) = tb->write_value; break;
					case 64: *reinterpret_cast<uint64_t*>(static_cast<char*>(cpu_memory) + addr) = tb->write_value; break;
					default: assert(0);
				}
			}
		}

		m_trace->dump(cycle);
		m_trace->flush();
		cycle++;
		tb->clock = tb->clock == 0 ? 1 : 0;
		if ((addr < 0 || addr >= 5000))
		{
			break;
		}
        if(cycle == 25000)
        {
        	cout << "Max cycle count exceeded. Exiting " << endl;
        	break;
        }
	}

	int64_t res = tb->rootp->RISC_V_Cpu__DOT__registers[10];

	cout << "Result: " << res << endl;

	m_trace->close();
	m_trace = nullptr;

	free(cpu_memory);
	exit(EXIT_SUCCESS);
}
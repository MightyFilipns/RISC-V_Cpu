#include <stdlib.h>
#include <iostream>
#include <fstream>
#include <format>
#include <stdio.h>
//#include "Vtestcpu.h"
//#include "verilated.h"
#include "/home/Filip/.teroshdl/build/Vtestcpu.h"
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"
using namespace std;

int main(int argc, char **argv)
{
	Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);

	// Create an instance of our module under test
	Vtestcpu *tb = new Vtestcpu;

	VerilatedVcdC	*m_trace;


	m_trace = new VerilatedVcdC;
	tb->trace(m_trace, 99);
	m_trace->open("dump.vcd");

	void* cpu_memory = malloc(5000);

	memset(cpu_memory, 0, 5000);

    int offset = 0;

  	const char * cmd = "riscv32-unknown-elf-objcopy /run/media/Filip/E_Volume/programming/clion/RISC-V_test/cmake-build-debug-risc-v64/RISC_V_test --dump-section .text=/dev/stdout";
	std::array<char, 1024> buffer;

	//std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd, "r"), pclose);
	std::unique_ptr<FILE, int(*)(FILE*)> pipe(popen(cmd, "r"), pclose);
	if (!pipe)
    {
		throw std::runtime_error("popen() failed!");
	}

	std::size_t bytesread;
	bytesread = fread(buffer.data(), sizeof(buffer.at(0)), sizeof(buffer), pipe.get());
	std::cout << "Bytes read: " << bytesread << "\n";

    memcpy(cpu_memory, buffer.data(), bytesread);



	// Tick the clock until we are done
	int cycle = 1;
	tb->a_Clock = 0;
	while(!Verilated::gotFinish())
	{
		// cout << cycle << " - " << std::to_string(tb->a_Clock) << endl;
		tb->eval();
		tb->a_Clock = tb->a_Clock == 0 ? 1 : 0;
		uint32_t addr = tb->a_Address;
		// TODO: can segfault if addr is too large
		if(tb->a_WriteSize == 0) // Read
		{
            auto val = *reinterpret_cast<uint32_t*>(static_cast<char*>(cpu_memory) + addr);
            // printf("Reading memory at: %d, val: %b \n", addr, val);
            tb->a_ReadResult = val;
		}
		else // Write
		{
			// printf("Writign at: %d\n", addr);
			switch(tb->a_WriteSize)
            {
                case 8: static_cast<uint8_t*>(cpu_memory)[addr] = tb->a_ToWrite; break;
               	case 16: *reinterpret_cast<uint16_t*>(static_cast<char*>(cpu_memory) + addr) = tb->a_ToWrite; break;
                case 32: *reinterpret_cast<uint32_t*>(static_cast<char*>(cpu_memory) + addr) = tb->a_ToWrite; break;
				case 64: *reinterpret_cast<uint64_t*>(static_cast<char*>(cpu_memory) + addr) = tb->a_ToWrite; break;
                default: assert(0);
            }
		}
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

	free(cpu_memory);
	exit(EXIT_SUCCESS);
}
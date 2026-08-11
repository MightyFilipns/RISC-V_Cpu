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
#include <csignal>
#include <elfio/elfio.hpp>
#include <filesystem>
#include <queue>
#include <mutex>
#include <termios.h>

namespace fs = std::filesystem;


//#include "Vtestcpu.h"
//#include "verilated.h"
#include "/usr/share/verilator/include/verilated.h"
#include "/usr/share/verilator/include/verilated_funcs.h"
#include "/usr/share/verilator/include/verilated_vcd_c.h"
#include "/home/Filip/.config/Code-OSS/User/workspaceStorage/f1c450fb8d77d404d259361fc841af19/teros-technology.teroshdl/teroshdl/RISCV_CPU_20260609192439_933d291de82f3a17/VRISC_V_Cpu.h"
#include "/home/Filip/.config/Code-OSS/User/workspaceStorage/f1c450fb8d77d404d259361fc841af19/teros-technology.teroshdl/teroshdl/RISCV_CPU_20260609192439_933d291de82f3a17/VRISC_V_Cpu___024root.h"
//#include "VRISC_V_Cpu.h"
//#include "VRISC_V_Cpu___024root.h"
using namespace std;

constexpr int mem_size = 128*1024*1024;
const uint offset_mem = 0x80000000;
constexpr uint64_t max_cycle = ~0;
void* cpu_memory = nullptr;

constexpr bool Single_test = true;
const char * file_to_read = "/home/Filip/Documents/buildroot/output/images/RISC_V_test2.bin";//"/run/media/Filip/E_Volume/programming/riscv-tests/isa/rv64ua-p-amoadd";

bool load_raw = true;
const char * test_dir = "/run/media/Filip/E_Volume/programming/riscv-tests/isa/";
// string test_prefix = "rv64um-p-";
string test_prefix = "rv64ua-p-";
int RunTest(const char * str, bool do_trace);
void RunAllTests();

int last_addr = 0;

queue<char> input_queue;

std::mutex input_mutex;

void stdin_reader()
{
	termios old_termios;
	tcgetattr(STDIN_FILENO, &old_termios);

	termios new_termios = old_termios;

	// Disable canonical mode and echo
	new_termios.c_lflag &= ~(ICANON | ECHO);

	// Read one character at a time
	new_termios.c_cc[VMIN] = 1;
	new_termios.c_cc[VTIME] = 0;

	tcsetattr(STDIN_FILENO, TCSANOW, &new_termios);

	char c;

	while (std::cin.get(c)) {
		std::lock_guard lock(input_mutex);
		input_queue.push(c);
	}
}

bool try_get_input(char& c)
{
	std::lock_guard lock(input_mutex);

	if (input_queue.empty())
		return false;

	c = input_queue.front();
	input_queue.pop();
	return true;
}

int main(int argc, char **argv) 
{
	cpu_memory = malloc(mem_size);

	memset(cpu_memory, 0, mem_size);

	Verilated::traceEverOn(true);
	// Initialize Verilators variables
	Verilated::commandArgs(argc, argv);

	// Disable buffering so vscode prints immediately
	setvbuf(stdout, NULL, _IONBF, 0);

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

	auto test_start = std::chrono::steady_clock::now();

	memset(cpu_memory, 0, mem_size);

	ELFIO::elfio reader;

	int to_host_addr = -0x100;

	if (!load_raw && reader.load(str))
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

	if(load_raw)
	{
		streampos size;
		char * memblock;
		ifstream file (str, ios::in|ios::binary|ios::ate);
		if (file.is_open())
		{
			size = file.tellg();
			memblock = new char [size];
			file.seekg (0, ios::beg);
			file.read (memblock, size);
			file.close();

			memcpy(static_cast<uint8_t*>(cpu_memory) + 0x1FF000, memblock, size);

			delete[] memblock;
		}
	}

	// Tick the clock until we are done
	uint64_t cycle = 1;
	tb->clock = 0;
	tb->RX = 1;
	tb->enable = 0;
	tb->eval();
	tb->clock = 1;
	tb->eval();
	tb->enable = 1;
	tb->clock = 0;


	bool max_cycle_reached = false;
	bool has_printed = false;
	bool trapped = 0;
	int max_dump = -1;

	uint64_t old_pc = 0;
	int pc_same = 0;
	uint64_t disable_ints = 0;

	std::thread reader_thread(stdin_reader);

	pthread_setname_np(reader_thread.native_handle(), "stdin_reader");

	reader_thread.detach();

	while(!Verilated::gotFinish())
	{
		// cout << cycle << " - " << std::to_string(tb->a_Clock) << endl;
		tb->eval();
		uint32_t addr = tb->eff_addr;
		if (addr != 0)
		{
			// addr -= offset_mem;
		}
/*
		if(tb->rootp->RISC_V_Cpu__DOT__PC != old_pc) 
		{
			old_pc = tb->rootp->RISC_V_Cpu__DOT__PC;
			pc_same = 0;
		}
		else
		{
			pc_same++;
		}

		if(pc_same >= 20'000)
		{
			cout << "PC stuck" << endl;
			break;
		}
*/
/*
		if(tb->rootp->RISC_V_Cpu__DOT__PC == 0xffffffff800016e4 && !trapped)
		{
			trapped = true;
			std::raise(SIGTRAP);
		}
*/
		auto thr = tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__THR;
		auto ts = tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__do_send;


		if (ts && !has_printed && thr != '\r')
		{
			cout << thr;
			if (tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__IER & 2)
				tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__trans_empty = 1;
			tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__UART_regs[5] = tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__UART_regs[5] | (1 << 5) | (1 << 6);
			has_printed = true;
		}

		if (!(tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__UART_regs[5] & 1))
		{
			if (char c; try_get_input(c))
			{
				tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__RBR = c;
				if (tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__IER & 1)
					tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__data_aval = 1;
				tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__UART_regs[5] = tb->rootp->RISC_V_Cpu__DOT__iommu__DOT__UART_regs[5] | 1;
			}
		}


/*
		if (tb->rootp->RISC_V_Cpu__DOT__PC == 0x0000002ae782d9a0 || tb->rootp->RISC_V_Cpu__DOT__PC == 0x0000003fa1f181cc)
		{
			cout << "BREAK at:" << std::hex << tb->rootp->RISC_V_Cpu__DOT__PC << std::dec << endl;
			break;
		}


		if(tb->rootp->RISC_V_Cpu__DOT__PC == 0xffffffff802c70a4 && max_dump == -1)
		{
			max_dump = 0;
		}



		if (do_trace && cycle > (13'931'988 - 200'000) && max_dump < 250'000)
		{
			m_trace->dump(cycle);
			max_dump++;
		}
*/
		if (has_printed && !ts)
			has_printed = false;

		if (tb->load_done_in)
			tb->load_done_in = false;

		if (tb->store_done_in)
			tb->store_done_in = false;


		if (addr < 0 || addr >= mem_size)
		{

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
			}
		}

		cycle++;
		tb->clock = tb->clock == 0 ? 1 : 0;
/*
		if (addr == to_host_addr || addr == to_host_addr + 0x40)
		{
			// cout << "Reached end" << endl;
			break;
		}*/
        if(cycle == max_cycle)
        {
        	cout << "Max cycle count exceeded. Exiting " << endl;
			max_cycle_reached = true;
        	break;
        }
	}

	int64_t res = tb->rootp->RISC_V_Cpu__DOT__registers[10];
	int64_t test_res = tb->rootp->RISC_V_Cpu__DOT__registers[17];
	int64_t gp = tb->rootp->RISC_V_Cpu__DOT__registers[3];

	int failed_test = gp >> 1;

	// cout << "Result: " << res << " Test res:" << test_res << " GP res: " << gp << " Failed test id: " << failed_test << endl;

	if(failed_test == 0 && !max_cycle_reached)
	{
		cout << "TEST PASSED" << endl;
	}
	else
	{
		cout << "TEST FAILED - TEST ID: " << failed_test << endl;
	}

	if (do_trace)
	{
		m_trace->flush();
		m_trace->close();
		m_trace = nullptr;
	}

	cout << "Final Cycle: " << cycle << " PC: " << std::hex << tb->rootp->RISC_V_Cpu__DOT__PC << std::dec << " Max dump: " << max_dump << endl;
	cout << "Cycles " << tb->rootp->RISC_V_Cpu__DOT__CSR_hndl__DOT__MTIME << endl;
	cout << "Time elapsed: " << std::chrono::duration_cast<std::chrono::duration<double>>(std::chrono::steady_clock::now() - test_start).count() << endl;

	return failed_test;
}
# Darkhorse-32

**A custom RISC-V processor implemented in Verilog, targeting the Sipeed Tang Nano 1K FPGA.**

Darkhorse-32 brings together a processor RTL design, FPGA integration, UART communication, simulation testbenches, example software, and a custom host-side IDE.

> **Status:** This repository documents the project structure and intended workflow. Update the verification and hardware-results sections with measured results from your actual simulation and Tang Nano 1K board before describing the implementation as fully validated.

## Contents

- [Project Overview](#project-overview)
- [Repository Structure](#repository-structure)
- [Architecture](#architecture)
- [Target Hardware](#target-hardware)
- [Simulation](#simulation)
- [FPGA Implementation](#fpga-implementation)
- [UART Interface](#uart-interface)
- [Software and IDE](#software-and-ide)
- [Hardware Validation](#hardware-validation)
- [Current Status](#current-status)
- [Future Work](#future-work)

## Project Overview

Darkhorse-32 is a custom RISC-V processor project written in Verilog. The design is organized into reusable processor modules and a board-specific FPGA integration layer for the Sipeed Tang Nano 1K.

The repository also includes UART transmitter and receiver modules, simulation testbenches, an example assembly program, a program-memory image, and a Python-based IDE.

### Project objectives

- Design and integrate a RISC-V processor using Verilog.
- Simulate the processor and its FPGA-facing logic using dedicated testbenches.
- Synthesize and implement the design for the Tang Nano 1K FPGA.
- Provide UART communication between the FPGA and a host computer.
- Develop and run example programs using the project's software workflow and custom IDE.

## Repository Structure

```text
Darkhorse-32/
├── rtl/
│   ├── core/             # Processor datapath, control and memories
│   ├── peripherals/      # UART transmitter and receiver
│   └── fpga/             # FPGA-specific top-level integration
│
├── constraints/          # Tang Nano 1K pin constraints
├── simulation/           # Verilog testbenches
├── software/
│   ├── programs/         # Assembly source programs
│   └── program.mem       # Instruction/program memory image
├── ide/                  # Python-based RISC-V IDE
├── bitstream/            # FPGA programming file(s)
├── README.md
└── .gitignore
```

## Architecture

The RTL is divided into three layers:

### Processor core — `rtl/core/`

| Module | Responsibility |
|---|---|
| `top.v` | Integrates the processor modules |
| `instruction_fetch_unit.v` | Fetches instructions |
| `instruction_memory.v` | Stores instructions |
| `control_unit.v` | Decodes instructions and generates control signals |
| `alu.v` | Performs arithmetic and logical operations |
| `register_file.v` | Provides processor registers |
| `imm_gen.v` | Generates immediate values |
| `branch_logic.v` | Evaluates branch conditions |
| `data_memory.v` | Provides data-memory functionality |

### Peripherals — `rtl/peripherals/`

| Module | Responsibility |
|---|---|
| `uart_tx.v` | UART transmission |
| `uart_rx.v` | UART reception |

### FPGA integration — `rtl/fpga/`

| Module | Responsibility |
|---|---|
| `fpga_top.v` | Integrates the processor with FPGA-level signals and peripherals |

The exact instruction subset, reset behavior, memory organization, clock frequency, UART baud rate, and module interfaces should be taken from the RTL and constraints. Document those values here once they have been checked against the current source.

## Target Hardware

| Item | Target |
|---|---|
| FPGA board | Sipeed Tang Nano 1K |
| FPGA device | Gowin GW1NZ-LV1QN48C6/I5 |
| HDL | Verilog |
| Pin constraints | `constraints/tang_nano_1k.cst` |
| Host communication | UART |

Use a **3.3 V UART adapter** for FPGA GPIO communication and connect the adapter's ground to the board's ground. Cross the signals: adapter TX to FPGA UART RX, and adapter RX to FPGA UART TX. Confirm the actual pin assignments in the constraints file before wiring.

## Simulation

Testbenches are located in `simulation/`:

- `tb_top.v` — processor-level testbench.
- `tb_fpga_top.v` — FPGA integration testbench.
- `tb_uart_top.v` — UART testbench.

Run the testbenches with a supported Verilog simulator. Add the exact compile/run commands and expected pass messages after confirming the simulator and source-file dependencies used by this project.

A simulation result should be considered passing only when the testbench checks the expected behavior and reports a clear pass condition.

## FPGA Implementation

The FPGA integration top-level is `fpga_top.v`, and the Tang Nano 1K pin assignments are defined in `constraints/tang_nano_1k.cst`.

The implementation workflow is:

1. Open or create the FPGA project in the supported Gowin toolchain.
2. Select the correct Tang Nano 1K FPGA device.
3. Add the required RTL source files.
4. Set the FPGA top-level module to `fpga_top`.
5. Add `constraints/tang_nano_1k.cst`.
6. Run synthesis.
7. Run place and route.
8. Review implementation and timing reports.
9. Generate the programming file.
10. Program the Tang Nano 1K and perform the hardware tests below.

The exact tool version, project settings, clock constraints, and programming procedure should be recorded after a clean build has been reproduced.

## UART Interface

The project includes separate UART transmit and receive modules. UART is intended to provide a communication path between the FPGA implementation and a host computer.

Before using the interface, verify the following from the RTL and constraints:

- UART TX and RX FPGA pin assignments.
- UART baud rate and frame format.
- Clock frequency and baud-rate divider configuration.
- Reset polarity and reset sequence.
- Host-side serial port settings.

## Software and IDE

The `software/` directory contains example processor software and the program-memory image. The `ide/` directory contains the Python-based IDE.

Example source currently included:

- `fibonacci_myprocessor.s`

The program-loading and assembly workflow should be documented with the exact commands and tool requirements once verified. Include the expected program output so that another user can reproduce the test.

## Hardware Validation

Record hardware validation separately from simulation and FPGA build results.

A useful hardware test record includes:

- Tang Nano 1K board revision and FPGA device.
- Bitstream filename and build/tool version.
- Program executed.
- UART adapter and pin connections.
- Host serial settings.
- Expected output and observed output.
- A photograph, terminal capture, or other reproducible evidence.

Do not mark a test as passing unless it has been run on the physical board and the observed result matches the expected result.

## Current Status

Update this table as the project is tested.

| Area | Status |
|---|---|
| Processor RTL organization | Included in repository |
| UART RTL organization | Included in repository |
| Tang Nano 1K integration and constraints | Included in repository |
| Simulation testbenches | Included in repository |
| FPGA synthesis and place-and-route | Record verified build result |
| Bitstream programming | Record verified board result |
| UART communication on hardware | Record verified test result |
| IDE workflow | Document and verify end-to-end workflow |

## Future Work

Potential next steps include:

- Expand processor instruction coverage and verification.
- Add automated simulation and regression tests.
- Document synthesis resource utilization and timing.
- Improve the IDE's assemble, load, and run workflow.
- Add more assembly test programs.
- Add reproducible hardware demonstrations.

## License

Add a license before accepting reuse or contributions. Make sure the license covers only code and assets that you have the right to distribute.

# Darkhorse-32

**A custom RV32I processor system implemented in Verilog for the Sipeed Tang Nano 1K FPGA, with a UART bootloader, memory-mapped I/O, and a host-side assembly IDE.**

Darkhorse-32 combines a processor core, FPGA wrapper, UART-based program upload path, memory-mapped peripherals, and a Python host application. The project is built around the Sipeed Tang Nano 1K and its Gowin GW1NZ-LV1QN48C6/I5 FPGA.

![Darkhorse-32 system architecture](images/darkhorse32_architecture.png)

## Highlights

- Verilog processor core with instruction fetch, control, register file, ALU, branch logic, immediate generation, and instruction/data memory.
- FPGA wrapper integrating reset/clock handling, UART receive/transmit, an upload state machine, and LED status outputs.
- UART program upload from a host PC using a packet-based protocol.
- Memory-mapped UART transmit and GPIO/LED registers.
- Python-based host IDE with a two-pass assembler, packet framing, and serial monitor.
- Demonstrated assembly upload and execution on the Tang Nano 1K, including a Fibonacci sequence output.

## System overview

The design is organized into three main parts:

1. **Host PC:** `rv32i_ide.py` provides the assembly editor, two-pass assembler, packet framing, serial-port selection, and serial monitor.
2. **FPGA wrapper:** `fpga_top.v` integrates the processor with the UART bootloader, upload FSM, reset/clock logic, and status LEDs.
3. **Processor core:** `top.v` integrates the fetch unit, control unit, register file, immediate generator, ALU, branch logic, and memories.

The architecture diagram above summarizes the host-to-FPGA upload path and the processor/peripheral integration.

## Hardware platform

| Item | Configuration |
|---|---|
| FPGA board | Sipeed Tang Nano 1K |
| FPGA device | Gowin GW1NZ-LV1QN48C6/I5 |
| HDL | Verilog |
| Board oscillator | 27 MHz |
| Host OS shown in demonstration | Ubuntu 24.04 |
| UART interface | USB-to-UART adapter |
| Serial format shown in IDE | 115200 baud, 8 data bits, no parity, 1 stop bit (8N1) |

### Physical setup

The photograph below shows the Tang Nano 1K connected on a breadboard with the USB/UART cabling used during the hardware demonstration.

![Darkhorse-32 Tang Nano 1K hardware setup](images/tang_nano1k_hardware.jpg)

### Pin assignments

The current system architecture uses the following board connections. Check these against `constraints/tang_nano_1k.cst` before rewiring or using a different hardware revision.

| Signal | Tang Nano 1K pin | Description |
|---|---:|---|
| Clock | 47 | 27 MHz oscillator input |
| Reset | 13 | Reset button input |
| UART RX | 23 | FPGA receives data from host adapter TX |
| UART TX | 22 | FPGA transmits data to host adapter RX |
| Red LED | 9 | Framing/checksum error status |
| Blue LED | 10 | Held/reset or upload status |
| Green LED | 11 | Processor running status |

**UART wiring:** connect adapter TX to FPGA UART RX, adapter RX to FPGA UART TX, and GND to GND. Use a 3.3 V UART signal level; do not drive FPGA GPIO with 5 V logic.

## Processor architecture

The processor core is integrated in `rtl/core/top.v` and is composed of these functional blocks:

| Module | Role |
|---|---|
| `instruction_fetch_unit.v` | Program-counter and instruction-fetch logic |
| `instruction_memory.v` | Instruction storage and upload-side write interface |
| `control_unit.v` | Instruction decode and control-signal generation |
| `register_file.v` | 32 × 32-bit general-purpose register file, with x0 treated as the zero register |
| `imm_gen.v` | Sign-extended immediate generation |
| `alu.v` | Arithmetic and logical execution |
| `branch_logic.v` | Conditional branch evaluation |
| `data_memory.v` | Data-memory read/write logic |

The architecture diagram shows the implemented datapath and the instruction/operation groups represented in the design. Refer to the RTL as the definitive source for exact instruction coverage and implementation details.

### Memory-mapped I/O

The system architecture assigns these memory-mapped locations:

| Address | Function |
|---|---|
| `0x000–0x0FF` | Data memory region |
| `0x100` | UART TX register |
| `0x108` | GPIO/LED register |

A store to the UART TX MMIO register is used by the example software to send characters to the host serial monitor.

## UART bootloader and program upload

The FPGA wrapper contains a UART receiver, upload state machine, and UART transmitter. The architecture diagram documents the upload packet as:

```text
[0x55] [0xAA] [LEN] [PAYLOAD ...] [XOR_CSUM]
```

The upload FSM is shown with the following states:

```text
S_IDLE → S_SYNC → S_LEN → S_DATA → S_CSUM
```

The host IDE frames the assembled program, sends it over UART, and reports the upload result in its serial monitor. The FPGA-side upload logic writes the received program words into instruction memory and controls when the processor is held and released.

## Synthesis and FPGA resource utilization

The following screenshots are from the Darkhorse-32 synthesis and FPGA implementation workflow.

### Yosys synthesis statistics

The captured Yosys report shows 939 mapped cells, including LUT primitives, flip-flop primitives, ALU cells, and RAM16SDP4 primitives.

![Yosys synthesis statistics](images/synthesis_statistics.png)

Selected counts from the captured report:

| Yosys cell type | Count |
|---|---:|
| Total cells | 939 |
| LUT1 | 4 |
| LUT2 | 147 |
| LUT3 | 236 |
| LUT4 | 223 |
| ALU | 106 |
| DFF-family cells | 174 |
| RAM16SDP4 | 40 |
| IBUF | 3 |
| OBUF | 4 |

### nextpnr device resource report

The captured nextpnr utilization report shows the design within the reported Tang Nano 1K resource capacities.

![nextpnr FPGA resource utilization](images/nextpnr_resource_utilization.png)

| Resource | Used | Available | Reported utilization |
|---|---:|---:|---:|
| LUT4 | 1,054 | 1,152 | 91% |
| IOB | 7 | 41 | 17% |
| ALU | 124 | 864 | 14% |
| DFF | 414 | 864 | 47% |
| RAM16SDP4 | 40 | 72 | 55% |

The Yosys synthesis cell counts and nextpnr device-resource counts are reported at different stages of the flow and should not be added together or treated as identical categories.

> **Timing note:** The screenshots included here document synthesis statistics and device-resource utilization. They do not show a timing summary or timing-closure result, so no maximum operating frequency or timing-slack claim is made here.

## Host IDE and hardware demonstration

The host-side application is `rv32i_ide.py`. The IDE screenshot shows an assembly editor, serial-port selection, an Assemble action, an Upload & Run action, and a serial monitor configured for 115200 8N1.

### Assembly program

The example program shown below generates seven Fibonacci terms and writes the output through the UART TX MMIO register at `0x100`.

![Fibonacci assembly source in Darkhorse-32 IDE](images/ide_fibonacci_source.png)

### Upload and execution output

The serial-monitor capture shows successful assembly and upload messages, followed by the output:

```text
0 1 1 2 3 5 8
```

The IDE reports a 27-word program (108 bytes) and an upload packet of 113 bytes in the captured run.

![Darkhorse-32 IDE serial monitor showing program output](images/ide_serial_output.png)

This is the project's hardware demonstration evidence: an assembly program is assembled by the host IDE, uploaded over the serial interface, and its output is observed in the IDE's serial monitor.

## Repository structure

```text
Darkhorse-32/
├── rtl/
│   ├── core/
│   ├── peripherals/
│   └── fpga/
├── constraints/
├── simulation/
├── software/
│   └── programs/
├── ide/
├── bitstream/
├── images/
│   ├── darkhorse32_architecture.png
│   ├── tang_nano1k_hardware.jpg
│   ├── synthesis_statistics.png
│   ├── nextpnr_resource_utilization.png
│   ├── ide_serial_output.png
│   └── ide_fibonacci_source.png
├── README.md
└── .gitignore
```

## Build and reproduction

The project uses Yosys for synthesis, nextpnr for place-and-route, and Apicula's `gowin_pack` for Gowin bitstream packaging. Tool versions and command-line options can affect mapping and device-resource reports; use the versions recorded for the build you are reproducing.

### 1. Synthesize the FPGA top level

From the repository root, create a build directory and run the Yosys flow:

```bash
mkdir -p build

YOSYS_SCRIPT=""
while IFS= read -r src; do
    YOSYS_SCRIPT+="read_verilog $src; "
done < <(find rtl -type f -name '*.v' | sort)

YOSYS_SCRIPT+="hierarchy -check -top fpga_top; "
YOSYS_SCRIPT+="synth_gowin -nowidelut -top fpga_top -json build/darkhorse32_synth.json; "
YOSYS_SCRIPT+="stat; "

yosys -l build/synthesis.log -p "$YOSYS_SCRIPT"
```

### 2. Place and route

For a `nextpnr-himbaechel` build configured with the Gowin backend:

```bash
nextpnr-himbaechel \
    --json build/darkhorse32_synth.json \
    --write build/darkhorse32_pnr.json \
    --device GW1NZ-LV1QN48C6/I5 \
    --vopt cst=constraints/tang_nano_1k.cst \
    --freq 27 \
    --report build/pnr_report.json \
    2>&1 | tee build/place_route.log
```

Check the complete log for placement/routing completion and timing information. A utilization summary by itself does not establish timing closure.

### 3. Package the bitstream

With Apicula installed and its environment active:

```bash
gowin_pack \
    -d GW1NZ-1 \
    -o build/darkhorse32.fs \
    build/darkhorse32_pnr.json
```

The generated `.fs` file is the FPGA programming image. Use the programming procedure appropriate to your installed board tools.

## Verification status represented in this README

| Stage | Evidence included |
|---|---|
| RTL architecture | System architecture diagram |
| Physical board setup | Tang Nano 1K hardware photograph |
| Yosys synthesis | Captured synthesis statistics |
| FPGA resource mapping | Captured nextpnr utilization report |
| Host-side assembly | IDE screenshot showing Fibonacci source |
| Program upload and output | IDE serial-monitor screenshot showing Fibonacci terms |

The report intentionally separates synthesis/resource evidence from physical program-execution evidence. Add timing reports, bitstream packaging logs, and further hardware tests when you have captured those results.

## License

## License

Darkhorse-32 is an open-source project licensed under the [MIT License](LICENSE).

Copyright (c) 2026 Nayan Tiwari.

You are free to use, modify, and distribute this software in accordance with the terms of the MIT License.## License



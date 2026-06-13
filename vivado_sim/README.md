# Vivado Simulation Environment for Pigasus First Filter

This directory contains a standalone Vivado-compatible simulation environment for testing the `first_filter.sv` module from Pigasus.

## Directory Structure

```
vivado_sim/
├── src/                      # Source files
│   ├── struct_s.sv           # Parameters (simplified)
│   ├── rom_2port.sv          # Behavioral ROM (replaces Intel altera_syncram)
│   ├── hashtable.sv          # Hashtable module using rom_2port
│   ├── first_filter.sv       # Shift-OR first filter module
│   ├── hashtable_top.sv      # Top-level hashtable (8741 lines)
│   └── frontend.sv           # Frontend combining filter and hashtable
├── tb/                       # Testbench
│   └── tb_first_filter.sv    # Testbench reading output.pkt
├── data/                     # Data files
│   ├── output.pkt            # Packet data (from Pigasus input_gen)
│   ├── match_table.mem       # First filter ROM init
│   └── bitmap0-7.mem         # Hashtable bitmap ROMs (8 files)
├── sim/                      # Simulation scripts
│   ├── run_sim.tcl           # Batch simulation
│   ├── run_sim_gui.tcl       # GUI simulation with waveforms
│   └── run_vivado.sh         # Launch script
└── README.md                 # This file
```

## Prerequisites

- Xilinx Vivado 2020.1 or later
- Vivado in PATH (source settings64.sh)

## Quick Start

### Batch Simulation (No GUI)

```bash
cd sim
vivado -mode batch -source run_sim.tcl
```

### GUI Simulation (With Waveforms)

```bash
cd sim
chmod +x run_vivado.sh
./run_vivado.sh
```

Or manually:

```bash
cd sim
vivado -mode gui -source run_sim_gui.tcl
```

## Module Overview

### first_filter.sv

The `first_filter` implements a Shift-OR pattern matching algorithm. Key features:

- **Input**: 256-bit data stream with SOP/EOP/empty signals
- **Output**: 256-bit filtered data with validity signal
- **Memory**: 16 dual-port ROMs (8192 x 64-bit each) loaded from `match_table.mem`

### Data Flow

```
output.pkt (512-bit flits)
    │
    ▼
tb_first_filter.sv (splits to 256-bit)
    │
    ▼
first_filter.sv
    │
    ▼
out_data, out_valid (to log file)
```

## Packet File Format

The `output.pkt` file contains 520-bit entries per line (hex):
- Bits [519:516]: Control (SOP, EOP, channel)
- Bits [515:512]: Empty byte count (nibble)
- Bits [511:0]: 512-bit packet data

## Simulation Output

Output is logged to `data/first_filter_output.log`:
```
# Time, out_valid, out_data (hex)
1000, 1, <256-bit hex value>
...
```

## Customization

### Change Target Device

Edit `run_sim.tcl` or `run_sim_gui.tcl`:
```tcl
set part_name "xc7a35tcpg236-1"  # Change to your device
```

### Use Different Packet File

Edit `tb/tb_first_filter.sv`:
```systemverilog
parameter PKT_FILE = "../data/your_packet.pkt";
```

## Differences from Original Pigasus

1. **ROM Implementation**: Intel `altera_syncram` replaced with behavioral model using `$readmemh`
2. **Memory Format**: Intel `.mif` converted to Vivado `.mem` format
3. **Width Adaptation**: 512→256 bit conversion done in testbench (original uses hardware adapter)
4. **Simplified Includes**: Only essential parameters from `struct_s.sv`

## Troubleshooting

### "Cannot open file" errors
- Ensure paths are relative to the `sim/` directory
- Check that `data/match_table.mem` exists

### Simulation hangs
- Reduce `MAX_FLITS` parameter in testbench
- Check for X/Z values in ROM initialization

### No output
- Verify ROM is loaded (check `$display` messages)
- Ensure reset is properly released

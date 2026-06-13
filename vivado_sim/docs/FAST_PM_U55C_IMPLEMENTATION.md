# Pigasus Fast Pattern Matcher on Alveo U55C

This document describes the Vivado/Vitis implementation added under `vivado_sim` for offloading the Pigasus fast pattern matcher to an Alveo U55C over PCIe/XRT.

## File Map

| File | Purpose |
| --- | --- |
| `vivado_sim/src/hw/fast_pm_axis_top.sv` | Stream-facing wrapper around `string_matcher_wrapper`. It converts AXI-stream packet sideband into the Pigasus packet and metadata interfaces and exposes `REG_SM_*` counters. |
| `vivado_sim/src/hw/fast_pm_xrt_kernel.sv` | XRT-facing RTL kernel. It has AXI-Lite control registers and one 512-bit AXI master, reads packet buffers from HBM, feeds `fast_pm_axis_top`, writes rule outputs to HBM, and writes a stats cache line. |
| `vivado_sim/package/package_fast_pm_xo.tcl` | Packages the RTL kernel as `fast_pm_xrt_kernel.xo`. |
| `vivado_sim/package/fast_pm_xrt_registers.md` | Register map for the AXI-Lite control interface. |
| `vivado_sim/vitis/fast_pm_u55c_link.cfg` | Vitis link configuration. It creates one compute unit and maps `m_axi_gmem` to `HBM[0]` on `SLR0`. |
| `vivado_sim/vitis/build_fast_pm_xclbin.sh` | Builds the hardware `.xclbin` for the U55C platform. |
| `vivado_sim/host/fast_pm_host.cpp` | XRT host application. It loads `output.pkt`, allocates HBM buffers, starts the kernel, and prints `REG_SM_*` counters. |
| `vivado_sim/host/Makefile` | Builds `fast_pm_host`. |
| `vivado_sim/synth/fast_pm_xrt_kernel_synth_u55c.tcl` | Standalone Vivado synthesis checkpoint for the XRT wrapper. Useful for fast resource/timing checks before full Vitis link. |
| `vivado_sim/tb/tb_fast_pm_axis.sv` | AXI-stream simulation testbench for the stream-facing wrapper. |

## Data Layout in HBM

The kernel uses four host buffers.

### `pkt_data_base`

Each entry is one 512-bit packet flit:

```text
pkt_data_base[i] = packet data bits [511:0]
```

The host program reads each 528-bit line from `output.pkt`, removes the first 16 sideband bits, and copies the 512-bit data payload into this buffer.

### `pkt_meta_base`

Each entry is one 512-bit metadata word. Only byte 0 is used:

```text
pkt_meta_base[i][0]   = SOP
pkt_meta_base[i][1]   = EOP / TLAST
pkt_meta_base[i][7:2] = empty
```

The remaining bits are zero.

### `rule_out_base`

Each entry is one 512-bit rule-output flit from the fast matcher:

```text
rule_out_base[i] = matched rule output data
```

The current host smoke test checks the number of written rule flits through `RULE_WRITE_COUNT`.

### `stats_out_base`

The kernel writes one 512-bit stats word after input is complete and the pipeline is drained:

| Bits | Field |
| --- | --- |
| `[31:0]` | `REG_SM_PKT` |
| `[63:32]` | `REG_SM_META` |
| `[95:64]` | `REG_SM_RULE` |
| `[127:96]` | `REG_SM_CHECK_PKT` |
| `[159:128]` | `REG_SM_CHECK_PKT_SOP` |
| `[191:160]` | `REG_SM_NOCHECK_PKT` |
| `[223:192]` | `REG_SM_BYPASS_AF` |
| `[255:224]` | `REG_SM_CDC_AF` |
| `[287:256]` | `RULE_WRITE_COUNT` |

## Build Commands

Run from the repository root.

### 1. Package the RTL Kernel to `.xo`

```bash
source /home/palhad/Xilinx/Vitis/2022.2/settings64.sh
/home/palhad/Xilinx/Vivado/2022.2/bin/vivado \
  -mode batch \
  -source vivado_sim/package/package_fast_pm_xo.tcl
```

Output:

```text
vivado_sim/package/exports/fast_pm_xrt_kernel.xo
```

### 2. Build the U55C `.xclbin`

```bash
./vivado_sim/vitis/build_fast_pm_xclbin.sh
```

Default platform:

```text
/opt/xilinx/platforms/xilinx_u55c_gen3x16_xdma_3_202210_1/xilinx_u55c_gen3x16_xdma_3_202210_1.xpfm
```

Output:

```text
vivado_sim/vitis/build_u55c_hw/fast_pm_xrt_kernel.hw.xclbin
```

### 3. Build the Host Program

```bash
cd vivado_sim/host
make
```

### 4. Offload to the U55C and Run Packets

```bash
cd vivado_sim/host
source /opt/xilinx/xrt/setup.sh
./fast_pm_host ../vitis/build_u55c_hw/fast_pm_xrt_kernel.hw.xclbin ../data/output.pkt 0
```

Arguments:

```text
./fast_pm_host <xclbin> <output.pkt> [device_index]
```

The host program performs these steps:

1. Loads the `.xclbin` onto the selected U55C.
2. Reads `output.pkt`.
3. Allocates packet-data, packet-meta, rule-output, and stats buffers in HBM.
4. Copies packet data and metadata into HBM.
5. Starts `fast_pm_xrt_kernel`.
6. Waits for completion.
7. Reads the stats buffer back from HBM.
8. Prints the `REG_SM_*` counters.

## Verified Hardware Result

Using `vivado_sim/data/output.pkt`, the hardware result was:

```text
Loaded flits              : 2200
REG_SM_PKT                : 100
REG_SM_META               : 10
REG_SM_RULE               : 10
REG_SM_CHECK_PKT          : 10
REG_SM_CHECK_PKT_SOP      : 10
REG_SM_NOCHECK_PKT        : 90
REG_SM_BYPASS_AF          : 0
REG_SM_CDC_AF             : 0
RULE_WRITE_COUNT          : 10
```

This matches the Vivado simulation and the Pigasus RTL expectation for the fast-pattern-matcher counters.

## Implementation Notes

The current hardware wrapper is intended as a correct first bring-up, not the final high-throughput design.

Important current choices:

- One AXI master port, `m_axi_gmem`, mapped to `HBM[0]`.
- Single-beat AXI reads and writes.
- Packet data and packet metadata are stored in separate HBM buffers.
- Rule outputs are written as 512-bit flits.
- Stats are written after a configurable drain period.
- `drain_cycles` defaults to `4096`.

The next performance step is to replace single-beat HBM accesses with burst reads/writes and, later, split input/output buffers across multiple HBM banks.

# Fast PM U55C Resource and Timing Report

Date: 2026-06-13  
Platform: `xilinx_u55c_gen3x16_xdma_3_202210_1`  
Device: Alveo U55C, `xcu55c-fsvh2892-2L-e`  
Kernel: `fast_pm_xrt_kernel`

## Build Artifacts

The hardware build generated:

```text
vivado_sim/package/exports/fast_pm_xrt_kernel.xo
vivado_sim/vitis/build_u55c_hw/fast_pm_xrt_kernel.hw.xclbin
```

The generated `.xclbin` is intentionally ignored by git because it is a large generated artifact.

## Runtime Clock Report

From `fast_pm_xrt_kernel.hw.xclbin.info`:

| Clock | Type | Frequency |
| --- | --- | --- |
| `hbm_aclk` | SYSTEM | 450 MHz |
| `KERNEL_CLK` | KERNEL | 500 MHz |
| `DATA_CLK` | DATA | 275 MHz |

System clock details:

| Clock | Requested | Achieved |
| --- | --- | --- |
| `ulp_ucs_aclk_kernel_00` | 300 MHz | 275.5 MHz |
| `ulp_ucs_aclk_kernel_01` | 500 MHz | 500 MHz |

The first hardware build is valid, but the data clock was reduced from the requested 300 MHz to about 275.5 MHz.

## Routed Kernel Utilization

From `impl_1_kernel_util_routed.rpt`:

| Resource | Used | User Budget Utilization |
| --- | ---: | ---: |
| LUT | 119,359 | 10.12% |
| LUT as Memory | 31,947 | 5.40% |
| Registers | 111,381 | 4.57% |
| BRAM | 258 | 14.19% |
| URAM | 0 | 0.00% |
| DSP | 144 | 1.60% |

## Full Routed Shell Plus Kernel Utilization

From `impl_1_full_util_routed.rpt`:

| Resource | Used | Device Utilization |
| --- | ---: | ---: |
| CLB LUTs | 243,567 | 18.68% |
| LUT as Logic | 201,782 | 15.48% |
| LUT as Memory | 41,785 | 6.95% |
| CLB Registers | 279,077 | 10.70% |
| Block RAM Tile | 456.5 | 22.64% |
| URAM | 0 | 0.00% |
| DSP | 148 | 1.64% |
| Bonded IOB | 12 | 1.92% |
| Global Clock Buffers | 43 | 4.27% |

This full utilization includes the static/platform logic around the kernel, including PCIe, HBM infrastructure, interconnect, and platform support logic.

## Routed Timing Summary

The Vitis build completed and produced the `.xclbin`.

Key timing observations:

- Vitis selected the final DATA clock at about 275.5 MHz.
- The reported hardware package is valid and was loadable by XRT.
- The generated timing report is available at:

```text
vivado_sim/vitis/build_u55c_hw/reports/link/imp/impl_1_hw_bb_locked_timing_summary_routed.rpt
```

## Hardware Smoke Test

Command:

```bash
cd vivado_sim/host
source /opt/xilinx/xrt/setup.sh
./fast_pm_host ../vitis/build_u55c_hw/fast_pm_xrt_kernel.hw.xclbin ../data/output.pkt 0
```

Observed output:

```text
Loaded flits              : 2200
Max rule flits            : 1024
Drain cycles              : 4096
------------
REG_SM_PKT                : 100
REG_SM_META               : 10
REG_SM_RULE               : 10
REG_SM_CHECK_PKT          : 10
REG_SM_CHECK_PKT_SOP      : 10
REG_SM_NOCHECK_PKT        : 90
REG_SM_BYPASS_AF          : 0
REG_SM_CDC_AF             : 0
RULE_WRITE_COUNT          : 10
------------
```

The hardware counters match the Vivado simulation result for the same packet and bitmap/match-table data.

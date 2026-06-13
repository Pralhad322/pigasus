#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

VITIS_SETTINGS="${VITIS_SETTINGS:-/home/palhad/Xilinx/Vitis/2022.2/settings64.sh}"
PLATFORM="${PLATFORM:-/opt/xilinx/platforms/xilinx_u55c_gen3x16_xdma_3_202210_1/xilinx_u55c_gen3x16_xdma_3_202210_1.xpfm}"
XO_PATH="${XO_PATH:-${ROOT_DIR}/package/exports/fast_pm_xrt_kernel.xo}"
CONFIG_PATH="${CONFIG_PATH:-${SCRIPT_DIR}/fast_pm_u55c_link.cfg}"
BUILD_DIR="${BUILD_DIR:-${SCRIPT_DIR}/build_u55c_hw}"
OUTPUT_XCLBIN="${OUTPUT_XCLBIN:-${BUILD_DIR}/fast_pm_xrt_kernel.hw.xclbin}"

if [[ -f "${VITIS_SETTINGS}" ]]; then
  # shellcheck disable=SC1090
  source "${VITIS_SETTINGS}"
fi

mkdir -p "${BUILD_DIR}/logs" "${BUILD_DIR}/reports" "${BUILD_DIR}/_x_temp"

v++ \
  --link \
  --target hw \
  --platform "${PLATFORM}" \
  --config "${CONFIG_PATH}" \
  --save-temps \
  --temp_dir "${BUILD_DIR}/_x_temp" \
  --log_dir "${BUILD_DIR}/logs" \
  --report_dir "${BUILD_DIR}/reports" \
  "${XO_PATH}" \
  -o "${OUTPUT_XCLBIN}"

echo "Built ${OUTPUT_XCLBIN}"

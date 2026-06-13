# fast_pm_xrt_kernel Register Map

This is the host-visible AXI-Lite map used by `fast_pm_xrt_kernel`.

| Offset | Name | Direction | Description |
| --- | --- | --- | --- |
| `0x00` | `CTRL` | R/W | bit 0 starts the kernel, bit 1 clears done; read returns `{ap_ready, ap_idle, ap_done, running}` in bits `[3:0]`. |
| `0x10` | `pkt_data_base[31:0]` | W | Low 32 bits of the input packet-data buffer address. |
| `0x14` | `pkt_data_base[63:32]` | W | High 32 bits of the input packet-data buffer address. |
| `0x18` | `pkt_meta_base[31:0]` | W | Low 32 bits of the input packet-metadata buffer address. |
| `0x1c` | `pkt_meta_base[63:32]` | W | High 32 bits of the input packet-metadata buffer address. |
| `0x20` | `rule_out_base[31:0]` | W | Low 32 bits of the output rule buffer address. |
| `0x24` | `rule_out_base[63:32]` | W | High 32 bits of the output rule buffer address. |
| `0x28` | `stats_out_base[31:0]` | W | Low 32 bits of the output stats buffer address. |
| `0x2c` | `stats_out_base[63:32]` | W | High 32 bits of the output stats buffer address. |
| `0x30` | `pkt_flits` | W | Number of 512-bit packet flits to read from memory. |
| `0x34` | `max_rule_flits` | W | Maximum number of 512-bit rule flits to write. |
| `0x38` | `drain_cycles` | W | Extra idle cycles after the last input flit before stats are written. |

Input buffers are 512-bit aligned. `pkt_meta_base[i][0]` is SOP, `pkt_meta_base[i][1]` is EOP/TLAST, and `pkt_meta_base[i][7:2]` is `empty`.

`stats_out_base[0]` is one 512-bit word. Lanes `[31:0]`, `[63:32]`, `[95:64]`, `[127:96]`, `[159:128]`, `[191:160]`, `[223:192]`, `[255:224]`, and `[287:256]` contain `REG_SM_PKT`, `REG_SM_META`, `REG_SM_RULE`, `REG_SM_CHECK_PKT`, `REG_SM_CHECK_PKT_SOP`, `REG_SM_NOCHECK_PKT`, `REG_SM_BYPASS_AF`, `REG_SM_CDC_AF`, and `rule_write_count`.

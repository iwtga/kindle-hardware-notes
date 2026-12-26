# PW6 hardware as the running system reports it

Read-only inventory from a Paperwhite 12th gen (`sangria`, serial prefix `33X`), firmware 5.17.1.0.4. Other PW6 variants may use different parts.

| Part | Reported as |
|---|---|
| SoC | MediaTek MT8113 (`MT8113 Bellatrix device`; compatible `mediatek,mt8110`, `mediatek,mt8512`), 2 cores online (ARM part 0xd03, Cortex-A53, running 32-bit) |
| RAM | 979852 kB usable |
| Storage | eMMC, 15388672 KiB |
| Kernel | 5.15.41-lab126, armv7l |
| Display | 1272x1696, 8bpp, driver `hwtcon_v2` |
| E-ink power | `fiti` at i2c 0-0030 |
| Front light | `fp9967` at 0-0026: `fp9967-bl0` warm, `fp9967-bl1` cool, 0-2047 each |
| Power management | ROHM `bd71828` at 1-004b |
| USB port / moisture detection | `max20342` at 0-0035 |
| Touch | `pt_mt` input, `pt` driver, i2c 2-0024 |
| Wi-Fi/Bluetooth | MediaTek `wmt_drv`, `wlan_drv_gen4m` |

The device tree also lists parts with no driver bound here, such as `lis2du12`, `fts`, `ili211x` and wireless charging nodes. That doesn't show the hardware is fitted.

The kernel exposes `/proc/config.gz` and `/sys/firmware/fdt`.

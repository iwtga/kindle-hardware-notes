# Kindle 8th generation (2016, "KT3") hardware notes

Readings from one Kindle 8 (board `eanab`, platform `heisenberg`) on its stock software: firmware 5.16.2.1.1, kernel 3.10.53-lab126. Collected and written up with Claude Code. Other units may use different parts.

For mainline Linux on this model, see [AndreiVladescu's port](https://github.com/AndreiVladescu/Kindle8-Linux-Kernel-7-porting-DIY-SBC).

## Parts, as the running system reports them

| Part | Reported as |
|---|---|
| SoC | Freescale i.MX6 SoloLite, one Cortex-A9, 396 or 996 MHz |
| RAM | 512 MB |
| Storage | eMMC, 3817472 KiB |
| Display | 600x800, 8bpp, driver `mxc_epdc_fb`, panel ED060SCSC1, waveform `V220_C257_BD9501_ED060SCSC1_TC` |
| E-ink power | `fp9928` at i2c 0-0048 |
| Power management, battery | ROHM `bd71815` at 0-004b |
| Touch | Neonode zForce, driver `zforce2`, at 1-0050, firmware 1.0.0.4 |
| Cover sensor | `heisenberg_hall` |
| Wi-Fi | Broadcom BCM43430, driver `dhd`; 2.4 GHz only |
| Front light | none |
| Serial console | `ttymxc0`, 115200 baud |

eMMC layout, in 512-byte sectors:

| Partition | Start | Sectors | Use |
|---|---|---|---|
| `mmcblk0p1` | 65536 | 921600 | system, ext3 |
| `mmcblk0p2` | 987136 | 131072 | `/usr/share/nh`, ext3 |
| `mmcblk0p3` | 1118208 | 131072 | `/var/local`, ext3 (settings and account data) |
| `mmcblk0p4` | 1249280 | 6385664 | USB storage |

There are also two 4 MiB boot partitions.

## Refresh times

Median of 3 rounds, from sending the update until the driver reports it complete. The battery was at about 29 °C.

| Waveform | Full page | Small area (56x64) |
|---|---|---|
| REAGL full (KOReader page turn) | 480 ms | 452 ms |
| GL16 partial | 456 ms | 451 ms |
| GC16_FAST partial (KOReader UI) | 456 ms | 451 ms |
| GC16 full (KOReader flash) | 456 ms | 451 ms |
| AUTO partial | 456 ms | 451 ms |
| DU partial | 220 ms | 215 ms |
| A2 partial (KOReader key flash) | 125 ms | 120 ms |

The "FAST" modes were no faster than the normal ones. Timings don't show ghosting or image quality. All rounds are in [results/](results/wfbench-kt3-5.16.2.1.1.csv).

To repeat this, copy `tools/wfbench-mx6.lua` to `/tmp` on the Kindle and leave KOReader idle. Then, from `/mnt/us/koreader`: `LD_LIBRARY_PATH=libs ./luajit /tmp/wfbench-mx6.lua 3`. The screen flashes, then your page is put back.

## Fastboot

The boot partition holds two U-Boot 2014.04 builds. The second one has `fastboot`, and you can reach it without opening the case. The reboot mode is in the low 4 bits of BD71815 register 0xB7, 5 means fastboot, and it is cleared after one use. As root on the stock system:

```
echo "b7 5" > /sys/class/power_supply/bd7181x_bat/registers
sync
reboot -f bootloader
```

The Kindle appears as USB `1949:d0d0`. `fastboot getvar product` answers `i.mx6sl eanab`, and `fastboot reboot` returns to the normal system. This was tried on one Kindle with firmware 5.16.2.1.1.

- Write only to 0xB7: the same file can change any register of the power chip.
- A wrong flash can stop the Kindle from booting, and it may then need the case opened. Make a backup first, and don't try this if the power button is unreliable: you may need it to force a restart.
- There is no `boot` command to start a kernel from RAM.
- Without the register write, `reboot -f bootloader` just restarts normally, because the kernel stores that mode where this bootloader doesn't look.
- It needs a running system, so it can't rescue a Kindle that no longer boots.

### What each name writes

Read from the table inside the second U-Boot. `fastboot flash` writes the image as it is to the start address, and only checks that it isn't too large.

| Name | Start | Size | What is there on this Kindle |
|---|---|---|---|
| `bootloader` | 0x0 (boot0) | 0x80000 | both U-Boot builds: don't touch |
| `prod` | 0x0 (boot0) | 0x30000 | first U-Boot: don't touch |
| `bist` | 0x30000 (boot0) | 0x40000 | second U-Boot, the one with fastboot: don't touch |
| `idme_data` | 0x80000 (boot0) | 0x1400 | device identity such as the serial number: don't touch |
| `mbr` | 0x0 | 0x400 | partition table |
| `kernel` | 0x41000 | 0xe00000 | device tree, then the kernel (uImage) at +0x19000 |
| `diags_kernel` | 0xe41000 | 0xe00000 | same layout, not used by a normal boot |
| `dtb` | 0x1fc0000 | 0x40000 | not where the device tree in use is |
| `system` | 0x2000000 | 0x1c200000 | `mmcblk0p1` |
| `diags` | 0x1e200000 | 0x4000000 | `mmcblk0p2` |
| `recovery` | 0x22200000 | 0x4000000 | **`mmcblk0p3`: settings and account data, not a recovery system** |
| `cache` | 0x26200000 | 0x1c200000 | start of `mmcblk0p4`, USB storage |
| `userdata` | 0x42400000 | the rest | inside `mmcblk0p4`, USB storage |

Only `diags_kernel` has been flashed: the slot's own contents plus a text marker in its last sector. Read back afterwards, the slot matched the image, and the partition table, the `kernel` slot and the space after `diags_kernel` were unchanged. The Kindle still booted normally.

## Touch

`/sys/devices/platform/zforce2.0/ledlevel` shows the LED level and two photodiode signals for each position. On this working screen, with no finger on it, the signals are about 0x43 to 0x54 everywhere. All zeros could point to a fault on the receiving side.

KOReader takes exclusive control of the touchscreen, so other programs see no events while it runs. `/sys/devices/platform/zforce2.0/test` still reports the number of fingers.

## Battery curve

The stock kernel (3.10.53-lab126) contains this open-circuit voltage table for the battery, given here as a `simple-battery` device tree property. The driver reports a design capacity of 909 mAh.

```
ocv-capacity-table-0 = <4167456 100>, <4109781 95>, <4065242 90>, <4025618 85>,
		       <3989877 80>, <3958031 75>, <3929302 70>, <3900935 65>,
		       <3869637 60>, <3838475 55>, <3815196 50>, <3799778 45>,
		       <3788385 40>, <3779627 35>, <3770675 30>, <3755368 25>,
		       <3736049 20>, <3713545 15>, <3685118 10>, <3645278 5>,
		       <3465599 0>;
```

The table doesn't say which temperature it is for, and it has not been checked against a measured discharge yet.

## Battery temperature

`BD71815_REG_VM_BTMP` (0x5f) read 0xab, and 200 - 0xab = 29 °C matches what the stock driver reports. Mainline's `bd71828-power` driver returned whole degrees where tenths are expected, as of December 2026. A fix was sent to linux-pm on 2026-12-28.

## Cover sensor

The driver's controls are in `/sys/devices/platform/heisenberg_hall.0`: `hall_detect`, `hall_trig_wkup`, `hall_gpio_pullup` and `hall_debug`. There is no `hall_enable`, so KOReader's "Disable cover events" can't work on this firmware ([koreader#16648](https://github.com/koreader/koreader/pull/16648)). The sensor itself has not been tested with a magnet.

## System service properties

[lipc/kt3-5.16.2.1.1.json](lipc/kt3-5.16.2.1.1.json) lists 52 LIPC services and 492 properties with their type and access mode. It covers the services that were running when the system wrote its diagnostic dumps, so it may be incomplete. Values are left out on purpose, because many are personal.

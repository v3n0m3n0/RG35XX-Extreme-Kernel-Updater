# RG35XX Extreme KERNEL Updater `[Experimental]`

Standalone, non-destructive **Extreme KERNEL** updater (`KERNEL-Extreme-Updater.pak`) for **Anbernic RG35XX (2023 / OG)** running the **MiaUI / MinUI ecosystem**.

> **Experimental Release:** This is an **experimental kernel build**. Although it has undergone **dozens of hours of hardware testing**, use it at your own discretion — automatic backup and one-click restore of your previous kernel are built in.

> **Ecosystem Compatibility & Upcoming Release:** Most user-space features (CPU/GPU overclocking controls, HDMI mirror controls, opt-in ZRAM toggle, extended HUD, Wi-Fi/USB scripts) require **[MiaUI-RG35XX-Unofficial-Update-Pack](https://github.com/v3n0m3n0/MiaUI-RG35XX-Unofficial-Update-Pack)**, and maximum PSP performance is unlocked alongside the optimized `ppsspp_libretro.so` core from **[RG35XX-Libretro-Cores-Updater](https://github.com/v3n0m3n0/RG35XX-Libretro-Cores-Updater)**. A new **full compilation** of *Unofficial Update Pack* with additional features is coming soon.

---

## Included Payload (`v1.1.0` — Linux `3.10.37` Extreme)

| Component | Target Path | Size / Count | MD5 |
| :--- | :--- | ---: | :--- |
| **`uImage-rg35xx-extreme`** | `p1:/uImage` | `2,949,576 B` | `71648058d4bdfcd6926fe3a1fa4eb2eb` |
| **Wi-Fi & USB `.ko` modules** | `/lib/modules/3.10.37/` | `30` modules (`5` Wi-Fi + `25` USB) | Verified in `manifest.json` |

### What's New in `v1.1.0`
- **Mono Audio 2× Speed Fix (patch `0041`):** Enforces `channels_min = 2` on both `atm7059_dai.playback` and `codec_atc2603c_dai.playback` so mono audio streams play at proper `1.0×` speed instead of double speed.
- **MiaUI `v3.0.2` / `v3.0.0` Compatibility:** Verified safe alongside both MiaUI `v3.0.2` and `v3.0.0` bases.

### Key Highlights
- **Stable GPU Overclock (`400 / 480 MHz`):** Cortex-A9 tuning and `NANDPLL` GPU overclock (`480 MHz`) with unstable clock levels removed.
- **HDMI Mirroring & Clean Disable:** Null-safe HDMI mirror path and clean output disablement.
- **Quiet & Lean Runtime:** Silenced repetitive battery-gauge resistor log spam; includes Wi-Fi (`8188etv`, `8723bu`) and USB (`xpad`, HID, USB audio, USB Ethernet) kernel modules.
- **Safe Backup & Restore:** Never touches ROMs, saves, BIOS files, or ports; backs up your previous kernel to `/userdata/Backup_Stock_Kernel_Extreme`.

---

## Installation

1. Download **`KERNEL-Extreme-Updater.pak.zip`** from the [latest release](https://github.com/v3n0m3n0/RG35XX-Extreme-Kernel-Updater/releases/latest) (verify with `SHA256SUMS.txt` if desired).
2. Unzip it and copy **`KERNEL-Extreme-Updater.pak`** to **`Tools`** on your SD card (`/mnt/SDCARD/Tools/KERNEL-Extreme-Updater.pak`).
3. On your RG35XX, press **`MENU`**, open **Tools**, and launch **KERNEL Extreme Updater**.
4. Select **Install / Update** (your previous kernel is backed up to `/userdata/Backup_Stock_Kernel_Extreme`).

To revert anytime, launch **KERNEL Extreme Updater** and select **Restore Previous Kernel**.

---

## License & Source (GNU GPL v2)

- **License:** **GNU General Public License v2.0** — see [`LICENSE`](LICENSE). Free to use, modify, and redistribute under GPLv2.
- **Source & Modifications:** Built from [`rg35xx-cfw/s500_kernel`](https://github.com/rg35xx-cfw/s500_kernel) (`81cc77b59250341b9abe90ed4188cde7b7aa1eeb`) with [`config/rg35xx-extreme.config`](config/rg35xx-extreme.config), Extreme patches in [`patches/`](patches/) (`0036`, `0038`–`0041`), and [`tools/build_kernel_rg35xx.ps1`](tools/build_kernel_rg35xx.ps1), modified on `2026-12-24` by `@v3n0m3n0` (GPLv2 §2(a)).
- **Written Offer (GPLv2 §3(b)):** Complete corresponding source is available for at least 3 years upon request via [GitHub Issues](https://github.com/v3n0m3n0/RG35XX-Extreme-Kernel-Updater/issues).
- **No Warranty (GPLv2 §§11–12):** Provided as-is, **WITHOUT ANY WARRANTY** of any kind.

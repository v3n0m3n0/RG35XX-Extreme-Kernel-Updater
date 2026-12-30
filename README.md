# RG35XX Extreme KERNEL Updater `[Experimental]`

Standalone, non-destructive **Extreme KERNEL** updater (`KERNEL-Extreme-Updater.pak`) for **Anbernic RG35XX (2023 / OG)** running the **MiaUI / MinUI ecosystem**.

> **Experimental Release:** This is an **experimental kernel build**. Although it has undergone **dozens of hours of hardware testing**, use it at your own discretion — automatic backup and one-click restore of your previous kernel are built in.

> **Looking for everything in one download?** For a ready-to-flash SD card image or complete all-in-one package (kernel + system + all cores + shaders + overlays + Web Manager), see **[MiaUI-Extended-Extreme-RG35XX](https://github.com/v3n0m3n0/MiaUI-Extended-Extreme-RG35XX)**. For selective updates, pair this kernel with **[MiaUI-RG35XX-Unofficial-Update-Pack](https://github.com/v3n0m3n0/MiaUI-RG35XX-Unofficial-Update-Pack)** and **[RG35XX-Libretro-Cores-Updater](https://github.com/v3n0m3n0/RG35XX-Libretro-Cores-Updater)**.

---

## Included Payload (`v2.1.0` — Linux `3.10.37` Extreme)

| Component | Target Path | Size / Count | MD5 |
| :--- | :--- | ---: | :--- |
| **`uImage-rg35xx-extreme`** | `p1:/uImage` | `2,753,040 B` | `a42206a12e2b6bdfb90942362928940a` |
| **USB, Wi-Fi & system `.ko` modules** | `/lib/modules/3.10.37/` | **`38` modules** (`31` USB + `5` Wi-Fi + `loop.ko`, `tun.ko`) | Verified in `manifest.json` |

`uImage-rg35xx-extreme` SHA-256: `2ab992b8d48b35a8b35e8deaa6906511204720eb22d0fa7c3f5040e1989ff2e3`

### What's New in `v2.1.0`
- **Fixed Black Screen When Switching USB Modes:** Switching between **Wi-Fi**, **USB Host (OTG)**, and **Charge Only** no longer causes a black screen or forces a hardware reset.
- **Important Tip:** If you use a USB Wi-Fi dongle, also install **[MiaUI-RG35XX-Unofficial-Update-Pack `v4.1.0`](https://github.com/v3n0m3n0/MiaUI-RG35XX-Unofficial-Update-Pack/releases/latest)** so your Wi-Fi connection stays stable without dropping out.

### Previously in `v2.0.0`
- **Leaner Extreme Kernel Config:** Updated [`config/rg35xx-extreme.config`](config/rg35xx-extreme.config) and added reproducible [`config/extreme.fragment`](config/extreme.fragment) + [`tools/build_kernel.sh`](tools/build_kernel.sh) (smaller `uImage`: `2,949,576 B → 2,752,392 B`).
- **Expanded USB & System Modules (`30 → 38` `.ko`):** Now includes `scsi_mod.ko`, `sd_mod.ko`, `usb-storage.ko`, `cdc_ncm.ko`, `loop.ko`, and `tun.ko` alongside `xpad`, HID gamepads, USB audio, USB Ethernet, and Wi-Fi (`8188etv`, `8723bu`).
- **Patch `0038` Refinement:** Cleaned up Cortex-A9 tuning and isolated `NANDPLL` GPU overclock (`400 / 480 MHz`).
- **Retained from `v1.1.0`:** Mono audio 2× speed fix (patch `0041`), null-safe HDMI mirroring (patch `0039`), silenced battery-gauge log spam (patch `0040`), `exFAT` SD2 support, `100 Hz` gamepad polling, opt-in ZRAM (`128 MB LZ4`), and Dirty COW / ZRAM TOCTOU fixes.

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
- **Source & Modifications:** Built from [`rg35xx-cfw/s500_kernel`](https://github.com/rg35xx-cfw/s500_kernel) (`81cc77b59250341b9abe90ed4188cde7b7aa1eeb`) with [`config/rg35xx-extreme.config`](config/rg35xx-extreme.config), [`config/extreme.fragment`](config/extreme.fragment), Extreme patches in [`patches/`](patches/) (`0036`, `0038`–`0042`), [`tools/build_kernel.sh`](tools/build_kernel.sh), and [`tools/build_kernel_rg35xx.ps1`](tools/build_kernel_rg35xx.ps1), modified on `2026-12-29` by `@v3n0m3n0` (GPLv2 §2(a)).
- **Written Offer (GPLv2 §3(b)):** Complete corresponding source is available for at least 3 years upon request via [GitHub Issues](https://github.com/v3n0m3n0/RG35XX-Extreme-Kernel-Updater/issues).
- **No Warranty (GPLv2 §§11–12):** Provided as-is, **WITHOUT ANY WARRANTY** of any kind.

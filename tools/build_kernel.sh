#!/bin/bash
# Unified, tracked RG35XX kernel builder (Standard and Extreme profiles).
# Runs inside the koriki-soh Docker image (or any Linux host with Linaro GCC 4.9.4 + python3).
#
# Usage:
#   build_kernel.sh [--profile standard|extreme] [--sync-config]
set -euo pipefail

PROFILE="extreme"
SYNC_CONFIG=0
while [ $# -gt 0 ]; do
    case "$1" in
        --profile)
            PROFILE="${2:-}"
            shift 2
            ;;
        --sync-config)
            SYNC_CONFIG=1
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [--profile standard|extreme] [--sync-config]"
            exit 0
            ;;
        *)
            echo "ERROR: unknown argument: $1" >&2
            exit 2
            ;;
    esac
done

case "$PROFILE" in
    standard|extreme) ;;
    *)
        echo "ERROR: unsupported --profile '$PROFILE' (use standard or extreme)" >&2
        exit 2
        ;;
esac

HERE="$(cd "$(dirname "$0")" && pwd)"
KERNEL_DIR="$(cd "$HERE/.." && pwd)"
WORKSPACE="${WORKSPACE:-$(cd "$KERNEL_DIR/../.." && pwd)}"
CACHE="${CACHE:-$WORKSPACE/build/kmod_cache}"
WORK="${WORK:-/tmp/kbuild_work_${PROFILE}}"
COMMIT="81cc77b59250341b9abe90ed4188cde7b7aa1eeb"
SRC="$WORK/s500_kernel-$COMMIT"
OUT="$WORK/out"
TC_NAME="gcc-linaro-4.9.4-2017.01-x86_64_arm-linux-gnueabihf"
TC_DIR="$WORK/$TC_NAME"
TARGET_HZ=100

BASE_CONFIG="$KERNEL_DIR/config/rg35xx.config"
EXTREME_FRAGMENT="$KERNEL_DIR/config/extreme.fragment"
if [ "$PROFILE" = "extreme" ]; then
    CONFIG_OUT="$KERNEL_DIR/config/rg35xx-extreme.config"
    DEST="$WORKSPACE/build/modules-extreme/3.10.37"
    UIMAGE="$KERNEL_DIR/uImage-rg35xx-extreme"
else
    CONFIG_OUT="$BASE_CONFIG"
    DEST="$WORKSPACE/build/modules/3.10.37"
    UIMAGE="$KERNEL_DIR/uImage-rg35xx"
fi

TARBALL="$CACHE/s500_kernel-$COMMIT.tar.gz"
TC_TARBALL="$CACHE/$TC_NAME.tar.xz"
[ -f "$TC_TARBALL" ] || TC_TARBALL="$WORKSPACE/$TC_NAME.tar.xz"
[ -f "$TARBALL" ] || { echo "ERROR: missing source tarball $TARBALL" >&2; exit 1; }
[ -f "$TC_TARBALL" ] || { echo "ERROR: missing toolchain tarball $TC_TARBALL" >&2; exit 1; }
[ -f "$BASE_CONFIG" ] || { echo "ERROR: missing base config $BASE_CONFIG" >&2; exit 1; }
if [ "$PROFILE" = "extreme" ] && [ ! -f "$EXTREME_FRAGMENT" ]; then
    echo "ERROR: missing fragment $EXTREME_FRAGMENT" >&2
    exit 1
fi

rm -rf "$WORK"
mkdir -p "$WORK/patches" "$OUT" "$DEST"

echo "=== [1/6] Extracting toolchain $TC_NAME ==="
python3 -c "import tarfile, sys; tarfile.open(sys.argv[1], 'r:xz').extractall(sys.argv[2])" "$TC_TARBALL" "$WORK"

echo "=== [2/6] Extracting s500_kernel and applying working-tree patches ==="
tar xzf "$TARBALL" -C "$WORK"
git -C "$SRC" init -q
git -C "$SRC" add -A
git -C "$SRC" -c user.name=kernel-rg35xx -c user.email=build@localhost commit -q -m "pristine"

PATCH_COUNT=0
for p in "$KERNEL_DIR"/patches/*.patch; do
    [ -f "$p" ] || continue
    # On Windows checkouts with core.autocrlf=true, pure-LF patches get CRLF on every line
    # (including the "From ..." header), while mixed-CRLF vendor patches (0002/0004/0006/0007/0014)
    # keep LF on line 1 and preserve intentional \r\n inside vendor hunks.
    if head -n 1 "$p" | grep -q $'\r$'; then
        tr -d '\r' < "$p" > "$WORK/patches/$(basename "$p")"
    else
        cp "$p" "$WORK/patches/$(basename "$p")"
    fi
    PATCH_COUNT=$((PATCH_COUNT + 1))
done
[ "$PATCH_COUNT" -gt 0 ] || { echo "ERROR: no patches found in $KERNEL_DIR/patches" >&2; exit 1; }
echo "Applying $PATCH_COUNT working-tree patches with --keep-cr..."
git -C "$SRC" -c user.name=kernel-rg35xx -c user.email=build@localhost am -q --keep-cr "$WORK"/patches/*.patch

echo "=== [3/6] Merging Kconfig ($PROFILE) and running olddefconfig ==="
if [ "$PROFILE" = "extreme" ]; then
    python3 - "$BASE_CONFIG" "$EXTREME_FRAGMENT" "$OUT/.config" <<'PY'
import re, sys
from pathlib import Path

base_path, frag_path, out_path = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
key_re = re.compile(r'^(?:#\s*)?(CONFIG_[A-Za-z0-9_]+)(?:=| is not set$)')

overrides = {}
order = []
for raw in frag_path.read_text(encoding="utf-8").splitlines():
    line = raw.rstrip("\r\n")
    m = key_re.match(line)
    if not m:
        continue
    key = m.group(1)
    if key not in overrides:
        order.append(key)
    overrides[key] = line

out_lines = []
seen = set()
for raw in base_path.read_text(encoding="utf-8").splitlines():
    line = raw.rstrip("\r\n")
    m = key_re.match(line)
    if m and m.group(1) in overrides:
        key = m.group(1)
        if key not in seen:
            out_lines.append(overrides[key])
            seen.add(key)
        continue
    out_lines.append(line)

extras = [overrides[k] for k in order if k not in seen]
if extras:
    out_lines.append("")
    out_lines.append("# Extreme fragment additions")
    out_lines.extend(extras)

out_path.write_text("\n".join(out_lines) + "\n", encoding="utf-8", newline="\n")
print(f"Merged {len(overrides)} fragment overrides ({len(extras)} appended) -> {out_path}")
PY
else
    tr -d '\r' < "$BASE_CONFIG" > "$OUT/.config"
fi

cd "$SRC"
X="ARCH=arm CROSS_COMPILE=$TC_DIR/bin/arm-linux-gnueabihf- O=$OUT HOSTCFLAGS=-fcommon"
make $X olddefconfig

if [ "$SYNC_CONFIG" -eq 1 ]; then
    tr -d '\r' < "$OUT/.config" > "$CONFIG_OUT"
    diff -u "$CONFIG_OUT" "$OUT/.config"
    echo "Synced normalized config -> $CONFIG_OUT"
fi

echo "=== [4/6] Verifying olddefconfig invariants ($PROFILE) ==="
REQ_SYMS="CONFIG_SWAP=y CONFIG_ZSMALLOC=y CONFIG_ZRAM=y CONFIG_ZRAM_LZ4=y CONFIG_LZO_COMPRESS=y CONFIG_LZO_DECOMPRESS=y CONFIG_LZ4_COMPRESS=y CONFIG_LZ4_DECOMPRESS=y CONFIG_INPUT_JOYDEV=y CONFIG_EXFAT_FS=y CONFIG_ASHMEM=y CONFIG_CMA_SIZE_MBYTES=20 CONFIG_MAGIC_SYSRQ=y CONFIG_IMG_SGX_544_linux=y CONFIG_ARM_OWL_CPUFREQ=y CONFIG_OWL_THERMAL=y CONFIG_DEFAULT_NOOP=y CONFIG_CRYPTO_AES_ARM=y CONFIG_CRYPTO_SHA1_ARM=y CONFIG_KERNEL_GZIP=y CONFIG_HDMI=y CONFIG_VIDEO_OWL_HDMI=y CONFIG_SND_SOC_HDMI_OWL=y CONFIG_SND_UBUNTU=y CONFIG_PSTORE_RAM=y CONFIG_KALLSYMS=y CONFIG_HZ=$TARGET_HZ"
FORBID_ANY="CONFIG_DEBUG_INFO CONFIG_DEBUG_INFO_REDUCED CONFIG_DEBUG_LL CONFIG_EARLY_PRINTK CONFIG_DEBUG_BUGVERBOSE CONFIG_PM_DEBUG CONFIG_PM_SLEEP_DEBUG CONFIG_SLABINFO CONFIG_ZRAM_DEBUG CONFIG_PPP CONFIG_CPU_IDLE CONFIG_CGROUP_DEBUG CONFIG_HIGHMEM CONFIG_IOSCHED_CFQ CONFIG_KERNEL_LZO"
FORBID_BUILTIN=""

if [ "$PROFILE" = "extreme" ]; then
    REQ_SYMS="$REQ_SYMS CONFIG_OWL_TUNE_CORTEX_A9=y CONFIG_OWL_GPU_EXTREME_OC=y CONFIG_JUMP_LABEL=y CONFIG_SCSI=m CONFIG_SCSI_MOD=m CONFIG_BLK_DEV_SD=m CONFIG_USB_STORAGE=m CONFIG_MII=m CONFIG_PHYLIB=m CONFIG_BLK_DEV_LOOP=m CONFIG_TUN=m CONFIG_USB_USBNET=m CONFIG_USB_RTL8150=m CONFIG_USB_RTL8152=m CONFIG_USB_NET_ASIX=m CONFIG_USB_NET_SR9700=m CONFIG_USB_NET_SR9800=m CONFIG_USB_NET_AX88179_178A=m CONFIG_USB_NET_CDCETHER=m CONFIG_USB_NET_CDC_NCM=m CONFIG_USB_NET_CDC_SUBSET=m"
    FORBID_ANY="$FORBID_ANY CONFIG_DEBUG_FS CONFIG_ANDROID_LOW_MEMORY_KILLER CONFIG_MMC_BLOCK_BOUNCE CONFIG_BLK_DEV_RAM CONFIG_VIDEO_OWL_DSI CONFIG_VIDEO_OWL_CVBS CONFIG_XFRM CONFIG_L2TP CONFIG_ARM_THUMBEE CONFIG_SMP_ON_UP CONFIG_NETWORK_SECMARK CONFIG_CRYPTO_TWOFISH_COMMON CONFIG_XZ_DEC CONFIG_IOSCHED_DEADLINE CONFIG_SPI_BITBANG CONFIG_SPI_GPIO CONFIG_ETHERNET CONFIG_COREDUMP CONFIG_MSDOS_FS CONFIG_NETWORK_FILESYSTEMS CONFIG_INET_DIAG CONFIG_HW_RANDOM CONFIG_LEDS_TRIGGERS"
    FORBID_BUILTIN="CONFIG_SCSI CONFIG_SCSI_MOD CONFIG_BLK_DEV_SD CONFIG_USB_STORAGE CONFIG_MII CONFIG_PHYLIB CONFIG_BLK_DEV_LOOP CONFIG_TUN CONFIG_USB_USBNET"
else
    REQ_SYMS="$REQ_SYMS CONFIG_DEBUG_FS=y CONFIG_ANDROID_LOW_MEMORY_KILLER=y"
    FORBID_ANY="$FORBID_ANY CONFIG_OWL_TUNE_CORTEX_A9 CONFIG_OWL_GPU_EXTREME_OC"
fi

for sym in $REQ_SYMS 'CONFIG_DEFAULT_IOSCHED="noop"'; do
    grep -Fxq "$sym" "$OUT/.config" || { echo "ERROR: missing required $sym after olddefconfig" >&2; exit 1; }
done

for sym in $FORBID_ANY; do
    if grep -Eq "^${sym}=(y|m)$" "$OUT/.config"; then
        echo "ERROR: forbidden option enabled after olddefconfig: $(grep -E "^${sym}=" "$OUT/.config")" >&2
        exit 1
    fi
done

for sym in $FORBID_BUILTIN; do
    if grep -Fxq "${sym}=y" "$OUT/.config"; then
        echo "ERROR: option must be modular (=m), not built-in (=y): ${sym}=y" >&2
        exit 1
    fi
done

echo "=== [5/6] Building zImage and modules ==="
export KBUILD_BUILD_USER=koriki
export KBUILD_BUILD_HOST=rg35xx-miaui
make $X -j"$(nproc)" zImage modules

SIZE_BIN="$TC_DIR/bin/arm-linux-gnueabihf-size"
NM="$TC_DIR/bin/arm-linux-gnueabihf-nm"
STRIP="$TC_DIR/bin/arm-linux-gnueabihf-strip"

echo "vmlinux section sizes:"
"$SIZE_BIN" "$OUT/vmlinux"

echo "Verifying vmlinux symbols..."
"$NM" -n "$OUT/vmlinux" > "$WORK/vmlinux.nm"
for ksym in cpu0_set_target cpu_volt_req cpu0_table owl_cpu0_cpufreq_driver_init owl_tmu_read zram_init comp_algorithm_show lz4_compress lz4_decompress_unknownoutputsize acts_mmc_gpio_check_status gpu_runtime_show store_dvfs AES_encrypt sha1_block_data_order; do
    grep -Eq " [tTdDrRbB] ${ksym}(\.[a-z0-9_.]+)?$" "$WORK/vmlinux.nm" || { echo "ERROR: missing symbol $ksym in vmlinux" >&2; exit 1; }
done

if [ "$PROFILE" = "extreme" ]; then
    for fksym in l2tp_init spi_bitbang_start usb_stor_probe1 sd_probe scsi_add_host mii_link_ok twofish_setkey; do
        if grep -Eq " [tTdDrRbB] ${fksym}(\.[a-z0-9_.]+)?$" "$WORK/vmlinux.nm"; then
            echo "ERROR: unexpected built-in symbol $fksym in vmlinux" >&2
            exit 1
        fi
    done
fi

python3 "$KERNEL_DIR/tools/mkuimage.py" "$OUT/arch/arm/boot/zImage" "$UIMAGE"
echo "Built uImage: $UIMAGE ($(stat -c%s "$UIMAGE") bytes)"

echo "=== [6/6] Collecting modules, checking vermagic, and indexing dependencies ==="
UTS_RELEASE=$(sed -n 's/^#define UTS_RELEASE "\(.*\)"/\1/p' "$OUT/include/generated/utsrelease.h")
[ -n "$UTS_RELEASE" ] || { echo "ERROR: failed to read UTS_RELEASE" >&2; exit 1; }
EXPECTED_VM="vermagic=${UTS_RELEASE} SMP preempt mod_unload ARMv7 p2v8 "

install_ko() {
    local src_ko="$1"
    local dst_ko="$2"
    [ -f "$src_ko" ] || { echo "ERROR: missing expected kernel module $src_ko" >&2; exit 1; }
    cp "$src_ko" "$dst_ko"
    "$STRIP" --strip-debug "$dst_ko"
    local vm
    strings "$dst_ko" > "$WORK/ko.strings"
    vm=$(grep -m1 '^vermagic=' "$WORK/ko.strings" || true)
    if [ "$vm" != "$EXPECTED_VM" ]; then
        echo "ERROR: vermagic mismatch in $dst_ko: got '$vm', want '$EXPECTED_VM'" >&2
        exit 1
    fi
    echo "  OK: ${dst_ko#$DEST/} -> $vm"
}

rm -rf "$DEST"/*.ko "$DEST/usb" "$DEST/modules.dep" "$DEST/modules.alias"
mkdir -p "$DEST/usb"

FOUND=0
for sub in net/rfkill net/wireless net/mac80211 drivers/net/wireless/actions/rtl8188etv drivers/net/wireless/actions/rtl8723bu; do
    if [ -d "$OUT/$sub" ]; then
        while IFS= read -r ko; do
            base=$(basename "$ko")
            case "$base" in
                rfkill-actions_*.ko) continue ;;
            esac
            install_ko "$ko" "$DEST/$base"
            FOUND=$((FOUND + 1))
        done < <(find "$OUT/$sub" -name '*.ko' -type f | sort)
    fi
done
[ "$FOUND" -ge 4 ] || { echo "ERROR: expected at least 4 Wi-Fi .ko modules, found $FOUND" >&2; exit 1; }

USB_FOUND=0
for ko in \
    "$OUT/drivers/hid/hid.ko" \
    "$OUT/drivers/hid/usbhid/usbhid.ko" \
    "$OUT/drivers/hid/hid-generic.ko" \
    "$OUT/drivers/hid/hid-dr.ko" \
    "$OUT/drivers/hid/hid-gaff.ko" \
    "$OUT/drivers/hid/hid-logitech.ko" \
    "$OUT/drivers/hid/hid-microsoft.ko" \
    "$OUT/drivers/hid/hid-pl.ko" \
    "$OUT/drivers/hid/hid-sjoy.ko" \
    "$OUT/drivers/hid/hid-sony.ko" \
    "$OUT/drivers/input/joystick/xpad.ko" \
    "$OUT/sound/core/snd-hwdep.ko" \
    "$OUT/sound/core/snd-rawmidi.ko" \
    "$OUT/sound/usb/snd-usb-audio.ko" \
    "$OUT/sound/usb/snd-usbmidi-lib.ko"
do
    install_ko "$ko" "$DEST/usb/$(basename "$ko")"
    USB_FOUND=$((USB_FOUND + 1))
done

EXTRA_FOUND=0
if [ "$PROFILE" = "extreme" ]; then
    for ko in \
        "$OUT/drivers/scsi/scsi_mod.ko" \
        "$OUT/drivers/scsi/sd_mod.ko" \
        "$OUT/drivers/usb/storage/usb-storage.ko" \
        "$OUT/drivers/net/mii.ko" \
        "$OUT/drivers/net/phy/libphy.ko" \
        "$OUT/drivers/net/usb/usbnet.ko" \
        "$OUT/drivers/net/usb/asix.ko" \
        "$OUT/drivers/net/usb/ax88179_178a.ko" \
        "$OUT/drivers/net/usb/r8152.ko" \
        "$OUT/drivers/net/usb/rtl8150.ko" \
        "$OUT/drivers/net/usb/cdc_ether.ko" \
        "$OUT/drivers/net/usb/cdc_ncm.ko" \
        "$OUT/drivers/net/usb/cdc_subset.ko" \
        "$OUT/drivers/net/usb/sr9700.ko" \
        "$OUT/drivers/net/usb/sr9800.ko"
    do
        install_ko "$ko" "$DEST/usb/$(basename "$ko")"
        EXTRA_FOUND=$((EXTRA_FOUND + 1))
    done
    # Copy any additional USB net or OF MDIO helper modules built under drivers/net/usb or drivers/of
    for ko in "$OUT"/drivers/net/usb/*.ko "$OUT/drivers/of/of_mdio.ko"; do
        [ -f "$ko" ] || continue
        base=$(basename "$ko")
        [ -f "$DEST/usb/$base" ] && continue
        install_ko "$ko" "$DEST/usb/$base"
        EXTRA_FOUND=$((EXTRA_FOUND + 1))
    done
    for ko in "$OUT/drivers/block/loop.ko" "$OUT/drivers/net/tun.ko"; do
        install_ko "$ko" "$DEST/$(basename "$ko")"
        EXTRA_FOUND=$((EXTRA_FOUND + 1))
    done
fi

python3 - "$DEST" <<'PY'
import glob, os, sys

base = sys.argv[1]
mod_map, info = {}, {}
for p in sorted(glob.glob(os.path.join(base, "**", "*.ko"), recursive=True)):
    rel = os.path.relpath(p, base).replace("\\", "/")
    name = os.path.basename(p)[:-3].replace("-", "_")
    raw = open(p, "rb").read()
    deps, aliases = [], []
    for s in raw.split(b"\x00"):
        if s.startswith(b"depends="):
            d = s.decode("ascii", "ignore")[8:]
            if d:
                deps = [x.strip().replace("-", "_") for x in d.split(",") if x.strip()]
        elif s.startswith(b"alias="):
            aliases.append(s.decode("ascii", "ignore")[6:])
    mod_map[name] = rel
    info[name] = (rel, deps, aliases)

missing = []
for name, (rel, deps, _) in sorted(info.items()):
    for d in deps:
        if d not in mod_map:
            missing.append((rel, d))
if missing:
    for rel, d in missing:
        print(f"ERROR: unresolved module dependency: {rel} depends on missing '{d}'", file=sys.stderr)
    sys.exit(1)

def topo_deps(root):
    order, visited = [], set()
    def dfs(node):
        for dep in info.get(node, ("", [], []))[1]:
            if dep in mod_map and dep not in visited:
                visited.add(dep)
                dfs(dep)
                order.append(mod_map[dep])
    dfs(root)
    order.reverse()
    return order

with open(os.path.join(base, "modules.dep"), "w", newline="\n") as df:
    for n, (rel, _, _) in sorted(info.items()):
        c = " ".join(topo_deps(n))
        df.write((rel + ": " + c + "\n") if c else (rel + ":\n"))

with open(os.path.join(base, "modules.alias"), "w", newline="\n") as af:
    for n, (_, _, als) in sorted(info.items()):
        if n.startswith("wlan_"):
            continue
        for a in als:
            af.write("alias " + a + " " + n + "\n")

print(f"Generated topological modules.dep and modules.alias for {len(info)} modules.")
PY

grep -Eq "alias usb:v045Ep\*.*icFFisc5Dip01in\* xpad" "$DEST/modules.alias" || { echo "ERROR: missing Xbox 360 045e alias in modules.alias" >&2; exit 1; }
grep -Eq "alias usb:v045Ep\*.*icFFisc47ipD0in\* xpad" "$DEST/modules.alias" || { echo "ERROR: missing Xbox One 045e alias in modules.alias" >&2; exit 1; }
grep -Eq "alias usb:v2DC8p\*.* xpad" "$DEST/modules.alias" || { echo "ERROR: missing 8BitDo v2DC8 alias in modules.alias" >&2; exit 1; }

if [ "$PROFILE" = "extreme" ]; then
    grep -Eq "alias usb:.*ic08.* usb_storage" "$DEST/modules.alias" || { echo "ERROR: missing usb_storage ic08 alias" >&2; exit 1; }
    grep -Eq "alias scsi:t-0x00\*? sd_mod" "$DEST/modules.alias" || { echo "ERROR: missing sd_mod scsi:t-0x00 alias" >&2; exit 1; }
    grep -Fxq "usb/sd_mod.ko: usb/scsi_mod.ko" "$DEST/modules.dep" || { echo "ERROR: missing sd_mod -> scsi_mod dep" >&2; exit 1; }
    grep -Fxq "usb/usb-storage.ko: usb/scsi_mod.ko" "$DEST/modules.dep" || { echo "ERROR: missing usb-storage -> scsi_mod dep" >&2; exit 1; }
    grep -Eq "^usb/asix\.ko:.*usb/usbnet\.ko.*usb/mii\.ko" "$DEST/modules.dep" || { echo "ERROR: bad BusyBox dep order for asix.ko: $(grep '^usb/asix.ko:' "$DEST/modules.dep")" >&2; exit 1; }
    grep -Fxq "loop.ko:" "$DEST/modules.dep" || { echo "ERROR: missing loop.ko in modules.dep" >&2; exit 1; }
    grep -Fxq "tun.ko:" "$DEST/modules.dep" || { echo "ERROR: missing tun.ko in modules.dep" >&2; exit 1; }
fi

echo "OK: profile=$PROFILE uImage (HZ=$TARGET_HZ), $FOUND Wi-Fi, $USB_FOUND USB OTG, $EXTRA_FOUND extra .ko modules built and verified."

param(
    [ValidateSet("prod", "extreme")]
    [string]$Profile = "prod",
    [ValidateSet(100, 300)]
    [int]$Hz = 100
)
if ($Profile -eq "extreme" -and $Hz -ne 100) {
    throw "Profile 'extreme' supports only -Hz 100."
}
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$CacheDir = Join-Path $Root "build\kmod_cache"
if ($Profile -eq "extreme") {
    $OutModDir = Join-Path $Root "build\modules-extreme\3.10.37"
    $OutUImage = Join-Path $Root "src\kernel-rg35xx\uImage-rg35xx-extreme"
    $destContainer = "/root/workspace/build/modules-extreme/3.10.37"
    $uimageContainer = "/root/workspace/src/kernel-rg35xx/uImage-rg35xx-extreme"
    $configContainer = "/root/workspace/src/kernel-rg35xx/config/rg35xx-extreme.config"
    $scriptTag = "extreme"
} else {
    $OutModDir = if ($Hz -eq 300) { Join-Path $Root "build\modules-hz300\3.10.37" } else { Join-Path $Root "build\modules\3.10.37" }
    $OutUImage = if ($Hz -eq 300) { Join-Path $Root "src\kernel-rg35xx\uImage-rg35xx-hz300" } else { Join-Path $Root "src\kernel-rg35xx\uImage-rg35xx" }
    $destContainer = if ($Hz -eq 300) { "/root/workspace/build/modules-hz300/3.10.37" } else { "/root/workspace/build/modules/3.10.37" }
    $uimageContainer = if ($Hz -eq 300) { "/root/workspace/src/kernel-rg35xx/uImage-rg35xx-hz300" } else { "/root/workspace/src/kernel-rg35xx/uImage-rg35xx" }
    $configContainer = "/root/workspace/src/kernel-rg35xx/config/rg35xx.config"
    $scriptTag = "hz${Hz}"
}
New-Item -ItemType Directory -Force -Path $CacheDir, $OutModDir | Out-Null

$Commit = "81cc77b59250341b9abe90ed4188cde7b7aa1eeb"
$KernelTar = Join-Path $CacheDir "s500_kernel-$Commit.tar.gz"
$TcName = "gcc-linaro-4.9.4-2017.01-x86_64_arm-linux-gnueabihf"
$TcTar = Join-Path $CacheDir "$TcName.tar.xz"

if (-not (Test-Path $KernelTar) -or (Get-Item $KernelTar).Length -lt 1000000) {
    Write-Host "=== Downloading s500_kernel @$($Commit.Substring(0,10)) ==="
    Remove-Item -Force -ErrorAction SilentlyContinue $KernelTar
    curl.exe -fL --retry 3 -o $KernelTar "https://github.com/rg35xx-cfw/s500_kernel/archive/$Commit.tar.gz"
    if ($LASTEXITCODE -ne 0) { throw "Failed to download s500_kernel" }
}
if (-not (Test-Path $TcTar) -or (Get-Item $TcTar).Length -lt 10000000) {
    Write-Host "=== Downloading $TcName ==="
    Remove-Item -Force -ErrorAction SilentlyContinue $TcTar
    curl.exe -fL --retry 3 -o $TcTar "https://armbian.hosthatch.com/dl/_toolchain/$TcName.tar.xz"
    if ($LASTEXITCODE -ne 0) { throw "Failed to download Linaro toolchain" }
}

Write-Host "=== Building RG35XX 3.10.37 ($Profile, HZ=$Hz) uImage + .ko modules in Docker ==="
$hzFlag = if ($Hz -eq 300) { "y" } else { "n" }
$bashScript = @'
set -euo pipefail
CACHE=/root/workspace/build/kmod_cache
WORK=/tmp/kbuild_work
SRC=$WORK/s500_kernel-81cc77b59250341b9abe90ed4188cde7b7aa1eeb
OUT=$WORK/out
TC_NAME=gcc-linaro-4.9.4-2017.01-x86_64_arm-linux-gnueabihf
TC_DIR=$WORK/$TC_NAME
DEST=__DEST__
UIMAGE=__UIMAGE__
CONFIG_SRC=__CONFIG_SRC__
PROFILE=__PROFILE__
TARGET_HZ=__TARGET_HZ__
ENABLE_HZ_300=__ENABLE_HZ_300__

rm -rf "$WORK"
mkdir -p "$WORK" "$OUT" "$DEST"

echo "Extracting $TC_NAME in container tmpfs/ext4..."
python3 -c "import tarfile; tarfile.open('$CACHE/$TC_NAME.tar.xz', 'r:xz').extractall('$WORK')"

echo "Extracting s500_kernel and applying RG35XX patches..."
tar xzf "$CACHE/s500_kernel-81cc77b59250341b9abe90ed4188cde7b7aa1eeb.tar.gz" -C "$WORK"
git -C "$SRC" init -q
git -C "$SRC" add -A
git -C "$SRC" -c user.name=kernel-rg35xx -c user.email=build@localhost commit -q -m "pristine"
git config --global --add safe.directory /root/workspace
git -C /root/workspace archive HEAD src/kernel-rg35xx/patches | tar -x -C "$WORK"
for p in /root/workspace/src/kernel-rg35xx/patches/*.patch; do
    base=$(basename "$p")
    if [ ! -e "$WORK/src/kernel-rg35xx/patches/$base" ] || ! cmp -s "$p" "$WORK/src/kernel-rg35xx/patches/$base"; then
        if head -n 1 "$p" | grep -q $'\r$'; then
            tr -d '\r' < "$p" > "$WORK/src/kernel-rg35xx/patches/$base"
        else
            cp "$p" "$WORK/src/kernel-rg35xx/patches/$base"
        fi
    fi
done
git -C "$SRC" -c user.name=kernel-rg35xx -c user.email=build@localhost am -q --keep-cr "$WORK"/src/kernel-rg35xx/patches/*.patch

cp "$CONFIG_SRC" "$OUT/.config"
if [ "$ENABLE_HZ_300" = "y" ]; then
    sed -i 's/^CONFIG_OWL_HZ_300=.*/# CONFIG_OWL_HZ_300 is not set/' "$OUT/.config"
    echo "CONFIG_OWL_HZ_300=y" >> "$OUT/.config"
fi

cd "$SRC"
X="ARCH=arm CROSS_COMPILE=$TC_DIR/bin/arm-linux-gnueabihf- O=$OUT HOSTCFLAGS=-fcommon"
make $X olddefconfig

echo "Verifying olddefconfig invariants ($PROFILE)..."
REQ_SYMS="CONFIG_SWAP=y CONFIG_ZSMALLOC=y CONFIG_ZRAM=y CONFIG_ZRAM_LZ4=y CONFIG_LZO_COMPRESS=y CONFIG_LZO_DECOMPRESS=y CONFIG_LZ4_COMPRESS=y CONFIG_LZ4_DECOMPRESS=y CONFIG_INPUT_JOYDEV=y CONFIG_EXFAT_FS=y CONFIG_ASHMEM=y CONFIG_CMA_SIZE_MBYTES=20 CONFIG_MAGIC_SYSRQ=y CONFIG_IMG_SGX_544_linux=y CONFIG_ARM_OWL_CPUFREQ=y CONFIG_OWL_THERMAL=y CONFIG_DEFAULT_NOOP=y CONFIG_CRYPTO_AES_ARM=y CONFIG_CRYPTO_SHA1_ARM=y CONFIG_KERNEL_GZIP=y CONFIG_HDMI=y CONFIG_VIDEO_OWL_HDMI=y CONFIG_SND_SOC_HDMI_OWL=y CONFIG_SND_UBUNTU=y CONFIG_PSTORE_RAM=y CONFIG_KALLSYMS=y CONFIG_HZ=$TARGET_HZ"
FORBID_SYMS="CONFIG_DEBUG_INFO=y CONFIG_DEBUG_INFO_REDUCED=y CONFIG_DEBUG_LL=y CONFIG_EARLY_PRINTK=y CONFIG_DEBUG_BUGVERBOSE=y CONFIG_PM_DEBUG=y CONFIG_PM_SLEEP_DEBUG=y CONFIG_SLABINFO=y CONFIG_ZRAM_DEBUG=y CONFIG_PPP=y CONFIG_CPU_IDLE=y CONFIG_CGROUP_DEBUG=y CONFIG_HIGHMEM=y CONFIG_IOSCHED_CFQ=y CONFIG_KERNEL_LZO=y"
if [ "$PROFILE" = "extreme" ]; then
    REQ_SYMS="$REQ_SYMS CONFIG_OWL_TUNE_CORTEX_A9=y CONFIG_OWL_GPU_EXTREME_OC=y"
    FORBID_SYMS="$FORBID_SYMS CONFIG_DEBUG_FS=y CONFIG_ANDROID_LOW_MEMORY_KILLER=y CONFIG_MMC_BLOCK_BOUNCE=y CONFIG_BLK_DEV_RAM=y CONFIG_VIDEO_OWL_DSI=y CONFIG_VIDEO_OWL_CVBS=y"
else
    REQ_SYMS="$REQ_SYMS CONFIG_DEBUG_FS=y"
    FORBID_SYMS="$FORBID_SYMS CONFIG_OWL_TUNE_CORTEX_A9=y CONFIG_OWL_GPU_EXTREME_OC=y"
fi

for sym in $REQ_SYMS 'CONFIG_DEFAULT_IOSCHED="noop"'; do
    grep -Fxq "$sym" "$OUT/.config" || { echo "ERROR: missing required $sym after olddefconfig" >&2; exit 1; }
done

for sym in $FORBID_SYMS; do
    if grep -Fxq "$sym" "$OUT/.config"; then
        echo "ERROR: unexpected enabled option $sym after olddefconfig" >&2
        exit 1
    fi
done

export KBUILD_BUILD_USER=koriki
export KBUILD_BUILD_HOST=rg35xx-miaui
make $X -j$(nproc) zImage modules

echo "Verifying built vmlinux symbols..."
NM="$TC_DIR/bin/arm-linux-gnueabihf-nm"
for ksym in cpu0_set_target cpu_volt_req cpu0_table owl_cpu0_cpufreq_driver_init owl_tmu_read zram_init comp_algorithm_show lz4_compress lz4_decompress_unknownoutputsize acts_mmc_gpio_check_status gpu_runtime_show store_dvfs AES_encrypt sha1_block_data_order; do
    "$NM" -n "$OUT/vmlinux" | grep -E " [tTdDrRbB] ${ksym}(\.[a-z0-9_.]+)?$" || { echo "ERROR: missing symbol $ksym in vmlinux" >&2; exit 1; }
done

python3 /root/workspace/src/kernel-rg35xx/tools/mkuimage.py "$OUT/arch/arm/boot/zImage" "$UIMAGE"

rm -rf "$DEST"/*.ko "$DEST/usb"
mkdir -p "$DEST/usb"
FOUND=0
for sub in net/rfkill net/wireless net/mac80211 drivers/net/wireless/actions/rtl8188etv drivers/net/wireless/actions/rtl8723bu; do
    if [ -d "$OUT/$sub" ]; then
        for ko in $(find "$OUT/$sub" -name '*.ko' -type f); do
            base=$(basename "$ko")
            case "$base" in
                rfkill-actions_*.ko) continue ;;
            esac
            cp "$ko" "$DEST/$base"
            "$TC_DIR/bin/arm-linux-gnueabihf-strip" --strip-debug "$DEST/$base"
            vm=$(strings "$DEST/$base" | grep '^vermagic=' | head -n 1 || true)
            echo "Built: $base -> $vm"
            case "$vm" in
                "vermagic=3.10.37 SMP preempt mod_unload ARMv7 p2v8"*) ;;
                *) echo "ERROR: unexpected vermagic in $base: $vm" >&2; exit 1 ;;
            esac
            FOUND=$((FOUND + 1))
        done
    fi
done

if [ "$FOUND" -lt 4 ]; then
    echo "ERROR: expected at least 4 Wi-Fi .ko modules, found $FOUND" >&2
    exit 1
fi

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
    [ -f "$ko" ] || { echo "ERROR: missing expected USB OTG module $ko" >&2; exit 1; }
    base=$(basename "$ko")
    cp "$ko" "$DEST/usb/$base"
    "$TC_DIR/bin/arm-linux-gnueabihf-strip" --strip-debug "$DEST/usb/$base"
    vm=$(strings "$DEST/usb/$base" | grep '^vermagic=' | head -n 1 || true)
    echo "Built USB: usb/$base -> $vm"
    case "$vm" in
        "vermagic=3.10.37 SMP preempt mod_unload ARMv7 p2v8"*) ;;
        *) echo "ERROR: unexpected vermagic in usb/$base: $vm" >&2; exit 1 ;;
    esac
    USB_FOUND=$((USB_FOUND + 1))
done
NET_FOUND=0
if [ "$PROFILE" = "extreme" ]; then
    for ko in "$OUT"/drivers/net/usb/*.ko "$OUT/drivers/net/mii.ko" "$OUT/drivers/net/phy/libphy.ko"; do
        [ -f "$ko" ] || continue
        base=$(basename "$ko")
        cp "$ko" "$DEST/usb/$base"
        "$TC_DIR/bin/arm-linux-gnueabihf-strip" --strip-debug "$DEST/usb/$base"
        vm=$(strings "$DEST/usb/$base" | grep '^vermagic=' | head -n 1 || true)
        echo "Built NET: usb/$base -> $vm"
        case "$vm" in
            "vermagic=3.10.37 SMP preempt mod_unload ARMv7 p2v8"*) ;;
            *) echo "ERROR: unexpected vermagic in usb/$base: $vm" >&2; exit 1 ;;
        esac
        NET_FOUND=$((NET_FOUND + 1))
    done
    echo "Copied $NET_FOUND USB Ethernet / PHY .ko modules."
fi
python3 - <<'PY' "$DEST"
import glob, os, sys
base = sys.argv[1]
mod_map, info = {}, {}
for p in sorted(glob.glob(base + "/**/*.ko", recursive=True)):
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
def closure(n, seen):
    out = []
    for d in info.get(n, ("", [], []))[1]:
        if d not in seen and d in mod_map:
            seen.add(d)
            out.append(mod_map[d])
            out.extend(closure(d, seen))
    return out
with open(os.path.join(base, "modules.dep"), "w", newline="\n") as df:
    for n, (rel, _, _) in sorted(info.items()):
        c = " ".join(closure(n, set()))
        df.write((rel + ": " + c + "\n") if c else (rel + ":\n"))
with open(os.path.join(base, "modules.alias"), "w", newline="\n") as af:
    for n, (_, _, als) in sorted(info.items()):
        if n.startswith("wlan_"):
            continue
        for a in als:
            af.write("alias " + a + " " + n + "\n")
print(f"Generated modules.dep and modules.alias for {len(info)} modules.")
PY
grep -Eq "alias usb:v045Ep\*.*icFFisc5Dip01in\* xpad" "$DEST/modules.alias" || { echo "ERROR: missing Xbox 360 045e alias in modules.alias" >&2; exit 1; }
grep -Eq "alias usb:v045Ep\*.*icFFisc47ipD0in\* xpad" "$DEST/modules.alias" || { echo "ERROR: missing Xbox One 045e alias in modules.alias" >&2; exit 1; }
grep -Eq "alias usb:v2DC8p\*.* xpad" "$DEST/modules.alias" || { echo "ERROR: missing 8BitDo v2DC8 alias in modules.alias" >&2; exit 1; }
echo "OK: uImage (HZ=$TARGET_HZ), $FOUND Wi-Fi .ko, and $USB_FOUND USB OTG .ko modules built cleanly."
'@
$bashScript = $bashScript.Replace("__DEST__", $destContainer).Replace("__UIMAGE__", $uimageContainer).Replace("__CONFIG_SRC__", $configContainer).Replace("__PROFILE__", $Profile).Replace("__TARGET_HZ__", "$Hz").Replace("__ENABLE_HZ_300__", $hzFlag)
$bashFile = Join-Path $CacheDir "build_kernel_rg35xx_${scriptTag}.sh"
[System.IO.File]::WriteAllText($bashFile, ($bashScript -replace "`r`n", "`n"), (New-Object System.Text.UTF8Encoding $false))

docker run --rm -v "${Root}:/root/workspace" rg35xx-toolchain:latest bash "/root/workspace/build/kmod_cache/build_kernel_rg35xx_${scriptTag}.sh"
if ($LASTEXITCODE -ne 0) { throw "Kernel + modules build failed" }

Write-Host "=== Built Kernel ($Profile) & Modules ==="
Get-Item $OutUImage | Select-Object FullName, Length | Format-Table -AutoSize
$prodUImage = Join-Path $Root "src\kernel-rg35xx\uImage-rg35xx"
if ($Profile -eq "extreme" -and (Test-Path $prodUImage)) {
    $pLen = (Get-Item $prodUImage).Length
    $eLen = (Get-Item $OutUImage).Length
    Write-Host "Size comparison: prod=$pLen B, extreme=$eLen B (delta=$($eLen - $pLen) B)"
}
Get-ChildItem -Path $OutModDir -Filter "*.ko" | Select-Object Name, Length | Format-Table -AutoSize

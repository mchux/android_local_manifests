# android_local_manifests

Local `repo` manifests and Android 17 (AOSP 17 / `lineage-24.0`) porting patches
for two Qualcomm devices that are not fully supported by stock upstream trees:

| Device | Codename | SoC | Base |
| --- | --- | --- | --- |
| Realme GT7 Pro | `pista` (RMX5010) | Snapdragon 8 Elite (`sm8750`) | Evolution-X `cnb` |
| Xiaomi Mi 8 Pro / UD | `equuleus` | Snapdragon 845 (`sdm845`) | Evolution-X `cnb` |

This repository holds three things:

1. **`pista.xml` / `equuleus.xml`** - local manifests that point the patched
   repositories at forks instead of the untouched upstreams.
2. **`patches/`** - patches for the shared platform repositories that cannot be
   carried by a single device tree (`frameworks/av`, `system/media`,
   `hardware/lineage/compat`, `frameworks/base`, `packages/services/OmniJaws`, `vendor/lineage`).
3. **`apply-patches.sh`** - idempotent patch applier for those platform repos.

Nothing here is device-private: no vendor blobs, signing keys, network
credentials, or machine-specific paths are stored in this repository.

## Repository layout

```
.
├── apply-patches.sh
├── equuleus.xml
├── pista.xml
├── README.md
├── snapshots/pista-20261227.xml
└── patches
    ├── common
    │   ├── 0001-frameworks_base-phantom-process-fix.patch
    │   ├── 0001-omnijaws-missing-strings.patch
    │   └── 0001-vendor_lineage-disable-system-triggered-profiling.patch
    └── equuleus
        ├── 0001-frameworks_av-audiotrack-shim.patch
        ├── 0001-hardware_lineage_compat-libwfdservice-shim.patch
        └── 0001-system_media-audio_route-legacy-ctl-values.patch
```

`patches/equuleus/` is applied for the sdm845 target only; `patches/common/`
is applied for both devices.

## Patched forks

All branches below are pushed to `github.com/mchux` and are what the manifests
reference. Everything else still resolves to the original upstream.

### pista

| Path | Repository | Branch |
| --- | --- | --- |
| `device/realme/pista` | `mchux/android_device_realme_pista` | `lineage-24.0` |
| `kernel/oneplus/sm8750` | `mchux/android_kernel_oneplus_sm8750` | `lineage-24.0` |

### equuleus

| Path | Repository | Branch |
| --- | --- | --- |
| `device/xiaomi/equuleus` | `mchux/android_device_xiaomi_equuleus` | `lineage-23.2` |
| `device/xiaomi/sdm845-common` | `mchux/device_xiaomi_sdm845-common` | `cnb` |
| `kernel/xiaomi/sdm845` | `mchux/android_kernel_xiaomi_sdm845` | `seventeen` |
| `hardware/xiaomi` | `mchux/android_hardware_xiaomi` | `lineage-24.0` |
| `device/qcom/sepolicy_vndr/legacy-um` | `mchux/android_device_qcom_sepolicy_vndr` | `lineage-24.0-legacy-um` |
| `vendor/xiaomi/sdm845-common` | `mchux/vendor_xiaomi_sdm845-common` | `cnb` |

## Evolution X 17 / 12.5 snapshot for pista

Tag `pista-20261227` records the sources for the 27 December 2026 build.
The full manifest pins 1,275 projects, including the companion equuleus
projects that shared this checkout. The SM8750 kernel includes SukiSU Nova,
SUSFS, BBR and IP sets. IPv6 NAT stays disabled for VINTF compatibility.
The device tree includes the FusionLight setting and the charging overlay.

### Use the pinned sources

Start in an empty Android source directory. The full manifest already
includes both devices. Leave `.repo/local_manifests` empty for this workflow.

```bash
repo init -u https://github.com/mchux/android_local_manifests.git \
  -b refs/tags/pista-20261227 -m snapshots/pista-20261227.xml --git-lfs
repo sync -c -j8 --no-clone-bundle
.repo/manifests/apply-patches.sh --target all --tree "$PWD"
source build/envsetup.sh
lunch lineage_pista-userdebug
mka evolution -j24
```

The build used the shared checkout with all six patches. Set the job count
to suit available memory. Signing keys and host-specific Soong memory
settings stay local. A rebuild with other keys will have a different digest.
The original signed OTA passed the signature and payload checks. Device
boot and runtime behaviour remain unverified.

### Track upstream branches

For a fresh rolling checkout, choose `pista` or `equuleus`. Set `archive` to
the path of a separate clone of this repository.

```bash
archive=/path/to/android_local_manifests
device=pista
repo init -u https://github.com/Evolution-X/manifest -b cnb --git-lfs
mkdir -p .repo/local_manifests
cp "$archive/$device.xml" .repo/local_manifests/
repo sync -c -j8 --no-clone-bundle
"$archive/apply-patches.sh" --target "$device" --tree "$PWD" --dry-run
"$archive/apply-patches.sh" --target "$device" --tree "$PWD"
```

The two overlays can also be combined. In that case use `--target all`.
The equuleus overlay replaces the upstream legacy-um policy project at
the same path. Check patch compatibility after each upstream sync.

## Change summary

### pista - `device/realme/pista`

- Overlay `config_currentInfoDivider = 1` for `OPlusSystemUIResTarget` so the
  SystemUI charging UI reports current in mA instead of the mis-scaled value.

### equuleus - device trees

- `device/xiaomi/equuleus`
  - `fstab.qcom`: drop `fileencryption=ice` from `/data` (FBE is driven by
    `vold` on A17) and mount the `logdump` partition as `/metadata` with
    `first_stage_mount`.
  - `lineage_equuleus.mk`: enable `TARGET_USES_PICO_GAPPS`.
- `device/xiaomi/sdm845-common`
  - `manifest.xml`: bump device `target-level` to 6.
  - `BoardConfigCommon.mk`: stop pulling in
    `vendor/lineage/config/device_framework_matrix.xml`.
  - `sdm845.mk`: relax `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS`, enable
    the `libui` `legacy_gralloc` and `libaudioroute` `legacy_ctl_values` soong
    configs, add the QTI Bluetooth/btconfigstore vendor packages, drop
    `disable_configstore` and `XiaomiDolby`, and add the
    `hardware/google/pixel/power-libperfmgr` namespace.
  - `extract-files.py`: `libwfdservice.so` now replaces
    `android.media.audio.common.types-V2-cpp.so` with `-V5-cpp`.
  - `vendor.prop`: LMKD PSI strategy plus blur-disabled defaults.
  - `parts`: doze help strings.
- `vendor/xiaomi/sdm845-common`
  - Add the QTI Bluetooth 1.0 service binary, its init `rc`, the
    bluetooth/sar/btconfigstore/fm impl libraries, `libbtnv.so` and the
    matching `vendor.qti.hardware.*` libraries; copy them into
    `$(TARGET_COPY_OUT_VENDOR)` from the vendor makefile.
  - Rebuild `libwfdservice.so` against the V5 audio common types and update
    `Android.bp` accordingly.
- `kernel/xiaomi/sdm845`
  - `Makefile`: permit `CLANG_TRIPLE` without `CROSS_COMPILE` and silence the
    newer clang diagnostics (`default-const-init-unsafe`,
    `implicit-enum-enum-cast`, `enum-conversion`).
  - `arch/arm64/Makefile`, `arch/arm64/kernel/vdso32/Makefile`: LLVM-only
    vdso32 path using `lld`.
  - `mi845_defconfig`: disable `IKHEADERS`.
  - `msm-poweroff.c`: remove the forced recovery restart reason.
  - SELinux: accept `AVTAB_XPERMS_NLMSG` avtab entries, replace the `BUG()` in
    `services_compute_xperms_decision` with a return, and stop forcing the
    enforce value in `sel_write_enforce`.
- `hardware/xiaomi`
  - Declare optional `android.hardware.contexthub@1.0` and
    `vendor.dolby.hardware.dms@2.0` HALs in the framework compatibility matrix.
- `device/qcom/sepolicy_vndr/legacy-um`
  - Route `sdm845`/`sdm710` to the `legacy` policy directories (including the
    legacy debugfs/test rules) while keeping the modern directories for other
    platforms, and drop the `netdomain` `icmp_socket` rule that trips the A17
    `neverallow` set.

### platform patches

- `frameworks/av`: 32-bit `AudioSystem::getParameters/setParameters` symbol
  shims in `AudioTrack.cpp` so legacy 32-bit audio blobs resolve against the
  A17 `libaudioclient`.
- `system/media`: `legacy_ctl_values` soong config for `audio_route` plus
  mixer-control value handling for legacy HALs.
- `hardware/lineage/compat`: resolve
  `AudioSystem::setDeviceConnectionState` at runtime via `dlsym` instead of
  linking against the removed symbol.
- `frameworks/base`: keep the `PhantomProcessList` comparator consistent
  when both parent records disappear. The upstream dialog blur refactor
  supersedes the previous local change.
- `packages/services/OmniJaws`: restore the missing icon theme and picker strings.
- `vendor/lineage`: ship an `android.os.profiling` aconfig flag value
  (`system_triggered_profiling_new` = `DISABLED`) so Lineage does not inherit
  AOSP's default system-triggered profiling behaviour.

## Patch checks

All six patches were replayed against the clean base files. The eight
resulting files matched the build checkout byte for byte. A second pass
skipped all six patches. This check covers patch application only.

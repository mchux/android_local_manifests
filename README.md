# android_local_manifests

Local `repo` manifests and Android 17 (AOSP 17 / `lineage-24.0`) porting patches
for two Qualcomm devices that are not fully supported by stock upstream trees:

| Device | Codename | SoC | Base |
| --- | --- | --- | --- |
| Realme GT7 Pro | `pista` (RMX5010) | Snapdragon 8 Elite (`sm8750`) | LineageOS 24.0 |
| Xiaomi Mi 8 Pro / UD | `equuleus` | Snapdragon 845 (`sdm845`) | Evolution-X `cnb` |

This repository holds three things:

1. **`pista.xml` / `equuleus.xml`** - local manifests that point the patched
   repositories at forks instead of the untouched upstreams.
2. **`patches/`** - patches for the shared platform repositories that cannot be
   carried by a single device tree (`frameworks/av`, `system/media`,
   `hardware/lineage/compat`, `frameworks/base`, `vendor/lineage`).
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
└── patches
    ├── common
    │   ├── 0001-frameworks_base-axdialog-and-phantom-process-fix.patch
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

### equuleus

| Path | Repository | Branch |
| --- | --- | --- |
| `device/xiaomi/equuleus` | `mchux/android_device_xiaomi_equuleus` | `lineage-23.2` |
| `device/xiaomi/sdm845-common` | `mchux/device_xiaomi_sdm845-common` | `cnb` |
| `kernel/xiaomi/sdm845` | `mchux/android_kernel_xiaomi_sdm845` | `seventeen` |
| `hardware/xiaomi` | `mchux/android_hardware_xiaomi` | `lineage-24.0` |
| `device/qcom/sepolicy_vndr/legacy-um` | `mchux/android_device_qcom_sepolicy_vndr` | `lineage-24.0-legacy-um` |
| `vendor/xiaomi/sdm845-common` | `mchux/vendor_xiaomi_sdm845-common` | `cnb` |

The system-level repositories (`frameworks/av`, `system/media`,
`hardware/lineage/compat`, `frameworks/base`, `vendor/lineage`, `build/soong`)
are intentionally **not** forked. Their changes are distributed as the patches
in `patches/` and applied on top of the upstream trees after `repo sync`.

## Reproducing a build

### 1. Initialize the tree

`pista`:

```bash
repo init -u https://github.com/Evolution-X/manifest -b cnb --git-lfs
cp pista.xml .repo/local_manifests/pista.xml
repo sync -c -j"$(nproc --all)" --force-sync --no-clone-bundle --no-tags
```

`equuleus`:

```bash
repo init -u https://github.com/Evolution-X/manifest -b cnb --git-lfs
cp equuleus.xml .repo/local_manifests/equuleus.xml
repo sync -c -j"$(nproc --all)" --force-sync --no-clone-bundle --no-tags
```

The manifests are additive overlays: they only override the projects listed
inside them, so keep the stock `default.xml` and snippets in place.

### 2. Apply the platform patches

```bash
./apply-patches.sh --target equuleus --tree "$PWD"
# or, for a single-device workflow:
./apply-patches.sh --target pista --tree "$PWD"
# preview without touching the tree:
./apply-patches.sh --target all --tree "$PWD" --dry-run
```

The script uses `git apply --check` (and a reverse check) before applying, so
re-running it after a successful run reports `already applied` and skips
instead of failing. Any patch that does not apply cleanly is reported and the
script exits non-zero - fix the conflict by hand rather than forcing it.

### 3. Build

```bash
source build/envsetup.sh
lunch lineage_<codename>-bp1a-userdebug   # equuleus / pista
mka bacon
```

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
- `frameworks/base`: `AxDialogBlurController` fix and `PhantomProcessList`
  adjustments that stop phantom processes from being over-killed.
- `vendor/lineage`: ship an `android.os.profiling` aconfig flag value
  (`system_triggered_profiling_new` = `DISABLED`) so Lineage does not inherit
  AOSP's default system-triggered profiling behaviour.

## Notes and limitations

- These patches are validated only to the extent described above: each one
  applies cleanly onto a pristine checkout of the pinned upstream commit, and
  the resulting working tree matches the tree the patch was exported from.
  Boot/behaviour validation is tracked separately on real hardware.
- `apply-patches.sh` expects every target repository to be a git checkout
  managed by `repo`; it refuses to run against a plain tarball tree.
- The kernel changes are build- and policy-level fixes only; no behaviour of the
  sdm845 hardware is claimed beyond what has been verified on device.

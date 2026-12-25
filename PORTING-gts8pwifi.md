# Porting plan: macOS on Galaxy Tab S8+ Wi-Fi (SM-X800 / gts8pwifi)

Working copy forked from `Jakjjeong/UniXNU-gts8pwifi` (SM-X700, gts8pwifi).
Target device: SM-X800 Wi-Fi, firmware build `X800ZCU2BVK5` (bootloader
binary 2, ZC region). Bootloader binary 2 <= 9, so the unlock gate is open
(source: aaronsb/sm-x800-linux docs/00-compatibility.md).

Hardware evidence for this document comes from
`aaronsb/sm-x800-linux`:

- `pmaports-overlay/device/testing/linux-postmarketos-qcom-sm8450/sm8450-samsung-gts8pwifi.dts`
- `device-facts/DEVICE-FACTS.md`
- `device-facts/display-s6tuum1.md`
- `device-facts/partitions-by-name.txt`
- `docs/07-input-and-wireless.md`

## Status legend

- `TODO` - not done, no verified X800 value yet.
- `EVIDENCE` - value known from the Linux port, needs transcription / test.
- `REUSE?` - expected to carry over from gts8pwifi, must be checked against
  the X800 device tree before it is trusted.

## What carries over (SM8450 platform)

| Area | Status | Notes |
| --- | --- | --- |
| CPU / GIC / PSCI / timebase | REUSE? | Same SM8450 waipio, 4x A510 + 3x A710 + 1x X2, MPIDR Affinity1 layout. |
| UFS storage / ShengUfs | REUSE? | Same SM8450 UFS PHC; X800 partition table differs (see partitions-by-name.txt). |
| Gunyah / ramblock / arm64e entry | REUSE? | Same hypervisor on SM8450. |
| Adreno 730 GPU + Metal path | REUSE? | Same A730 / SM8450 driver code (drivers/AdrenoFirmware, package/adreno). |
| WCN6855 (QCA6490) Wi-Fi + BT | REUSE? | X800 DTS: WiFi on PCIe0 (ath11k), BT on uart20, wcn6855-pmu node. Check GPIO/regulator values. |
| MAX77705 charger / fuel gauge / USB-C PD | REUSE? | X800 DTS: max77705 CCIC on i2c5 @0x25, charger + gauge. Check IRQ/GPIO. |
| CS35L45 x4 speakers + AudioReach ADSP | REUSE? | X800 DTS: four CS35L45, shared reset gpio18 + IRQ gpio19; ADSP Primary MI2S. |
| PMIC keys / PMK8350 ADC / thermistors | REUSE? | Same PMIC family; check gpio numbers. |

## What must be rewritten / re-derived for X800

### 1. Display: S6TUUM1 AMSA24VU01 (2800x1752 landscape)

Source: `device-facts/display-s6tuum1.md`.

- 2800x1752 landscape raster (portrait 1752x2800), command mode, TE-driven,
  4 lanes. Panel clock 1,530,000,000. 120 Hz / 60 Hz switch via reg 0x60.
- DSC 1.1, 8 bpc, 8 bpp, block prediction on, slice 1400x12, 2 slices/line.
- Power: panel LDO on tlmm gpio34 (active high, boot-on). Reset tlmm gpio0,
  TE tlmm gpio86, TCON-ready tlmm gpio1. Anapass TCON, 330 ms boot delay.
- Brightness: DCS 0x51 16-bit (gamma_mode2), plus DCS 0x53 = 0x20 in init.
- On-command sequence, PPS bytes, sleep-out order: see display-s6tuum1.md.

X700 code that encodes the old panel and must change:

- `board.toml`: `display-scale`, `gts8-rotate`, `fb-half`, `vsync-*` args.
- `package/LegacyDisplayProbe27.cpp`: hardcoded 1600x2560 geometry, rotation,
  DPI constant.
- `package/Gts8Backlight.cpp`: NT36523 DCS 0x51 path (8-bit) -> S6TUUM1
  16-bit brightness + TCON handshake.
- `package/Gts8TouchProbe.cpp`: contains the panel-size constants as well.

### 2. Touch: STMicro FTS1BA90A on I2C 0x49

Source: `sm8450-samsung-gts8pwifi.dts` line ~1397 and
`docs/07-input-and-wireless.md`.

- ST FTS1BA90A, 16-byte events, opcodes 0x60/0x61 for events, 0x10/0x11
  sense on/off. Mainline `st,stmfts` is explicitly ruled out (8-byte events).
- Linux reference driver: `fts1ba90a.c` in the sm-x800-linux repo.
- Not reusable: X700's Novatek NT36523 driver (`Gts8TouchProbe.cpp`) and
  UniXNU-thyme's ST FTM5 driver (Mi 10, different chip family/protocol).

Action: write `Gts8pTouch` (new XNU IOService or extend the touch probe)
following the Linux driver: init/power sequence, sense-on, event decode,
coordinate transform to 2800x1752 landscape, HID report.

### 3. Cameras

- X800: mainline CAMSS on SM8450 with Hi847 (rear, DW9808 VCM + EEPROM)
  and Hi1337 (front) per `DEVICE-FACTS.md`. The X700 camera code in
  `Gts8TouchProbe.cpp` / `gts8-firmware/camera` is X700-specific. Defer.

### 4. Book Cover Keyboard (pogo STM32 @ i2c 0x2a)

- X800 Linux has a working `stm32-pogo` driver (keyboard + caps LED,
  touchpad untested). Pins: nmi/attn gpio71, nrst gpio97, swclk gpio99,
  conn-detect gpio59, vddo-en gpio70. X700 macOS port has no keyboard
  driver; optional add-on after touch works.

### 5. Board DTS + UEFI firmware package + boot DT

- `board.toml [board]`, `[firmware]`, `[bootimg]`: names/paths are all
  `gts8pwifi`; need `gts8pwifi` equivalents.
- UEFI package: `firmware/Platforms/Samsung/gts8pwifiPkg/*` must be redone
  from the X800 stock UEFI (FD window, memory map).
- Boot DT: X700 uses LineageOS waipio + cupid overlay or a live ABL FDT
  (`scripts/build-cupid-dtb.sh`). For X800 we need the live ABL FDT from
  the tablet (authoritative) or X800's vendor DTB + dtbo.
- `[userdata] first_lba / last_lba`: X700 PIT values must be replaced with
  X800's (need X800 PIT or live GPT from the tablet).
- `[payload.adt] owned_memory_size`: X800 stock DTB memory banks
  (sm8450-samsung-gts8pwifi.dts memory@80000000):
  `<0 0x80000000 0 0x6a000000>`, `<0 0xf1c00000 0 0xe400000>`,
  `<0x8 0 0 0x3ab00000>`, `<0x8 0x40000000 1 0x40000000>`,
  `<0x8 0x3b100000 0 0x1e00000>`. The 0x8_40000000 bank is 5 GiB, same
  shape as X700's 0x8_40000000 run, so `0x120000000` (4.5 GiB) is a
  reasonable first try - must be confirmed from the live memory map.

## Device-side facts still needed (after unlock / root)

1. Live ABL FDT (`/sys/firmware/fdt` or vendor_boot DTB + dtbo merged):
   needed for boot.img and UEFI memory map.
2. `/proc/iomem` and `/proc/partitions` (or PIT / GPT dump): userdata
   LBA range, partition sizes, memory reservations.
3. stock `vendor_boot.img` / `dtbo.img` / `boot.img` (and `uefi` image if
   extractable) for firmware package + panel/camera sequences.
4. Firmware dumps as listed by sm-x800-linux `tools/fw-harvest.sh`
   (ADSP, WCN6855, sensors, camera).

## Phases

- **Stage 0** - UEFI + kernel reaches BSD init, no touch/brightness yet:
  board.toml identity, DTS memory/splash, UEFI package, boot DT, builds
  through `.github/workflows/macos-kernel.yml` (or local Xcode 26.6).
- **Stage 1** - display: GOP legacy framebuffer at 2800x1752 (no rotation),
  display-scale, backlight/brightness.
- **Stage 2** - touch: FTS1BA90A driver.
- **Stage 3** - storage root / Data seed, then Wi-Fi/BT, USB/charger,
  speakers.
- **Stage 4** - camera, keyboard, S Pen.

## Build environment requirements

- xnu-12377 needs Apple clang: Xcode 26.6 (`macos-26` runner) or local
  Xcode 26.6. Command Line Tools alone are not enough.
- Local Mac on 2026-12-25: macOS 26.0.1 (25A362), CLT only, 203 GB free.
- Payload / boot.img packaging as documented in the base README (Linux),
  flashing via TWRP / Odin.

## Stock firmware X800ZCU2BVK5 (downloaded 2026-12-25)

Source: `samloader download -m SM-X800 -r CHN -v X800ZCU2BVK5/X800CHN2BVK5/X800ZCU2BVK5/X800ZCU2BVK5`.
Kept in `../firmware/X800ZCU2BVK5/` (4 tars, 8.2 GB; `SHA256SUMS` beside them).
`AP` members: boot.img.lz4, dtbo.img.lz4, vendor_boot.img.lz4, super.img.lz4
(not extracted: 6+ GB), recovery.img.lz4, vbmeta.img.lz4,
vbmeta_system.img.lz4, persist / modem / misc / userdata.
`BL` members: `uefi.elf.lz4` (the stock X800 UEFI, 3.15 MB ELF64) and
`abl.elf.lz4` (4 MiB ELF32), plus xbl / tz / hypvm / aop / devcfg / tz_kg /
km41 / storsec / qupv3fw / imagefv. `CSC` member `GTS8PWIFI_EUR_OPEN.pit`
(111 entries, magic 0x12349876, "COM_TAR2", "SM8450").

Decompressed images (`imgs/`), sha256 in `SHA256SUMS`:

| image | size | sha256 (first 16) |
| --- | --- | --- |
| boot.img | 100663296 | dc15531ae8302a17 |
| vendor_boot.img | 100663296 | 9511e0019956cf7b |
| dtbo.img | 8388608 | eed6a56857fd00d0 |
| recovery.img | 104857600 | 0eb811fbb783cd19 |
| vbmeta.img | 10176 | c79ef74d11fb812b |
| vbmeta_system.img | 3904 | 9f6fede706658113 |
| uefi.elf (stock X800 UEFI) | 3153452 | - |
| abl.elf | 4194304 | - |

- `boot.img`: Android boot header v4, kernel_size 41622016 (ARM64 Image,
  `Linux version 5.10.81-android12-9-388922-abX800ZCU2BVK5 ... Sun Nov 13 2022`),
  ramdisk_size 2093871 (lz4 legacy: first-stage ramdisk + vendor modules).
- `vendor_boot.img`: header v4, page 4096, ramdisk 20483973 bytes (lz4 legacy,
  cpio), then 4 SoC DTBs back to back (no page gap): Waipio v2 (428894 B,
  offset 20488192), Waipio (428874), WaipioP v2 (428906), WaipioP (428902).
  Each `memory` node is `<0 0 0 0>` (filled by bootloader at runtime) so the
  live memory map still must come from the device (root) or the merged FDT.
  bootconfig (at 22208512): `androidboot.hardware=qcom`, `usbcontroller=a600000.dwc3`,
  `init_fatal_panic=true`, `selinux=permissive`.
- `dtbo.img`: one overlay entry (557614 B at offset 128),
  `model = "Samsung GTS8PWIFI PROJECT (board-id,02)"`, `qcom,msm-id = <0x1c9 0x10000 0x1e2 0x10000>`,
  `qcom,board-id = <0x10008 0x02>`, `dtbo-hw_rev = 2`. This is the
  authoritative X800 board overlay (decompiled in `dts/dtbo_0.dts`): panel
  `ss_dsi_panel_S6TUUM1_AMSA24VU01_WQXGA`, touch `touchscreen@49`
  (`sec,firmware_name = "tsp_stm/fts1ba90a_gts8p.bin"`), `wacom@56`
  (`wez01_gts8p.bin`), 4x `cs35l45-*@30..33`, `max77705-charger`,
  `stm32@2a` pogo, regulators `panel_ldo_en` etc.

### PIT (GTS8PWIFI_EUR_OPEN.pit, 4 KiB blocks)

- `USERDATA`: id 38, start LBA **3416064**, count 0 (rest of LUN).
- `BOOT` 158720 (24576 blocks), `RECOVERY` 183296 (25600),
  `VENDOR_BOOT` 208896 (24576), `SUPER` 233472 (2719744),
  `DTBO` 3396096 (2048), `PRISM` 2953216 (256000), `CACHE` 3216896 (153600).
- On-device `/proc/partitions` (X800, 128 GB): `sda` 124260352 KiB =
  31,065,088 x 4 KiB LBAs; `sda38` userdata = 110596060 KiB =
  27,649,015 blocks. Same as X700: **first_lba 3416064, last_lba 31065078**
  (`0x1da03f6`). So `board.toml [userdata]` values carry over unchanged.
- `super` 10.4 GB was not extracted (not needed for boot bring-up).

### TF / microSD slot (X800)

Android sysfs on the tablet shows `8804000.sdhci` bound to `sdhci_msm`,
`mmc_host/mmc1` present, supplies `ldoc6`/`ldoc9` (LDO6/LDO9) and apps-smmu
IOMMU. No card inserted -> no `/dev/block/mmcblk*`. UniXNU (gts8pwifi repo and
this copy) has no SDHCI / SD Card driver and no storage backend for it, so the
TF card is not usable as a macOS Data store until a new XNU SDHCI driver
exists. Android can still use the TF card normally; it is useful for backups.

## Root and live device data (2026-12-25)

Root: `fei-ke/Magisk v28.0-mod` (commit `4d17fe1e`, versionCode 28000), installed as
`com.topjohnwu.magisk`. Stock Magisk v31.1 booted but the CHN setup wizard failed
activation with `[2002]-45` (TEE keymaster returns -45 with a custom boot); the fei-ke
fork bind-mounts a stub `/data/local/tmp/ActivationDevice_V2` over the system app,
which skips the TEE check. `su` lives at `/debug_ramdisk/su` only.
Boot = `work/magisk/feike/out/new-boot.img` (sha256 `5afde1b7cc054e5f...`), built by
GitHub `jingbobuchi/x800-root-build` run 51782047007. vbmeta = `work/magisk/vbmeta_disabled.img`
(flags 3, 131072 B). 65 partitions backed up to `work/backup/x800-X800ZCU2BVK5-2026-12-25/`
(no super/userdata); raw dumps in `outputs/x800-root-dumps/`.

### Live memory map (from `/sys/firmware/fdt`, `outputs/x800-root-dumps/fdt.dts`)

`/memory` reg (5 banks, filled by ABL):
`<0 0x80000000 0 0x6a000000>`, `<0 0xf1400000 0 0xec00000>`, `<0x8 0 0 0x3ab00000>`,
`<0x8 0x40000000 1 0x40000000>` (0x840000000..0x97fffffff, 5 GiB), `<0x8 0x3b100000 0 0x1e00000>`.

`/proc/iomem` top-level System RAM runs: `80640000-807fffff`, `808f4000-808fffff`,
`81200000-83dfffff`, `89700000-898fffff`, `8b91c000-8b9fffff`, `9fd00000-a6dfffff`,
`a6e40000-a7cfffff`, `a8000000-e05fffff`, `e0a00000-e87fffff`, `f1400000-ffffffff`
(children `f2c00000-ffbfffff` reserved), `800000000-800afffff` (tail reserved),
`800b02000-83aafffff` (`800c00000-80b8fffff` reserved), `83b100000-83cefffff`,
`840000000-97fffffff` (reserved tail from `95b400000`: `95b400000-977ffffff` plus small holes).

Largest clean high run for DarwinBoot: `0x840000000 .. 0x95b3fffff` = `0x11b400000` (4.43 GiB).
`board.toml [payload.adt] owned_memory_size = 0x116000000` (4.34375 GiB, window starts at
`0x840004000` and ends at `0x956004000`). The earlier `0x118000000` failed with DarwinBoot
`Out of Resources` because candidate start `0x840004000` plus that size ends 16 KiB past the
`0x958000000` end of the RAM Partition.

Reserved-memory nodes (46 non-zero): see `outputs/x800-root-dumps/reserved-memory.txt`.
Notable: `splash_region 0xb8000000+0x2b00000` (not no-map), `mpss 0x8bc00000+0x13200000`,
`adsp 0x84500000+0x3b00000`, `cdsp 0x89900000+0x2000000`, `slpi 0x88000000+0x1700000`,
`oem_vm 0xbb000000+0x5000000`, `trust_ui_vm 0xe0b00000+0x45f2000`,
`sec_qcom_rdx_bootdev 0x800c00000+0xad00000`, `xbl_ramdump 0xa7d00000+0x300000`,
`tz_stat 0xe8800000+0x100000`, `tags 0xe8900000+0x1200000`, `qtee 0xe9b00000+0x500000`.

### Stock X800 UEFI window

`imgs/uefi.elf`: ELF64, one PT_LOAD at `0xa7000000`, filesz/memsz `0x300000`, entry `0xa7000000`.
Same base as X700; `firmware/Resources/Configs/gts8pwifi.toml` should use
`base = 0xA7000000`, `size = 0x300000` (FD_BLOCKS 768), not the old ingres `0xA7100000`.
The X800 `/reserved-memory` has `xbl_ramdump` at `0xa7d00000+0x300000`, so the UEFI
working block (stack/heaps/FV region, X700: `0xA7601000..0xA7ED9000`) must not run into
`0xA7D00000`; `firmware/Platforms/Samsung/gts8pwifiPkg/Library/MemoryMapLib/MemoryMapLib.c`
still carries the X700/ingres table and needs the X800 rewrite (Stage 0 item).

### Live GPT (LUN0, 4096-byte LBAs, `work/device-2026-12-25/root/gpt-4k.bin`)

Header: current 1, backup 31065087, first usable 6, last usable 31065078, 44 entries x 128 B
(entries LBA2..3, entries CRC 0x9d8e7470). `userdata` (slot 37) = 3416064..31065078
(27,649,015 blocks = 105.47 GiB), matching PIT. Full list: `outputs/x800-root-dumps/gpt-parts.json`.
By-name: boot=sda25, recovery=sda26, vendor_boot=sda27, super=sda28, dtbo=sda34,
userdata=sda38, vbmeta_system=sda22, vbmeta=sde20 (LUN 4).

### Dual boot (decided 2026-12-25: Android 32 GiB, macOS 73.47 GiB)

`outputs/dual-boot/`: `make-gpt.py` shrinks `userdata` to 3416064..11804671 (32.000 GiB)
and adds tail partition `unixnu` 11804672..31065078 (19,260,407 blocks = 73.473 GiB,
Microsoft Basic Data GUID). Primary/backup GPT images and CRCs verified offline; not yet
written to the tablet. ShengUfs must learn a boot argument for the partition name
(`native-ufs-partition=unixnu`, default `userdata`) because `findRootLayout()` in
`drivers/ShengUfs/RootLayout.h` hardcodes `"userdata"`. `DATA_GIB` in
`.github/workflows/macos-roots.yml` (currently 84) must shrink to fit 73.47 GiB
(estimated 52-56, after root-image size is known). Details: `outputs/dual-boot/README.md`.

## 2026-12-25 late: GitHub build pipeline (Linux firmware, kernel, roots, runtime)

### Linux firmware build (`.github/workflows/linux-firmware.yml`, ubuntu-24.04)

Run 51807936550 succeeded in 3 minutes: `unixnu build package` (UniXNU.efi, UniXNUDxe, UniXNURamDiskDxe),
`unixnu build firmware` (Mu_Basecore cfb9372 + uefi-sheng + this repo's `gts8pwifiPkg` overlay), dtc compile of
`dts/gts8pwifi.dts` (2,684 B), and `unixnu bootimg --ramdisk none` (stage 0: BootShim 336 B + FD 3 MiB + DTB,
header v4, 1,044,480 B). Artifacts (encrypted with ARTIFACT_KEY): `SILICIUM_UEFI.fd` sha256 `cb1c1344...d21c88`,
`boot.img` sha256 `80774dd2...e857640`. GitHub requires the workflow file on the default branch to dispatch it, so
`main` carries a copy of the workflow and the run uses `--ref x800-gts8pwifi`.

### X800 platform package changes (commit d3de01e)

- `firmware/Platforms/Samsung/gts8pwifiPkg/Library/MemoryMapLib/MemoryMapLib.c`: rewritten from the `[MemoryMap]`
  table embedded in the stock X800 `uefi.elf` (X800ZCU2BVK5): 27 DDR entries + HYP + RAM Partition + 14 register
  regions. Only two edits: UEFI FD 0xA7000000+0x300000 / UEFI FD Reserved 0xA7300000+0x300000 (3 MiB FD window,
  same 0xA7000000..0xA7600000 span as stock) and RAM Partition 0x840000000+0x118000000 (4.375 GiB UEFI run;
  `owned_memory_size` is 0x116000000, 4.34375 GiB from the 0x840004000 aligned candidate start).
- `drivers/ShengUfs/NativeUfs.cpp`: `native_ufs_root_partition()` reads boot arg `native-ufs-partition` (default
  `userdata`); `RootLayout.h` matches that GPT name; `package/SourceStorage.cpp` and `package/Gts8WifiFile.c` use it
  too. `board.toml` macOS `kernel_args` carries `native-ufs-partition=unixnu`.
- `dts/gts8pwifi.dts`: single contiguous `/memory` range `0x80000000+0x80000000` (the ADT generator requires one
  range; the live 5-bank map is recorded in the comment). `splash_region` 0xb8000000+0x2b00000 stays.

### Dual-boot capacity math (DATA_GIB = 56)

Root image (`unixnu build userdata`): 1 MiB manifest + OS 13,822 MiB + SystemOS 2,782 MiB + App 52 MiB =
16,657 MiB = 16.2666 GiB = 4,264,192 blocks (from `scripts/policies/macos-27.3-26C5035r/*/verification.json`
`image_bytes`: OS 14,493,417,472; SystemOS 2,917,138,432; App 54,525,952).

`unixnu` partition: 19,260,407 blocks. ShengUfs store window = `1 + bitmapBlocks(pages) + pages` blocks with
`pages = DATA_GIB * 262144`, `bitmapBlocks = pages / 32768 = 8 * DATA_GIB`; reserve 1024 MiB = 262,144 blocks;
guard 1,024 blocks. G=56: 4,264,192 + 1,024 + 262,144 + 14,680,513 = 19,207,873 <= 19,260,407 (52,534 blocks
spare). G=57 needs 19,470,033 blocks: does not fit. `.github/workflows/macos-roots.yml` now sets `DATA_GIB: "56"`.

### Runs in flight (2026-12-25 15:42 UTC)

- `macos-kernel.yml` 51808848979: rebuilds the kernel with the ShengUfs partition-name change and now also
  collects `root-policies.bin` (VROOTB01, from `build/sheng-source-storage/`).
- `macos-roots.yml` 51808859154 (`roots=true, seed=false`): exports the encrypted OS/SystemOS/App raw windows.
- `macos-runtime.yml` 51808876407: builds the macOS 27 runtime addon (Adreno Metal plugin, apfs_boot_util,
  bluetoothd) and its trust bundle.
- Fork secrets: `ARTIFACT_KEY`, `UNIXNU_UNIQUE_CHIP_ID` set; `UNIXNU_ACCOUNT_PASSWORD` still to be set by the user
  (needed for the Data seed step of `macos-roots.yml`).

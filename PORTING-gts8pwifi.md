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

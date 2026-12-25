##
#  Copyright (c) 2011 - 2022, ARM Limited. All rights reserved.
#  Copyright (c) 2014, Linaro Limited. All rights reserved.
#  Copyright (c) 2015 - 2020, Intel Corporation. All rights reserved.
#  Copyright (c) 2018, Bingxing Wang. All rights reserved.
#  Copyright (c) Microsoft Corporation.
#
#  SPDX-License-Identifier: BSD-2-Clause-Patent
##

################################################################################
#
# Defines Section - statements that will be processed to create a Makefile.
#
################################################################################
[Defines]
  PLATFORM_NAME                  = gts8pwifi
  PLATFORM_GUID                  = 4B1D6C2E-8E77-4C2A-9B6A-2D7D3E1A5C10
  PLATFORM_VERSION               = 0.1
  DSC_SPECIFICATION              = 0x00010005
  OUTPUT_DIRECTORY               = Build/gts8pwifiPkg
  SUPPORTED_ARCHITECTURES        = AARCH64
  BUILD_TARGETS                  = RELEASE|DEBUG
  SKUID_IDENTIFIER               = DEFAULT
  FLASH_DEFINITION               = gts8pwifiPkg/gts8pwifi.fdf
  USE_CUSTOM_DISPLAY_DRIVER      = 0

  #
  # 0 = Mu drivers only. ABL's scan-out keeps the panel alive, so the boot
  #     manager and the UniXNU menu are visible without vendor drivers.
  # 1 = load the stock vendor hardware drivers from Binaries/gts8pwifi.
  #     Not wired yet: gts8pwifi's stock UEFI modules must be imported first.
  #
  GTS8_VENDOR_HW                = 0

  #
  # SM8450 (waipio), the only SoC this platform targets.
  #
  SOC_TYPE                       = 0

!include WaipioPkg/WaipioPkg.dsc.inc

!if ($(USE_CUSTOM_DISPLAY_DRIVER) == 1) && ($(GTS8_VENDOR_HW) == 0)
  !error The stock display chain needs GTS8_VENDOR_HW = 1
!endif

[PcdsFixedAtBuild]
  #
  # DDR Memory
  #
  gArmTokenSpaceGuid.PcdSystemMemoryBase|0x80000000

  #
  # UEFI Stack
  #
  gArmPlatformTokenSpaceGuid.PcdCPUCoresStackBase|0xA760D000
  gArmPlatformTokenSpaceGuid.PcdCPUCorePrimaryStackSize|0x40000

  #
  # SMBIOS
  #
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemManufacturer|"Samsung"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemModel|"Galaxy Tab S8+"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemRetailModel|"gts8pwifi"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemRetailSku|"SM-X800"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemBoardModel|"Galaxy Tab S8+"

  #
  # Simple Frame Buffer
  #
  # X800 panel: S6TUUM1 AMSA24VU01, native 2800x1752 landscape (dtsi panel-width=0xaf0=2800,
  # panel-height=0x6d8=1752).  ABL leaves a 2800x1752 landscape framebuffer scanning out;
  # SimpleFbDxe publishes a GOP on it.  Do not copy X700's 1752x2800 portrait geometry:
  # writing 1752-wide rows into the 2800-wide scan-out garbles the UEFI console.
  #
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferWidth|2800
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferHeight|1752
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferColorDepth|32
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferFontScale|3
  # 0.25 s per console line so a phone video captures driver errors, and
  # errors only so the UNIXNURAMDISK diagnostics are not lost in the noise.
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferDelay|250000
  # Temporary bring-up diagnostics: show DEBUG_WARN (SEC stage messages) + DEBUG_ERROR.
  gEfiMdePkgTokenSpaceGuid.PcdDebugPrintErrorLevel|0x80000002

  #
  # Platform PEI
  #
  gQcomPkgTokenSpaceGuid.PcdPlatformType|"LA"
!if $(GTS8_VENDOR_HW) == 0
  gQcomPkgTokenSpaceGuid.PcdBuildXblHobs|FALSE
!endif

[LibraryClasses]
  #
  # Memory Libraries
  #
  MemoryMapLib|gts8pwifiPkg/Library/MemoryMapLib/MemoryMapLib.inf

  #
  # QCOM Libraries
  #
  ConfigurationMapLib|gts8pwifiPkg/Library/ConfigurationMapLib/ConfigurationMapLib.inf

[Components]
  #
  # UniXNU and the XNU loader
  #
  UniXNUPkg/Application/UniXNU/UniXNU.inf
  UniXNUPkg/Driver/UniXNUDxe/UniXNUDxe.inf
  UniXNUPkg/Driver/UniXNURamDiskDxe/UniXNURamDiskDxe.inf
  DarwinBootPkg/Driver/DarwinBoot.inf

[LibraryClasses]
  UniXNULib|UniXNUPkg/Library/UniXNULib/UniXNULib.inf
  FdtLib|MdePkg/Library/BaseFdtLib/BaseFdtLib.inf

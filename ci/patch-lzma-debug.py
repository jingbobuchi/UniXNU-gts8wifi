#!/usr/bin/env python3
"""Add on-screen diagnostics to the Mu_Basecore LZMA decoder for gts8pwifi bring-up.

Usage: patch-lzma-debug.py <mu_basecore feed dir>

The guided-section decode failure ('Decompress Failed - Invalid Parameter') only
says LzmaUefiDecompress returned an error.  This prints the LzmaDecode result,
status, consumed/produced sizes, the destination/scratch pointers and a simple
checksum of the LZMA header + compressed stream, so the screen tells whether the
in-memory FD still matches the file built in CI.
Round 2: round 1 showed Source=0xA7010030 and Size=1002747 are right, but the
checksum of the in-memory compressed section differs from the built FD and the
decoder fails after 514612 output bytes.  This adds:
  - 32 block checksums of the Source buffer (locate the corrupted range)
  - the first 16 bytes at Source and at Source + 0x2AFD0 (where the failure is)
  - the BootShim mailbox (payload pointer/size) and the x11 debug slot
    (address ABL loaded the kernel payload at, stored by BootShim.S)
"""
import pathlib
import sys

ANCHOR = """  if (LzmaResult == SZ_OK) {
    return RETURN_SUCCESS;
  } else {
    return RETURN_INVALID_PARAMETER;
  }
"""

INJECT = """  {
    UINT32       LzmaDebugSum = 0;
    CONST UINT8  *LzmaDebugSrc = (CONST UINT8 *)Source;
    UINTN        LzmaDebugIdx;
    UINTN        LzmaDebugB;
    UINTN        LzmaDebugBs;
    UINT32       LzmaDebugSums[32];
    UINT32       LzmaDebugCur;
    volatile UINT64 *LzmaDebugMbx = (volatile UINT64 *)0xA73FF000UL;
    for (LzmaDebugIdx = 0; LzmaDebugIdx < SourceSize; LzmaDebugIdx++) {
      LzmaDebugSum = (LzmaDebugSum * 33) + LzmaDebugSrc[LzmaDebugIdx];
    }
    DEBUG ((DEBUG_ERROR, "LZMA: res=%d st=%d out=%u in=%u sum=%08x\\n", (INT32)LzmaResult, (INT32)Status, (UINT32)DecodedBufSize, (UINT32)EncodedDataSize, LzmaDebugSum));
    DEBUG ((DEBUG_ERROR, "LZMA: src=%p size=%u dst=%p scr=%p\\n", Source, (UINT32)SourceSize, Destination, Scratch));
    DEBUG ((DEBUG_ERROR, "LZMA: shimsrc=%08x%08x\\n", (UINT32)(LzmaDebugMbx[3] >> 32), (UINT32)LzmaDebugMbx[3]));
    DEBUG ((DEBUG_ERROR, "LZMA: mbx %08x%08x %08x%08x\\n", (UINT32)(LzmaDebugMbx[1] >> 32), (UINT32)LzmaDebugMbx[1], (UINT32)(LzmaDebugMbx[2] >> 32), (UINT32)LzmaDebugMbx[2]));
    {
      CONST UINT8 *LzmaDebugSrc2 = (CONST UINT8 *)LzmaDebugMbx[3];
      UINT32       LzmaDebugSum2 = 0;
      for (LzmaDebugIdx = 0; LzmaDebugIdx < SourceSize; LzmaDebugIdx++) {
        LzmaDebugSum2 = (LzmaDebugSum2 * 33) + LzmaDebugSrc2[LzmaDebugIdx];
      }
      DEBUG ((DEBUG_ERROR, "LZMA: srcsum=%08x\\n", LzmaDebugSum2));
    }
    LzmaDebugBs = SourceSize / 32;
    for (LzmaDebugB = 0; LzmaDebugB < 32; LzmaDebugB++) {
      UINTN LzmaDebugStart = LzmaDebugB * LzmaDebugBs;
      UINTN LzmaDebugEnd = LzmaDebugStart + LzmaDebugBs;
      if (LzmaDebugB == 31) {
        LzmaDebugEnd = SourceSize;
      }
      LzmaDebugCur = 0;
      for (LzmaDebugIdx = LzmaDebugStart; LzmaDebugIdx < LzmaDebugEnd; LzmaDebugIdx++) {
        LzmaDebugCur = (LzmaDebugCur * 33) + LzmaDebugSrc[LzmaDebugIdx];
      }
      LzmaDebugSums[LzmaDebugB] = LzmaDebugCur;
    }
    DEBUG ((DEBUG_ERROR, "LZMA B0-3: %08x %08x %08x %08x\\n", LzmaDebugSums[0], LzmaDebugSums[1], LzmaDebugSums[2], LzmaDebugSums[3]));
    DEBUG ((DEBUG_ERROR, "LZMA B4-7: %08x %08x %08x %08x\\n", LzmaDebugSums[4], LzmaDebugSums[5], LzmaDebugSums[6], LzmaDebugSums[7]));
    DEBUG ((DEBUG_ERROR, "LZMA B8-11: %08x %08x %08x %08x\\n", LzmaDebugSums[8], LzmaDebugSums[9], LzmaDebugSums[10], LzmaDebugSums[11]));
    DEBUG ((DEBUG_ERROR, "LZMA B12-15: %08x %08x %08x %08x\\n", LzmaDebugSums[12], LzmaDebugSums[13], LzmaDebugSums[14], LzmaDebugSums[15]));
    DEBUG ((DEBUG_ERROR, "LZMA B16-19: %08x %08x %08x %08x\\n", LzmaDebugSums[16], LzmaDebugSums[17], LzmaDebugSums[18], LzmaDebugSums[19]));
    DEBUG ((DEBUG_ERROR, "LZMA B20-23: %08x %08x %08x %08x\\n", LzmaDebugSums[20], LzmaDebugSums[21], LzmaDebugSums[22], LzmaDebugSums[23]));
    DEBUG ((DEBUG_ERROR, "LZMA B24-27: %08x %08x %08x %08x\\n", LzmaDebugSums[24], LzmaDebugSums[25], LzmaDebugSums[26], LzmaDebugSums[27]));
    DEBUG ((DEBUG_ERROR, "LZMA B28-31: %08x %08x %08x %08x\\n", LzmaDebugSums[28], LzmaDebugSums[29], LzmaDebugSums[30], LzmaDebugSums[31]));
    DEBUG ((DEBUG_ERROR, "LZMA S0: %02x %02x %02x %02x %02x %02x %02x %02x\\n", LzmaDebugSrc[0], LzmaDebugSrc[1], LzmaDebugSrc[2], LzmaDebugSrc[3], LzmaDebugSrc[4], LzmaDebugSrc[5], LzmaDebugSrc[6], LzmaDebugSrc[7]));
    DEBUG ((DEBUG_ERROR, "LZMA S1: %02x %02x %02x %02x %02x %02x %02x %02x\\n", LzmaDebugSrc[8], LzmaDebugSrc[9], LzmaDebugSrc[10], LzmaDebugSrc[11], LzmaDebugSrc[12], LzmaDebugSrc[13], LzmaDebugSrc[14], LzmaDebugSrc[15]));
    DEBUG ((DEBUG_ERROR, "LZMA X0: %02x %02x %02x %02x %02x %02x %02x %02x\\n", LzmaDebugSrc[0x2AFD0], LzmaDebugSrc[0x2AFD1], LzmaDebugSrc[0x2AFD2], LzmaDebugSrc[0x2AFD3], LzmaDebugSrc[0x2AFD4], LzmaDebugSrc[0x2AFD5], LzmaDebugSrc[0x2AFD6], LzmaDebugSrc[0x2AFD7]));
    DEBUG ((DEBUG_ERROR, "LZMA X1: %02x %02x %02x %02x %02x %02x %02x %02x\\n", LzmaDebugSrc[0x2AFD8], LzmaDebugSrc[0x2AFD9], LzmaDebugSrc[0x2AFDA], LzmaDebugSrc[0x2AFDB], LzmaDebugSrc[0x2AFDC], LzmaDebugSrc[0x2AFDD], LzmaDebugSrc[0x2AFDE], LzmaDebugSrc[0x2AFDF]));
  }
"""


def main():
    feed = pathlib.Path(sys.argv[1])
    src = feed / "MdeModulePkg/Library/LzmaCustomDecompressLib/LzmaDecompress.c"
    text = src.read_text()
    if "LZMA: res=" in text:
        print("already patched:", src)
        return
    if ANCHOR not in text:
        raise SystemExit(f"anchor not found in {src}")
    src.write_text(text.replace(ANCHOR, INJECT + ANCHOR, 1))
    print("patched:", src)


if __name__ == "__main__":
    main()

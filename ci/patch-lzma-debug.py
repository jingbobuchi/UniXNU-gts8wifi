#!/usr/bin/env python3
"""Add on-screen diagnostics to the Mu_Basecore LZMA decoder for gts8pwifi bring-up.

Usage: patch-lzma-debug.py <mu_basecore feed dir>

The guided-section decode failure ('Decompress Failed - Invalid Parameter') only
says LzmaUefiDecompress returned an error.  This prints the LzmaDecode result,
status, consumed/produced sizes, the destination/scratch pointers and a simple
checksum of the LZMA header + compressed stream, so the screen tells whether the
in-memory FD still matches the file built in CI.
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
    for (LzmaDebugIdx = 0; LzmaDebugIdx < SourceSize; LzmaDebugIdx++) {
      LzmaDebugSum = (LzmaDebugSum * 33) + LzmaDebugSrc[LzmaDebugIdx];
    }
    DEBUG ((DEBUG_ERROR, "LZMA: res=%d st=%d out=%u in=%u sum=%08x\\n", (INT32)LzmaResult, (INT32)Status, (UINT32)DecodedBufSize, (UINT32)EncodedDataSize, LzmaDebugSum));
    DEBUG ((DEBUG_ERROR, "LZMA: src=%p size=%u dst=%p scr=%p\\n", Source, (UINT32)SourceSize, Destination, Scratch));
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

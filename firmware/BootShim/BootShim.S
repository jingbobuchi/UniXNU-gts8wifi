/* Device overlay for gts8pwifi: mailbox address fix (see below). */
#ifndef RD_MAILBOX_ADDR
#define RD_MAILBOX_ADDR 0xA73FF000
#endif

_Head:
  adr   x1, _Payload    /* Set _Entry address */
  b     _Start          /* Jump to the real code */

#if REQUIRES_KERNEL_HEADER == 1
_StackBase:
  .quad FD_BASE         /* Text Offset */

_StackSize:
  .quad FD_SIZE + (_Payload - _Head) /* Complete shim and payload */
  .quad 0               /* Flags */
  .quad 0               /* Reserved */
  .quad 0               /* Reserved */
  .quad 0               /* Reserved */
  .ascii "ARM\x64"      /* ARM64 Magic */
  .long 0               /* Reserved */
#endif

_Start:
  mov   x20, x0          /* keep ABL's DTB pointer for the UEFI entry (x0) */
  mov   x19, x1          /* Save _Payload (source FD base) */

  /* Clean and invalidate every data cache level by set/way before touching
     memory.  ABL leaves dirty lines behind; when the FD is copied with the
     caches off, those stale lines get written back over the fresh copy by
     the dc cvac loop below or by SEC's first SecCleanInvalidateDataCacheAll.
     On gts8pwifi FD offsets 0x364E2..0x459F6 (the LZMA stream) came back as
     ABL leftovers (zeros + 0xA703C540) right after the copy. */
  dmb   sy
  mrs   x0, clidr_el1
  and   x3, x0, #0x7000000
  lsr   x3, x3, #23
  cbz   x3, _CiDone
  mrs   x1, id_aa64mmfr2_el1
  ubfx  x8, x1, #20, #4
  mov   x10, #0
_CiLevel:
  add   x2, x10, x10, lsr #1
  lsr   x1, x0, x2
  and   x1, x1, #7
  cmp   x1, #2
  b.lt  _CiNext
  msr   csselr_el1, x10
  isb
  mrs   x1, ccsidr_el1
  and   x2, x1, #7
  add   x2, x2, #4
  cbz   x8, _CiNoCcidx
  ubfx  x4, x1, #3, #21
  ubfx  x7, x1, #32, #24
  b     _CiGeometry
_CiNoCcidx:
  ubfx  x4, x1, #3, #10
  ubfx  x7, x1, #13, #15
_CiGeometry:
  clz   w5, w4
_CiWay:
  mov   x9, x4
_CiSet:
  lsl   x6, x9, x5
  orr   x12, x10, x6
  lsl   x6, x7, x2
  orr   x12, x12, x6
  dc    cisw, x12
  subs  x9, x9, #1
  b.ge  _CiSet
  subs  x7, x7, #1
  b.ge  _CiWay
_CiNext:
  add   x10, x10, #2
  cmp   x3, x10
  b.gt  _CiLevel
_CiDone:
  mov   x12, #0
  msr   csselr_el1, x12
  dsb   sy
  isb

  mov   x11, x19         /* Save _Payload (source FD base) */
  mov   x4, x19
  ldr   x5, =FD_BASE
  cmp   x4, x5
  beq   _Entry
  ldr   x6,  =FD_SIZE

_CopyLoop:
  ldp   x2, x3, [x4], #16
  stp   x2, x3, [x5], #16
  subs  x6, x6, #16
  b.ne  _CopyLoop
  ldr   x5, =FD_BASE

_Entry:
  /* Record optional embedded UNXNFAT1 payload right after SILICIUM_UEFI.fd
     into the 24-byte mailbox.  Upstream hardcodes 0xA70FF000, assuming the
     FD starts at 0xA7100000 with a 1 MiB FD Reserved window in front of it
     (cupid, gts8wifi).  gts8pwifi's FD is 0xA7000000 + 0x300000, so that
     upstream address is inside the FD itself and zeroing 24 bytes at FD
     offset 0xFF000 corrupts the LZMA-compressed FVMAIN ("Decompress Failed -
     Invalid Parameter").  Use the same offset inside the 3 MiB UEFI FD
     Reserved window 0xA7300000..0xA7600000 that follows our FD. */
  ldr   x12, =RD_MAILBOX_ADDR
  mov   x13, xzr
  str   x13, [x12]
  str   x13, [x12, #8]
  str   x13, [x12, #16]
  str   x11, [x12, #24]           /* debug: remember where ABL placed the payload */
  ldr   x14, =FD_SIZE
  add   x14, x11, x14
  ldr   x15, [x14]
  ldr   x16, =0x315441464E584E55  /* "UNXNFAT1" */
  cmp   x15, x16
  b.ne  _NoEmbeddedRd
  ldr   w17, [x14, #20]           /* chunk count */
  cbz   w17, _NoEmbeddedRd
  cmp   w17, #1024
  b.hi  _NoEmbeddedRd
  sub   w17, w17, #1
  add   x15, x14, #24
  add   x15, x15, x17, lsl #3
  ldr   w16, [x15]                /* last chunk offset */
  ldr   w17, [x15, #4]            /* last chunk length */
  add   x16, x16, x17
  add   x16, x16, #4095
  bic   x16, x16, #4095
  ldr   x15, =0x314B44524E584E55  /* "UNXNRDK1" */
  str   x15, [x12]
  str   x14, [x12, #8]
  str   x16, [x12, #16]
_NoEmbeddedRd:
  dc    cvac, x12
  dsb   sy
  /* Publish the copied instructions before executing them. */
  dsb   sy
  mrs   x9, ctr_el0
  ubfx  x9, x9, #16, #4
  mov   x10, #4
  lsl   x9, x10, x9
  sub   x10, x9, #1
  bic   x8, x5, x10
  ldr   x7, =FD_SIZE
  add   x7, x5, x7

_CleanLoop:
  dc    cvac, x8
  add   x8, x8, x9
  cmp   x8, x7
  b.lo  _CleanLoop
  dsb   sy
  ic    iallu
  dsb   sy
  isb
  mov   x0, x20          /* restore ABL's DTB pointer (x0) for SEC */
  br    x5

_Dead:
  b     _Dead

.text
.ltorg
.align 4

_Payload:

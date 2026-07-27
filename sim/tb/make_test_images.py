#!/usr/bin/env python3
"""Generate FAT16 and FAT32 test images for tb_sd_player (one hex byte per
line, $readmemh format). Both carry the same logical content:

  TRACK01.WAV   1500 B, two contiguous clusters,  byte i = i & 0xFF
  TRACK02.WAV   2028 B, NON-contiguous chain,     byte i = (i*3 + 7) & 0xFF
  README.TXT    skipped (wrong extension)
  deleted entry (0xE5), fake LFN entry (attr 0x0F), subdirectory (0x10):
                all skipped
  end marker (0x00) followed by a junk entry that must NOT be collected

Geometry (both): 512 B/sector, 2 sectors/cluster, 1 FAT, 4 sectors/FAT.

FAT16: resv 1, 32 root entries (sectors 5-6), data: sector(c) = 3 + 2c.
FAT32: resv 1, root is cluster chain 2 -> 8 (end marker sits in the SECOND
       root cluster, so the root FAT-chain walk is exercised), data
       sector(c) = 1 + 2c.
"""
import struct, pathlib

SEC = 512
IMG_SECTORS = 20
HERE = pathlib.Path(__file__).parent

t1 = bytes((i & 0xFF) for i in range(1500))
t2 = bytes(((i * 3 + 7) & 0xFF) for i in range(2028))

def dirent(name83, attr, cluster, size):
    e = bytearray(32)
    e[0:11] = name83.encode("ascii")
    e[0x0B] = attr
    struct.pack_into("<H", e, 0x1A, cluster & 0xFFFF)
    struct.pack_into("<H", e, 0x14, cluster >> 16)
    struct.pack_into("<I", e, 0x1C, size)
    return e

def skip_entries():
    """entries every parser variant must skip"""
    out = bytearray()
    out += dirent("README  TXT", 0x20, 6, 100)
    d = dirent("OLDSONG WAV", 0x20, 9, 999); d[0] = 0xE5      # deleted
    lfn = bytearray(32); lfn[0] = 0x41; lfn[0x0B] = 0x0F      # fake LFN
    out += d
    out += lfn
    out += dirent("MUSICDIR   ", 0x10, 8, 0)                  # subdirectory
    return out

def write_memh(img, name):
    out = HERE / name
    out.write_text("\n".join(f"{b:02x}" for b in img) + "\n")
    print(f"wrote {out} ({len(img)} bytes)")

def common_dbr():
    dbr = bytearray(SEC)
    dbr[0:3] = b"\xEB\x3C\x90"
    dbr[3:11] = b"MSDOS5.0"
    struct.pack_into("<H", dbr, 0x0B, 512)   # bytes/sector
    dbr[0x0D] = 2                            # sectors/cluster
    struct.pack_into("<H", dbr, 0x0E, 1)     # reserved sectors
    dbr[0x10] = 1                            # number of FATs
    dbr[0x1FE:0x200] = b"\x55\xAA"
    return dbr

# ---------------- FAT16 ----------------
img = bytearray(SEC * IMG_SECTORS)
dbr = common_dbr()
struct.pack_into("<H", dbr, 0x11, 32)        # root entries
struct.pack_into("<H", dbr, 0x16, 4)         # sectors/FAT (FAT16 marker)
img[0:SEC] = dbr

fat = bytearray(SEC)
def f16(i, v): struct.pack_into("<H", fat, i * 2, v)
f16(0, 0xFFF8); f16(1, 0xFFFF)
f16(2, 0x0003); f16(3, 0xFFFF)               # TRACK01: 2 -> 3
f16(5, 0x0007); f16(6, 0x0000)               # TRACK02: 5 -> 7
f16(7, 0xFFFF)
img[SEC:2*SEC] = fat

root = bytearray()
root += dirent("TRACK01 WAV", 0x20, 2, len(t1))
root += skip_entries()
root += dirent("TRACK02 WAV", 0x20, 5, len(t2))
root += bytearray(32)                          # end marker
root += dirent("JUNKJUNKWAV", 0x20, 6, 12345)  # after end: must be ignored
img[5*SEC:5*SEC+len(root)] = root

def put16(cluster, data):
    sec = 3 + 2 * cluster
    img[sec*SEC : sec*SEC+len(data)] = data
put16(2, t1[0:1024]); put16(3, t1[1024:])
put16(5, t2[0:1024]); put16(7, t2[1024:])
write_memh(img, "fat16.memh")

# ---------------- FAT32 ----------------
img = bytearray(SEC * IMG_SECTORS)
dbr = common_dbr()
struct.pack_into("<H", dbr, 0x16, 0)         # spf16 = 0 -> not FAT16
struct.pack_into("<I", dbr, 0x24, 4)         # sectors/FAT (FAT32)
struct.pack_into("<I", dbr, 0x2C, 2)         # root cluster
dbr[0x52:0x5A] = b"FAT32   "                 # byte 0x56 = '2' is the marker
img[0:SEC] = dbr

fat = bytearray(SEC)
def f32(i, v): struct.pack_into("<I", fat, i * 4, v)
f32(0, 0x0FFFFFF8); f32(1, 0xFFFFFFFF)
f32(2, 8)                                    # root: 2 -> 8
f32(3, 4); f32(4, 0x0FFFFFFF)                # TRACK01: 3 -> 4
f32(5, 7); f32(7, 0x0FFFFFFF)                # TRACK02: 5 -> 7
f32(6, 0x0FFFFFFF)                           # README
f32(8, 0x0FFFFFFF)                           # root tail
img[SEC:2*SEC] = fat

def put32(cluster, data):
    sec = 1 + 2 * cluster
    img[sec*SEC : sec*SEC+len(data)] = data

root1 = bytearray()                          # root cluster 2 (sectors 5-6)
root1 += dirent("TRACK01 WAV", 0x20, 3, len(t1))
root1 += skip_entries()
root1 += dirent("TRACK02 WAV", 0x20, 5, len(t2))
while len(root1) < 2 * SEC:                  # fill with deleted entries so
    d = dirent("FILLER  XXX", 0x20, 9, 1)    # the walk continues to cluster 8
    d[0] = 0xE5
    root1 += d
put32(2, root1)

root2 = bytearray(32)                        # root cluster 8: end marker
root2 += dirent("JUNKJUNKWAV", 0x20, 6, 12345)
put32(8, root2)

put32(3, t1[0:1024]); put32(4, t1[1024:])
put32(5, t2[0:1024]); put32(7, t2[1024:])
write_memh(img, "fat32.memh")
print(f"TRACK01.WAV {len(t1)} B | TRACK02.WAV {len(t2)} B (both images)")

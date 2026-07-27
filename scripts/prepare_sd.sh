#!/bin/sh
# Convert audio files to the exact WAV format the FPGA plays — 16-bit PCM,
# mono, 32000 Hz, canonical 44-byte header — name them TRACK01.WAV.. and
# copy to the SD card (or to tracks/sd/ if no card path given).
#
# Usage: scripts/prepare_sd.sh [/Volumes/YOUR_SD_CARD] [input files...]
#        (default inputs: tracks/*.ogg tracks/*.mp3 tracks/*.wav)
#
# Card notes:
#  - format the card FAT32 (or FAT16); exFAT will NOT work
#  - the FPGA plays root-directory *.WAV files, up to 16 tracks,
#    in directory order
set -eu

HERE="$(dirname "$0")"
TRACKS="$HERE/../tracks"

DEST="$TRACKS/sd"
case "${1:-}" in
    /*) DEST="$1"; shift ;;
esac

command -v ffmpeg >/dev/null 2>&1 || {
    echo "error: ffmpeg not found (brew install ffmpeg)" >&2; exit 1; }

if [ "$#" -gt 0 ]; then
    set -- "$@"
else
    set -- "$TRACKS"/*.ogg "$TRACKS"/*.mp3 "$TRACKS"/*.wav
fi

mkdir -p "$DEST"
n=0
for src in "$@"; do
    [ -f "$src" ] || continue
    n=$((n + 1))
    if [ "$n" -gt 16 ]; then
        echo "warning: FPGA playlist holds 16 tracks; skipping the rest" >&2
        break
    fi
    out=$(printf "%s/TRACK%02d.WAV" "$DEST" "$n")
    echo "[$n] $src -> $out"
    # -map_metadata -1 -fflags +bitexact: no LIST/INFO chunks -> canonical
    # 44-byte header, which is what the FPGA's wav_parser expects
    ffmpeg -loglevel error -y -i "$src" \
        -ac 1 -ar 32000 -c:a pcm_s16le \
        -map_metadata -1 -fflags +bitexact \
        "$out"
    # verify the header really is canonical
    python3 - "$out" <<'EOF'
import sys, struct
p = sys.argv[1]
h = open(p, "rb").read(44)
ok = (h[0:4] == b"RIFF" and h[8:12] == b"WAVE" and h[12:16] == b"fmt "
      and struct.unpack("<H", h[20:22])[0] == 1      # PCM
      and struct.unpack("<H", h[22:24])[0] == 1      # mono
      and struct.unpack("<I", h[24:28])[0] == 32000  # rate
      and struct.unpack("<H", h[34:36])[0] == 16     # bits
      and h[36:40] == b"data")                       # canonical: data at 36
if not ok:
    sys.exit(f"{p}: header is not canonical 44-byte PCM WAV")
print(f"    ok: {p}")
EOF
done

[ "$n" -gt 0 ] || { echo "no input files found in $TRACKS" >&2; exit 1; }

[ -f "$TRACKS/ATTRIBUTION.md" ] && cp "$TRACKS/ATTRIBUTION.md" "$DEST/" || true

# strip macOS AppleDouble junk: "._TRACK01.WAV" would 8.3-shorten to a
# *.WAV name and show up in the FPGA playlist as a garbage track
rm -f "$DEST"/._* 2>/dev/null || true

echo "done: $n track(s) in $DEST"
case "$DEST" in
    /Volumes/*) echo "eject the card safely before removing it" ;;
    *) echo "now copy $DEST/* to the root of a FAT32/FAT16 SD card" ;;
esac

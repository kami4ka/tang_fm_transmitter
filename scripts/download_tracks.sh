#!/bin/sh
# Download a few Creative Commons (CC-BY) music tracks by Kevin MacLeod
# (incompetech.com) from the Internet Archive collection mirror, into
# tracks/. Writes tracks/ATTRIBUTION.md — keep it with the music: the
# CC-BY license requires attribution.
#
# Usage: scripts/download_tracks.sh [count]      (default 4)
set -eu

COUNT="${1:-4}"
ITEM="Incompetech"
DIR="$(dirname "$0")/../tracks"
mkdir -p "$DIR"

echo "Querying archive.org metadata for item '$ITEM'..."
FILES=$(curl -fsSL "https://archive.org/metadata/$ITEM" | python3 -c '
import json, sys
meta = json.load(sys.stdin)
names = [f["name"] for f in meta["files"]
         if f["name"].lower().endswith((".ogg", ".mp3"))]
# one file per song, preferring the smaller .ogg
names.sort(key=lambda n: (n.rsplit("/", 1)[-1].rsplit(".", 1)[0],
                          not n.lower().endswith(".ogg")))
seen = set()
for n in names:
    stem = n.rsplit("/", 1)[-1].rsplit(".", 1)[0]
    if stem not in seen:
        seen.add(stem)
        print(n)
')

echo "$FILES" | head -n "$COUNT" | while IFS= read -r f; do
    [ -n "$f" ] || continue
    out="$DIR/$(basename "$f")"
    if [ -f "$out" ]; then
        echo "already have: $out"
    else
        echo "downloading: $f"
        # archive.org download URLs need the file name URL-encoded
        enc=$(python3 -c "import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1]))" "$f")
        curl -fSL --retry 3 -o "$out" "https://archive.org/download/$ITEM/$enc"
    fi
done

cat > "$DIR/ATTRIBUTION.md" <<'EOF'
# Music attribution

The audio tracks in this directory are by **Kevin MacLeod (incompetech.com)**,
licensed under **Creative Commons: By Attribution** —
https://creativecommons.org/licenses/by/4.0/

Downloaded from the Internet Archive collection:
https://archive.org/details/Incompetech

When redistributing or broadcasting, keep this attribution:
"Music: Kevin MacLeod (incompetech.com), Licensed under Creative Commons:
By Attribution"
EOF

echo "done. Files in $DIR — run scripts/prepare_sd.sh next."

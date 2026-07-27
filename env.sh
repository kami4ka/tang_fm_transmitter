# Source this file to put the open-source Gowin toolchain on PATH.
# Copy to env.local.sh (gitignored) and adjust paths for your machine.
#
#   source env.sh          # or: source env.local.sh
#   make doctor            # verify tool versions + board detection

OSS_CAD_SUITE="${OSS_CAD_SUITE:-$HOME/tools/oss-cad-suite}"
OPENFPGALOADER_BIN="${OPENFPGALOADER_BIN:-$HOME/tools/openFPGALoader-1.1.1/bin}"

export PATH="$OPENFPGALOADER_BIN:$OSS_CAD_SUITE/bin:$PATH"

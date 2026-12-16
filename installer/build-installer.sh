#!/usr/bin/env bash
# Builds the Windows installer: installer/out/Doom3BFGVR_Fully_Possessed_<version>_Setup.exe
#
# Usage (Git Bash):  installer/build-installer.sh [version]
#   version defaults to `git describe --tags --always --dirty`.
#
# Inputs (override with environment variables):
#   EXE_PATH      built game exe                (default: build-ninja/Doom3BFGVR.exe)
#   OPENVR_DLL    openvr_api.dll                (default: build-ninja/openvr_api.dll)
#   FFMPEG_DIR    folder with the ffmpeg 4.x DLLs avcodec-58, avformat-58, avutil-56,
#                 swresample-3, swscale-5       (default: installer/cache/ffmpeg)
#                 The repo only has the import libs (see issue #379). If the folder is
#                 empty, set GAME_DIR to an existing mod install to copy them from there.
#   VCREDIST_MIN_MINOR  minimum VC++ runtime 14.x minor version (default: 52, VS 2026)
#   MAKENSIS      path to makensis.exe          (default: D:/Program Files (x86)/NSIS)
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
VERSION=${1:-$(git -C "$ROOT" describe --tags --always --dirty)}
EXE_PATH=${EXE_PATH:-$ROOT/build-ninja/Doom3BFGVR.exe}
OPENVR_DLL=${OPENVR_DLL:-$ROOT/build-ninja/openvr_api.dll}
FFMPEG_DIR=${FFMPEG_DIR:-$ROOT/installer/cache/ffmpeg}
VCREDIST=$ROOT/installer/cache/vc_redist.x64.exe
VCREDIST_MIN_MINOR=${VCREDIST_MIN_MINOR:-52}
MAKENSIS=${MAKENSIS:-}
if [ -z "$MAKENSIS" ]; then
	for m in "/d/Program Files (x86)/NSIS/makensis.exe" "/c/Program Files (x86)/NSIS/makensis.exe"; do
		if [ -x "$m" ]; then MAKENSIS=$m; break; fi
	done
fi
[ -n "$MAKENSIS" ] || { echo "makensis.exe not found (winget install NSIS.NSIS, or set MAKENSIS)"; exit 1; }

FFMPEG_DLLS="avcodec-58.dll avformat-58.dll avutil-56.dll swresample-3.dll swscale-5.dll"
mkdir -p "$FFMPEG_DIR" "$ROOT/installer/out"
for d in $FFMPEG_DLLS; do
	if [ ! -f "$FFMPEG_DIR/$d" ]; then
		if [ -n "${GAME_DIR:-}" ] && [ -f "$GAME_DIR/$d" ]; then
			cp "$GAME_DIR/$d" "$FFMPEG_DIR/"
		else
			echo "missing $FFMPEG_DIR/$d (set GAME_DIR to a folder that has it)"; exit 1
		fi
	fi
done

if [ ! -f "$VCREDIST" ]; then
	echo "downloading the Visual C++ runtime installer..."
	curl -fL --retry 3 -o "$VCREDIST" "https://aka.ms/vc14/vc_redist.x64.exe"
fi

for f in "$EXE_PATH" "$OPENVR_DLL"; do
	[ -f "$f" ] || { echo "missing $f (build the game first)"; exit 1; }
done

# Identity of the teleport navigation set, so the installer can tell an
# up-to-date install (and skip 1.2 GB) from an outdated one.
AAS_REL="vr_assets/Fully Possessed/maps"
AAS_ID=$(git -C "$ROOT" rev-parse "HEAD:$AAS_REL")
git -C "$ROOT" diff --quiet HEAD -- "$AAS_REL" || AAS_ID="$AAS_ID-dirty"
AAS_FILES=$(find "$ROOT/$AAS_REL" -type f | wc -l)
AAS_KB=$(( $(du -sb "$ROOT/$AAS_REL" | cut -f1) / 1024 ))

win() { cygpath -w "$1"; }
OUT_FILE="$ROOT/installer/out/Doom3BFGVR_Fully_Possessed_${VERSION}_Setup.exe"
EXTRA=()
# FAST=1: no teleport navigation payload (~1 min build), to test the pages only.
if [ "${FAST:-0}" = 1 ]; then
	EXTRA+=("-DSKIP_AAS_PAYLOAD")
	OUT_FILE="$ROOT/installer/out/Doom3BFGVR_Fully_Possessed_${VERSION}_Setup-FAST-TEST.exe"
fi

"$MAKENSIS" -V3 -INPUTCHARSET UTF8 "${EXTRA[@]}" \
	"-DAAS_ID=$AAS_ID" "-DAAS_FILES=$AAS_FILES" "-DAAS_KB=$AAS_KB" \
	"-DVERSION=$VERSION" \
	"-DROOT=$(win "$ROOT")" \
	"-DEXE_PATH=$(win "$EXE_PATH")" \
	"-DOPENVR_DLL=$(win "$OPENVR_DLL")" \
	"-DFFMPEG_DIR=$(win "$FFMPEG_DIR")" \
	"-DVCREDIST_PATH=$(win "$VCREDIST")" \
	"-DVCREDIST_MIN_MINOR=$VCREDIST_MIN_MINOR" \
	"-DOUT_FILE=$(win "$OUT_FILE")" \
	"$(win "$ROOT/installer/Doom3BFGVR.nsi")"

echo
echo "Installer: $OUT_FILE"
sha256sum "$OUT_FILE"

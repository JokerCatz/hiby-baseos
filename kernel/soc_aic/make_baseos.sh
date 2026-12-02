#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# The whole BaseOS image with the mended audio driver:
#   make_baseos.sh <base .upt> <mended soc_aic.ko> <out.upt>
# The tested base is hiby-mods v1.5, r3proii-v1.5-hmod.upt (../../README.md).
#
# Three steps, each checked by its own script: the base image plus base/overlay
# (tools/build_image.sh), the loader that loads the audio modules after /usr/data is mounted
# (loader/make_image.sh), and the module (make_fixed_image.sh). The module comes from build.sh.
# **tools/build_image.sh alone builds an image without the fix.**
set -euo pipefail
STOCK=$(realpath "$1"); MOD=$(realpath "$2"); OUT=$(realpath -m "$3"); HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/../.." && pwd)
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
echo "### 1/3 stock + base/overlay";   "$REPO/tools/build_image.sh" "$STOCK" "$W/base.upt"
echo "### 2/3 the loader";             "$HERE/loader/make_image.sh" "$W/base.upt" "$W/loader.upt"
echo "### 3/3 the mended module";      "$HERE/make_fixed_image.sh" "$W/loader.upt" "$MOD" "$OUT"

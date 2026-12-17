#!/bin/sh
# Copyright (c) 2025 Core Devices LLC
# SPDX-License-Identifier: Apache-2.0

set -e

if [ -z "$1" ]; then
	echo "Usage: $0 /path/to/SiFli_SDK" >&2
	exit 1
fi

SIFLI_SDK=$(CDPATH= cd -- "$1" && pwd)
SIFLI_REV=$(git -C "$SIFLI_SDK" rev-parse HEAD)
CHIPS="sf32lb52x sf32lb57x"
IPC_QUEUE="$SIFLI_SDK/middleware/ipc_queue"
BT_PATCH_52X="$SIFLI_SDK/middleware/bluetooth/patch/sf32lb52"

# Resolve the SDK path before switching to the destination repository.
CDPATH= cd -- "$(dirname -- "$0")"

require_dir() {
	if [ ! -d "$1" ]; then
		echo "Missing directory: $1" >&2
		exit 1
	fi
}

require_file() {
	if [ ! -f "$1" ]; then
		echo "Missing file: $1" >&2
		exit 1
	fi
}

# Verify the source layout before deleting the existing imports.
require_file README.md
require_dir "$SIFLI_SDK/drivers/Include"
require_dir "$SIFLI_SDK/drivers/hal"
require_dir "$SIFLI_SDK/drivers/cmsis/Include"
require_dir "$IPC_QUEUE/common"
require_file "$SIFLI_SDK/middleware/include/sf_type.h"
require_file "$SIFLI_SDK/external/CMSIS/Include/core_mstar.h"
for file in "$IPC_QUEUE/include/"*.h "$BT_PATCH_52X/"*.c; do
	require_file "$file"
done
for chip in $CHIPS; do
	require_dir "$SIFLI_SDK/drivers/ll/$chip"
	for file in "$SIFLI_SDK/drivers/ll/$chip/"*.h; do
		require_file "$file"
	done
	require_dir "$SIFLI_SDK/drivers/cmsis/$chip"
	require_dir "$IPC_QUEUE/porting/$chip/hcpu"
done

# Refresh the imported files without deleting other chip series.
rm -rf hal cmsis/Include ipc_queue/common
mkdir -p hal ll ipc_queue cmsis

# Shared HAL drivers, IPC files and CMSIS headers
cp -r "$SIFLI_SDK/drivers/Include" hal/include
cp -r "$SIFLI_SDK/drivers/hal" hal/src
rm -f hal/src/SConscript hal/src/*.sym

cp -r "$IPC_QUEUE/common" ipc_queue/common
cp "$IPC_QUEUE/include/"*.h "$SIFLI_SDK/middleware/include/sf_type.h" ipc_queue/common
rm -f ipc_queue/common/SConscript

cp -r "$SIFLI_SDK/drivers/cmsis/Include" cmsis/
cp "$SIFLI_SDK/external/CMSIS/Include/core_mstar.h" cmsis/Include

# Import each series' LL headers, HCPU IPC port and CMSIS files.
for chip in $CHIPS; do
	rm -rf "ll/$chip" "ipc_queue/$chip" "cmsis/$chip"
	mkdir "ll/$chip"
	cp "$SIFLI_SDK/drivers/ll/$chip/"*.h "ll/$chip"
	cp -r "$IPC_QUEUE/porting/$chip/hcpu" "ipc_queue/$chip"
	cp -r "$SIFLI_SDK/drivers/cmsis/$chip" "cmsis/$chip"

	rm -f "ipc_queue/$chip/SConscript"

	# The SDK only provides a separate Bluetooth installer for SF32LB52x.
	if [ "$chip" = sf32lb52x ]; then
		cp "$BT_PATCH_52X/"*.c "cmsis/$chip"
	fi
	rm -f "ll/$chip/ll_gpio_ex.h"

	# Exclude binary blobs, test helpers and SDK-specific build files.
	rm -rf \
		"cmsis/$chip/ad9364.h" \
		"cmsis/$chip/ble_rf_fulcal_ad9364.c" \
		"cmsis/$chip/SConscript" \
		"cmsis/$chip/lcpu_patch.c" \
		"cmsis/$chip/lcpu_patch_rev_b.c" \
		"cmsis/$chip/spi_tst_drv.c" \
		"cmsis/$chip/spi_tst_drv.h" \
		"cmsis/$chip/Templates/arm" \
		"cmsis/$chip/Templates/gcc" \
		"cmsis/$chip/Templates/iar"
done

# Update revision file
sed -i.bak "s/[a-z0-9]\{40\}/$SIFLI_REV/g" README.md
rm README.md.bak

echo "HAL updated successfully to revision $SIFLI_REV"

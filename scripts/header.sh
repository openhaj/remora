#!/bin/sh
# scripts/header.sh - add a license header to a source file.
#
# Usage:
#   remora/scripts/header.sh <file>
#
# Project name, license and author are those of the repository the file is
# in, submodules included (see scripts/project.sh).

set -e

FILE="$1"

if [ -z "$FILE" ]; then
    echo "Usage: $0 <file>"
    exit 1
fi

if [ ! -f "$FILE" ]; then
    echo "Error: file '$FILE' does not exist"
    exit 1
fi

. "$(dirname "$0")/project.sh"

if ! project_load "$FILE"; then
    echo "$FILE: skipped, its repository has no config.mk"
    exit 0
fi

YEAR=$(date '+%Y')
DATE=$(date '+%Y/%m/%d %H:%M:%S')
FILENAME=$(basename "$FILE")

# Skip if already has a header
if head -5 "$FILE" | grep -q "SPDX-License-Identifier"; then
    echo "$FILE: already has a header"
    exit 0
fi

# File type
case "$FILE" in
    *.c|*.h|*.hpp|*.cpp|*.inl)
        # C/C++ source / header: license + doxygen
        cat > "$FILE.new" << EOF
/*
 * SPDX-License-Identifier: $LICENSE_SPDX
 * Copyright (C) $YEAR $AUTHOR_NAME <$AUTHOR_EMAIL>
 *
 * This file is part of $PROJECT_NAME.
 * See LICENSE for the full license text.
 */

/**
 * @file $FILENAME
 * @brief TODO: brief description.
 * @Created: $DATE by $AUTHOR_NAME
 * @Updated: $DATE by $AUTHOR_NAME
 *
 * TODO: description.
 */

EOF
        ;;
    *.S|*.s|*.asm)
        # Assembly: license only
        cat > "$FILE.new" << EOF
/*
 * SPDX-License-Identifier: $LICENSE_SPDX
 * Copyright (C) $YEAR $AUTHOR_NAME <$AUTHOR_EMAIL>
 *
 * This file is part of $PROJECT_NAME.
 * See LICENSE for the full license text.
 */

EOF
        ;;
    *)
        echo "Error: unsupported file type: $FILE"
        exit 1
        ;;
esac

cat "$FILE" >> "$FILE.new"
mv "$FILE.new" "$FILE"

echo "$FILE: header added"

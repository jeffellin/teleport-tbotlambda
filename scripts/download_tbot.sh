#!/bin/bash
# Downloads Teleport tbot binary for AWS Lambda (Linux x86_64)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
BIN_DIR="$PROJECT_ROOT/bin"

# Teleport version (update as needed)
TELEPORT_VERSION="${TELEPORT_VERSION:-17.7.6}"
ARCH="linux-amd64"

# Create bin directory
mkdir -p "$BIN_DIR"

# Download URL
DOWNLOAD_URL="https://cdn.teleport.dev/teleport-v${TELEPORT_VERSION}-${ARCH}-bin.tar.gz"

echo "Downloading Teleport v${TELEPORT_VERSION} for ${ARCH}..."
curl -L -o "/tmp/teleport.tar.gz" "$DOWNLOAD_URL"

echo "Extracting tbot binary..."
tar -xzf "/tmp/teleport.tar.gz" -C "/tmp" teleport/tbot

echo "Moving to bin directory..."
mv "/tmp/teleport/tbot" "$BIN_DIR/tbot"
chmod +x "$BIN_DIR/tbot"

# Cleanup
rm -rf "/tmp/teleport.tar.gz" "/tmp/teleport"

echo "tbot binary ready at: $BIN_DIR/tbot"
"$BIN_DIR/tbot" version

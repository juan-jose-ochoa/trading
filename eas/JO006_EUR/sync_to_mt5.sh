#!/bin/bash

# Sync JO006_EUR EA to MT5 directory

SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MT5_DIR="$HOME/.wine/drive_c/Program Files/MetaTrader 5/MQL5/Experts/JO006_EUR"

echo "=== JO006_EUR Sync to MT5 ==="
echo "Repository: $SOURCE_DIR"
echo "MT5 Target: $MT5_DIR"
echo ""

# Create MT5 directory if it doesn't exist
mkdir -p "$MT5_DIR/include"

# Copy main EA file
echo "Copying JO006_EUR_MT5.mq5..."
cp "$SOURCE_DIR/JO006_EUR_MT5.mq5" "$MT5_DIR/"

# Copy include files
echo "Copying include files..."
cp "$SOURCE_DIR/include/"*.mqh "$MT5_DIR/include/"

echo ""
echo "=== Sync Complete ==="
echo "Files copied:"
ls -lh "$MT5_DIR/JO006_EUR_MT5.mq5"
echo "total $(du -sh "$MT5_DIR/include" | cut -f1)"
ls -lh "$MT5_DIR/include/"

echo ""
echo "Ready to compile in MT5!"
echo ""
echo "Next steps:"
echo "  1. Open MT5 MetaEditor"
echo "  2. Open JO006_EUR_MT5.mq5"
echo "  3. Press F7 to compile"
echo "  4. Attach to EURUSD M5 chart and test"

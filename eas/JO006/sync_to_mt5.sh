#!/bin/bash
#
# sync_to_mt5.sh - Sync JO006 files from repository to MT5 directory
#
# Purpose:
#   This script copies all JO006 EA files from the development repository
#   to the MT5 installation directory for compilation and testing.
#
# Usage:
#   ./sync_to_mt5.sh
#
# Development Workflow:
#   1. Edit code in /home/jochoa/trading/eas/JO006/ (this repository)
#   2. Run this script to sync to MT5 directory
#   3. Compile in MT5 MetaEditor (F7)
#   4. Test on chart
#
# IMPORTANT:
#   - ALWAYS work in the repository, NEVER edit files in .wine directory
#   - The .wine directory is ONLY for compilation by MT5
#   - This ensures git tracks all changes and maintains version control
#

set -e  # Exit immediately if any command fails

# Source: Development repository (where we edit code)
REPO_DIR="/home/jochoa/trading/eas/JO006"

# Target: MT5 installation directory (where MT5 compiles from)
MT5_DIR="/home/jochoa/.wine/drive_c/Program Files/MetaTrader 5/MQL5/Experts/JO006"

echo "=== JO006 Sync to MT5 ==="
echo "Repository: $REPO_DIR"
echo "MT5 Target: $MT5_DIR"
echo ""

# Create target directory structure if it doesn't exist
mkdir -p "$MT5_DIR/include"

# Copy main EA file (entry point for MT5)
echo "Copying JO006_MT5.mq5..."
cp "$REPO_DIR/JO006_MT5.mq5" "$MT5_DIR/"

# Copy all include files (modular components)
echo "Copying include files..."
cp "$REPO_DIR/include/Config.mqh" "$MT5_DIR/include/"
cp "$REPO_DIR/include/ScalpSignals.mqh" "$MT5_DIR/include/"
cp "$REPO_DIR/include/ATRCalculator.mqh" "$MT5_DIR/include/"
cp "$REPO_DIR/include/TimeFilter.mqh" "$MT5_DIR/include/"
cp "$REPO_DIR/include/PositionManager.mqh" "$MT5_DIR/include/"
cp "$REPO_DIR/include/InfoBox.mqh" "$MT5_DIR/include/"

echo ""
echo "=== Sync Complete ==="
echo "Files copied:"
ls -lh "$MT5_DIR/JO006_MT5.mq5"
ls -lh "$MT5_DIR/include/"
echo ""
echo "Ready to compile in MT5!"
echo ""
echo "Next steps:"
echo "  1. Open MT5 MetaEditor"
echo "  2. Open JO006_MT5.mq5"
echo "  3. Press F7 to compile"
echo "  4. Attach to chart and test"

# JO005 - Zone-Based Grid Trading EA

## Overview

JO005 is a zone-based grid trading Expert Advisor that uses triangular potential profit zones to manage positions. Unlike JO004 which uses retrace and trending modes, JO005 implements a simpler mathematical approach based on the potential profit curve.

## Key Differences from JO004

### Removed Features:
- ❌ Retrace-based closing (no RetracePrice parameter)
- ❌ Trending mode (no TrendingManager)
- ❌ Volatility filtering (no FilterVolatility parameter)
- ❌ Slow MA (only uses Fast and SuperFast MAs)
- ❌ ask50PctMoreOnTrending multiplier
- ❌ MaxDays grid age limit

### New Features:
- ✅ **7-Zone System**: AAA, AA, A+, A-, B, C, D based on triangular potential
- ✅ **No-Degradation Rule**: Closes grid if zone degrades (except AAA→AA transition)
- ✅ **Incubation Phase**: Grids with < 3 positions have special protection (max 2 downward)
- ✅ **Unlimited Upward Growth**: No limit on positions in profit direction
- ✅ **Asymmetric Grid**: Limited downward (maxRowsDown), unlimited upward
- ✅ **Simplified Entry**: superfast > fast for BUY, superfast < fast for SELL

## Zone System

### Triangular Potential Formula
The potential profit for a grid with `n` positions is calculated as:
```
pp = n × (n+1) / 2 × TP
```

Where:
- `n` = number of positions
- `TP` = target profit per position (rowPrice in currency units)

This represents the maximum profit if all positions close at their take profit level.

### Zone Thresholds

Given `n` positions and normalized balance `b = balance / TP`:

| Zone     | Condition                          | Description                    |
|----------|------------------------------------|---------------------------------|
| **AAA**  | b ≥ n×(n+1)/2                      | Maximum potential reached      |
| **AA**   | n×(n+1)/3 ≤ b < n×(n+1)/2          | High profit (66-100% of pp)    |
| **A+**   | n×(n+4)/6 ≤ b < n×(n+1)/3          | Medium-high profit             |
| **A-**   | n ≤ b < n×(n+4)/6                  | Medium-low profit              |
| **B**    | 0 ≤ b < n                          | Minimal profit                 |
| **C**    | -maxLoss ≤ b < 0                   | Allowed loss                   |
| **D**    | b < -maxLoss                       | PROHIBITED - Excessive loss    |

### No-Degradation Rule

**Mature grids** (≥ 3 positions) close when zone degrades:
- **Allowed**: AAA → AA (transition zone)
- **Not Allowed**: Any other downward zone movement triggers **total grid close**

**Incubation grids** (< 3 positions) have different protection:
- Maximum 2 positions downward
- If limit reached with favorable trend: close most losing position
- If limit reached without trend: close entire grid

## Grid Opening Strategy

### First Position
- Opens when: superfast MA > fast MA (BUY) or superfast MA < fast MA (SELL)
- No slope requirement (simplified from JO004)

### Additional Positions

**Upward (Profit Direction):**
- BUY: Opens when price rises `rowPrice` above highest position
- SELL: Opens when price falls `rowPrice` below lowest position
- **No limit** on upward positions

**Downward (Loss Direction):**
- BUY: Opens when price falls `rowPrice` below lowest position
- SELL: Opens when price rises `rowPrice` above highest position
- **Limited** to `maxRowsDown` parameter (default: 6)

## Input Parameters

### EA Settings
- `MagicNumber`: 1024257 (unique to JO005)
- `MaPeriodsFast`: 12 (fast MA period)
- `MaTimeFrame`: PERIOD_M30 (timeframe for MAs)

### Grid Configuration (BUY and SELL)
- `RowPrice`: Grid spacing in currency units (e.g., 0.05 MXN)
- `MaxRowsDown`: Maximum rows in loss direction (default: 6)

**Note:** Position sizing is fixed at `equity / 100000` (conservative approach)

## Smart ReduceSize

When zone degradation is detected and `ReduceSize = true`:

1. Simulate closing oldest position
2. Calculate new zone with `n-1` positions and `balance + TP`
3. If new zone ≥ old zone: Execute reduce and continue
4. If new zone < old zone: Close entire grid

This can save a grid from being closed by strategically reducing size.

## Examples

### Example 1: AAA Zone
```
Positions: 5
TP: $1.00
Balance: $15.50

Threshold AAA = 5×6/2 = 15.00
Normalized balance = 15.50 / 1.00 = 15.50

Zone: AAA (balance ≥ 15.00)
```

### Example 2: Zone Degradation
```
Previous Zone: AA
Current Zone: A+

Action: Try ReduceSize
- If reduce improves to AA: Continue with 4 positions
- If reduce stays at A+: Close entire grid
```

### Example 3: Unlimited Upward
```
BUY Grid:
- Position 1: 20.000 (first entry)
- Position 2: 20.050 (upward)
- Position 3: 20.100 (upward)
- Position 4: 20.150 (upward)
... (no limit)

MaxRowsDown = 6:
- Position 5: 19.950 (down 1)
- Position 6: 19.900 (down 2)
...
- Position 10: 19.700 (down 6) ← limit reached
```

## Development Workflow

### IMPORTANT: Work Only in Repository

**Development Directory:** `/home/jochoa/trading/eas/JO005/` (THIS REPOSITORY)

**Rules:**
- ✅ **DO**: Make all code changes in the repository
- ❌ **DON'T**: Work directly in `.wine/drive_c/Program Files/MetaTrader 5/`
- ℹ️ **NOTE**: The `.wine` directory is managed by the user for compilation

### Syncing to MT5

After making changes in the repository, sync to MT5:

```bash
cd /home/jochoa/trading/eas/JO005
./sync_to_mt5.sh
```

This script copies all files from repository to MT5 directory for compilation.

## File Structure

```
JO005/
├── JO005_MT5.mq5              # Main EA file (583 lines)
├── include/
│   ├── Config.mqh             # Configuration structures
│   ├── TradeExecutor.mqh      # Order execution
│   ├── ZoneManager.mqh        # Zone-based strategy logic
│   └── InfoBox.mqh            # Chart display manager
├── sync_to_mt5.sh             # Sync script to MT5 directory
└── README.md                  # This file
```

## Independent Design

JO005 is completely independent from JO004:
- Separate folder structure
- Own copies of Config.mqh and TradeExecutor.mqh
- Custom ZoneManager.mqh (not used by JO004)
- Does not use GridManager.mqh or TrendingManager.mqh

Changes to JO005 will not affect JO004 and vice versa.

## Strategy Philosophy

JO005 embraces a mathematical approach:
- Let winning positions run (unlimited upward)
- Limit losing positions (maxRowsDown)
- Use triangular potential to measure grid health
- Close only when potential profit curve degrades
- Simplify entry criteria (momentum-based)

This creates a "profit grid" bias where the EA is designed to capture extended moves in one direction while limiting downside risk.

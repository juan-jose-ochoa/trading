# JO006-Scalper: High-Frequency Scalping EA

**Scalping EA with dynamic SL/TP based on ATR volatility**

## Overview

JO006 is a simple yet effective scalping EA designed for high-frequency trading with:
- **One position at a time** (no complex grid management)
- **Dynamic SL/TP** based on ATR (adapts to market volatility)
- **Conservative 1:1 risk/reward ratio** (~60% win rate target)
- **Time filter** to trade only during optimal liquidity hours
- **Daily statistics** tracking for performance monitoring

## Strategy

### Entry Signals
**BUY when:**
1. MA SuperFast (2) > MA Fast (12) - Uptrend
2. RSI (14) > 50 and < 70 - Bullish momentum, not overbought
3. Close price > MA Fast - Price above trend

**SELL when:**
1. MA SuperFast (2) < MA Fast (12) - Downtrend
2. RSI (14) < 50 and > 30 - Bearish momentum, not oversold
3. Close price < MA Fast - Price below trend

### Risk Management
- **SL:TP Ratio:** 1:1 (configurable)
- **Dynamic sizing:** TP/SL based on ATR(14) for volatility adaptation
- **Min/Max TP:** 0.03-0.15 MXN (configurable for other currencies)
- **Position limit:** One position at a time
- **Time filter:** Trade only 08:00-16:00 server time (optimal liquidity)

### Performance Target
- **Win rate:** ~60% (with 1:1 ratio)
- **Frequency:** 20-40 trades/day on M5
- **Avg profit per trade:** Small but consistent

## Configuration

### Default Parameters
```
MagicNumber: 1024258
Timeframe: M5
MA Fast: 12 periods
RSI: 14 periods
ATR: 14 periods
SL:TP Ratio: 1:1
Min TP: 0.03 MXN
Max TP: 0.15 MXN
Lot Size: 0.01
Trading Hours: 08:00-16:00
```

### Customization
- Adjust `MinTP_Currency` and `MaxTP_Currency` for different quote currencies
- Modify `StartHour`/`EndHour` for your broker's timezone
- Change `SL_to_TP_Ratio` for different risk profiles (1.5 = more aggressive)
- Increase `MAPeriodsFast` for smoother trends (less trades)

## Files Structure

```
JO006/
├── JO006_MT5.mq5                 # Main EA
├── sync_to_mt5.sh                # Sync script
├── README.md                     # This file
└── include/
    ├── Config.mqh                # Data structures
    ├── ScalpSignals.mqh          # Entry logic (MA + RSI)
    ├── ATRCalculator.mqh         # Dynamic SL/TP
    ├── TimeFilter.mqh            # Trading hours filter
    ├── PositionManager.mqh       # Position management
    └── InfoBox.mqh               # Chart display
```

## Development Workflow

1. **Edit code** in `/home/jochoa/trading/eas/JO006/`
2. **Sync to MT5:** `./sync_to_mt5.sh`
3. **Compile** in MT5 MetaEditor (F7)
4. **Test** on chart or Strategy Tester

**IMPORTANT:** Always edit in the repository, NEVER in `.wine` directory.

## InfoBox Display

```
=== JO006 SCALPER ===
Time: 14:35:22 | Session: ACTIVE
ATR: 0.052 | TP: 0.052 | SL: 0.052

SIGNALS:
MA: BULLISH
RSI: 58.3 (BULLISH)
Entry: BUY READY

POSITION:
Type: BUY | Entry: 20.8450
TP: 20.8970 | SL: 20.7930
Profit: +2.15 MXN

STATS TODAY:
Trades: 12 | Win: 8 | Loss: 4
Win Rate: 66.7% | P&L: +0.34 MXN
```

## Advantages vs JO005

| Feature | JO005 (Grid) | JO006 (Scalper) |
|---------|--------------|-----------------|
| Complexity | High | Low |
| Risk | Medium-High | Low |
| Frequency | 5-10/day | 20-40/day |
| Win rate | ~40-50% | ~60% |
| Drawdown | Variable | Fixed (1:1) |
| Timeframe | M30 | M5 |

## Backtesting Tips

- Test on M5 timeframe with tick data quality "Every tick"
- Minimum 3 months of data for meaningful results
- Target metrics:
  - Win rate: >55%
  - Profit factor: >1.2
  - Max drawdown: <5% of balance
- Consider spread costs (scalping is sensitive to spread)

## Known Limitations

- **Spread sensitive:** Requires low spread broker (<2 pips USDMXN)
- **Execution speed:** VPS recommended for optimal fills
- **Commission impact:** High frequency = many commissions
- **Trending markets:** May produce many small losses in strong trends
- **Best for:** Range-bound or mild trending markets

## Version History

- **v1.00** (2025-11-12): Initial release
  - MA + RSI entry signals
  - ATR-based dynamic SL/TP
  - One position at a time
  - Time filter
  - Daily statistics tracking

## Author

Juan José Ochoa - 2025

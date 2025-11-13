# JO006_EUR: EURUSD Scalping EA

**Conservative scalping EA optimized for EURUSD with pip-based TP/SL**

## Overview

JO006_EUR is a EURUSD-specific scalping EA designed for low-spread major pairs with:
- **EMA crossover (7/14)** for trend direction
- **RSI(7)** for momentum filtering
- **Pip-based TP/SL** (8-10 pips conservative range)
- **Tight spread filter** (max 1.5 pips)
- **Optimal trading hours** (07:00-20:00 GMT for European + NY sessions)

## Why EURUSD Instead of USDMXN?

| Aspect | USDMXN | EURUSD |
|--------|---------|---------|
| **Spread** | 2-6 centavos (20-60% of 10c TP) | 0.8-1.5 pips (10-15% of 10 pip TP) |
| **Liquidity** | Low (exotic pair) | Highest globally |
| **Trading hours** | Limited (dead 00:00-03:00) | 24/5 active |
| **Execution** | Slow fills, slippage | Fast fills, minimal slippage |
| **Scalping viability** | ❌ Spread too high | ✅ Ideal for scalping |

**Result:** EURUSD allows profitable scalping with 8-10 pip TP, whereas USDMXN needs 50+ centavos TP to overcome spread.

## Strategy

### Entry Signals

**BUY when:**
1. EMA(7) > EMA(14) - Uptrend
2. RSI(7) between 25-75 - Not extreme
3. Close price > EMA(7) - Price above fast trend

**SELL when:**
1. EMA(7) < EMA(14) - Downtrend
2. RSI(7) between 25-75 - Not extreme
3. Close price < EMA(7) - Price below fast trend

### Risk Management (Pips)
- **SL:TP Ratio:** 1:1 (conservative)
- **TP Range:** 8-10 pips (dynamic based on ATR)
- **Min TP:** 8 pips (2-3x typical spread of 1 pip)
- **Max TP:** 10 pips (conservative for high win rate)
- **Position limit:** One position at a time
- **Spread filter:** Max 1.5 pips (blocks inflated spreads)

### Performance Target
- **Win rate:** ~55-60% (conservative with 1:1 ratio)
- **Frequency:** 15-30 trades/day on M5
- **Avg profit:** 8-10 pips per win
- **Avg loss:** 8-10 pips per loss (1:1 ratio)
- **Net expected:** ~0.5-1 pip per trade after spread

## Configuration

### Default Parameters (EURUSD Optimized)
```
MagicNumber: 1024259
Timeframe: M5
EMA Fast: 7 periods
EMA Slow: 14 periods
RSI: 7 periods (fast response)
ATR: 14 periods (monitoring only)
SL:TP Ratio: 1:1
Min TP: 8.0 pips
Max TP: 10.0 pips
Lot Size: 0.01
Max Spread: 1.5 pips (strict filter)
Trading Hours: 07:00-20:00 GMT
```

### Differences from JO006 (USDMXN)

| Parameter | JO006 (USDMXN) | JO006_EUR (EURUSD) |
|-----------|----------------|-------------------|
| **Symbol** | USDMXN | EURUSD |
| **MA Type** | SMMA | EMA (faster) |
| **MA Periods** | 2/12 | 7/14 (proven for EUR) |
| **RSI** | 14, levels 30/70 | 7, levels 25/75 |
| **TP/SL Units** | Quote currency (MXN) | Pips (0.0001) |
| **TP Range** | 0.06-0.15 MXN | 8-10 pips |
| **Spread Filter** | 3 centavos | 1.5 pips |
| **Trading Hours** | 03:00-23:00 | 07:00-20:00 GMT |
| **Magic Number** | 1024258 | 1024259 |

## Files Structure

```
JO006_EUR/
├── JO006_EUR_MT5.mq5             # Main EA (EURUSD-specific)
├── sync_to_mt5.sh                # Sync script
├── README.md                     # This file
└── include/
    ├── Config.mqh                # Pip-based configuration
    ├── ScalpSignals.mqh          # EMA(7/14) + RSI(7) logic
    ├── ATRCalculator.mqh         # Pip-based SL/TP calculation
    ├── TimeFilter.mqh            # GMT session filter
    ├── PositionManager.mqh       # Single position management
    └── InfoBox.mqh               # Pip-based display
```

## Development Workflow

1. **Edit code** in `/home/jochoa/trading/eas/JO006_EUR/`
2. **Sync to MT5:** `./sync_to_mt5.sh`
3. **Compile** in MT5 MetaEditor (F7)
4. **Test** on EURUSD M5 chart

**IMPORTANT:** Always edit in the repository, NEVER in `.wine` directory.

## InfoBox Display (Pips)

```
=== JO006_EUR EURUSD ===
Server: 14:35:22 GMT+0 | ACTIVE
ATR: 28.5 pips (OK) | TP: 9.2 | SL: 9.2
Spread: 0.9 pips (OK)

SIGNALS:
EMA: BULLISH (7>14)
RSI(7): 58.3 (BULLISH)
Entry: BUY READY

POSITION:
Type: BUY | Entry: 1.08450
TP: 1.08540 (+9.0 pips) | SL: 1.08360 (-9.0 pips)
Profit: +2.15 USD

STATS TODAY:
Trades: 18 | Win: 11 | Loss: 7
Win Rate: 61.1% | P&L: +5.40 USD
```

## Broker Requirements

### Essential
- ✅ **Low spread:** <1.5 pips on EURUSD (preferably <1.0)
- ✅ **Fast execution:** <100ms (VPS near broker recommended)
- ✅ **Scalping allowed:** Verify broker permits high-frequency trading
- ✅ **No stop level restrictions:** Or at least <10 points

### Recommended
- Commission-based pricing better than markup spread
- ECN/STP execution (no dealing desk)
- VPS in same datacenter as broker
- Tick data quality for backtesting

## Backtesting Tips

### Settings
- **Timeframe:** M5
- **Data quality:** Every tick (highest quality)
- **Period:** Minimum 6 months for statistical significance
- **Spread:** Model real spread (~1.0 pips) or use broker's historical spread

### Target Metrics (Conservative)
- **Win rate:** >55%
- **Profit factor:** >1.2
- **Max drawdown:** <5% of balance
- **Recovery factor:** >3.0
- **Sharpe ratio:** >0.8

### Red Flags
- ❌ Win rate <50% with 1:1 ratio (strategy failing)
- ❌ Profit factor <1.0 (losing after costs)
- ❌ Max drawdown >10% (too risky)
- ❌ Long losing streaks (>10 consecutive losses)

## Advantages vs Disadvantages

### Advantages ✅
- **Low spread:** 0.8-1.5 pips vs 2-6c on USDMXN
- **High liquidity:** Best fills, minimal slippage
- **24h markets:** Can trade European + NY sessions
- **Proven signals:** EMA(7/14) well-tested on EURUSD M5
- **Simple:** One position, clear rules

### Disadvantages ❌
- **Commission sensitive:** Many trades = many commissions
- **VPS recommended:** Needs fast execution
- **Requires discipline:** Must respect spread filter
- **Not for all brokers:** Some prohibit scalping
- **Limited profit per trade:** 8-10 pips small (need volume)

## Common Issues & Solutions

### Issue: Too many "invalid stops"
**Cause:** Broker has minimum stop level >10 points
**Solution:** Increase MinTP_Pips to 12-15 or find broker with no restrictions

### Issue: Win rate <50%
**Cause:** Spread too high or poor timing
**Solution:** Verify spread <1.5 pips, adjust trading hours to European session

### Issue: Too few trades
**Cause:** Filters too strict
**Solution:** Relax MaxSpread_Pips to 2.0 or extend trading hours

### Issue: Profits eaten by spread
**Cause:** Spread >2 pips
**Solution:** Change broker - EURUSD should be <1.5 pips

## Version History

- **v1.00** (2025-11-12): Initial EURUSD release
  - EMA(7/14) crossover signals
  - RSI(7) momentum filter (25/75 levels)
  - Pip-based TP/SL (8-10 pips)
  - Spread filter (max 1.5 pips)
  - GMT session filter (07:00-20:00)
  - Broker stop level compliance

## Migration from JO006 (USDMXN)

If migrating from JO006:
1. **Different symbol:** Attach to EURUSD chart, not USDMXN
2. **Different units:** Pips (0.0001) not MXN centavos
3. **Tighter spread:** 1.5 pips vs 3 centavos
4. **Different hours:** 07:00-20:00 GMT optimal for EUR
5. **Lower TP/SL:** 8-10 pips vs 6-15 centavos (but better ratio to spread)

## Author

Juan José Ochoa - 2025

---

**Note:** This EA is specifically optimized for EURUSD. For other major pairs (GBPUSD, USDJPY), parameters may need adjustment. USDMXN should use swing trading strategy (higher timeframe, larger TP) due to high spreads.

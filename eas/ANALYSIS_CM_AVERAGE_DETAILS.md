# CM_AVERAGE Close Method Analysis

## Summary
The CM_AVERAGE close method is implemented in the main EA file (`JO004_MT5.mq5`) and is designed to close ALL positions in a grid when:
1. The profit close method is set to CM_AVERAGE
2. There are enough positions/orders to trigger (> closeAverageTrades, default = 1)
3. The grid balance exceeds the expected profit threshold

## Implementation Details

### Location: `/home/jochoa/trading/eas/JO004_MT5.mq5` (Lines 274-302)

```mql5
// BUY GRID
if (g_buyConfig.profitCloseMethod == CM_AVERAGE &&
    (g_buyState.positions + g_buyState.pendingOrders) > g_config.closeAverageTrades) {

    if (g_buyState.balance > g_buyState.expectedGridProfit) {
        if (g_trendingManager.ShouldEnterTrending(DIR_BUY, g_buyState, g_trendData)) {
            g_trendingManager.SetTrending(TR_BUY, g_trendData);
            Print("Entered BUY trending mode");
        } else {
            g_executor.CloseAllPositions(DIR_BUY, g_config.closeSkipLessProfitable, g_buyState.targetProfit);
            g_executor.DeleteAllPendingOrders(DIR_BUY);
            Print("Closed BUY grid with profit: ", g_buyState.balance);
        }
    }
}
```

### Execution Flow

The CM_AVERAGE logic is in `ProcessNormalMode()` (lines 257-303) which runs every tick when NOT in trending mode:

1. **Calculate expectedGridProfit**: 
   - `targetProfit * positions * (1.5 if 50% more on trending else 1.0)`
   - Lines 259-271

2. **Check Trigger Conditions**:
   - `profitCloseMethod == CM_AVERAGE` (configured via input parameters)
   - `(positions + pendingOrders) > closeAverageTrades` (default: 1)
   - `balance > expectedGridProfit` (actual profit exceeds expected)
   - Lines 274-290

3. **Execute Action**:
   - Try to enter trending mode first (if conditions met)
   - OR close ALL positions + delete ALL pending orders
   - Lines 277-299

### Configuration

From `Config.mqh`:
```mql5
enum CloseMethod {
    CM_EACH,     // Close individually (not implemented)
    CM_AVERAGE   // Close all at once when balance threshold reached
};

class EAConfig {
    int closeAverageTrades = 1;  // Minimum positions to trigger
}
```

### Input Parameters

From `JO004_MT5.mq5` (lines 36-48):
```mql5
input CloseMethod BuyProfitCloseMethod = CM_AVERAGE;   // Default: enabled
input CloseMethod SellProfitCloseMethod = CM_AVERAGE;  // Default: enabled
```

## Retrace Logic

### Location: `/home/jochoa/trading/eas/include/GridManager.mqh` (Lines 378-403)

The retrace logic is SEPARATE from CM_AVERAGE and runs independently:

```mql5
// Check for profitable closes on retrace (ALWAYS active)
bool hasRetrace = CheckRetrace(dir, config.retracePips);

if (hasRetrace) {
    // Close individual positions that meet TP targets
    for (i = PositionsTotal() - 1; i >= 0; i--) {
        double pips = (dir == DIR_BUY) ?
            priceToPips(closePrice - openPrice) :
            priceToPips(openPrice - closePrice);

        if (pips >= config.takeProfitPips) {
            ulong ticket = PositionGetInteger(POSITION_TICKET);
            m_executor.ClosePosition(ticket);  // Close individual position
        }
    }
}
```

### Retrace Detection (Lines 409-430)

```mql5
bool CheckRetrace(Direction dir, double retracePips) {
    double current = (dir == DIR_BUY) ?
        SymbolInfoDouble(_Symbol, SYMBOL_BID) :
        SymbolInfoDouble(_Symbol, SYMBOL_ASK);

    double extreme = current;
    
    // Find highest/lowest price in history
    for (i = 0; i < BID_HISTORY_SIZE; i++) {
        if (m_bidHistory[i] == 0) continue;
        if (dir == DIR_BUY) {
            if (m_bidHistory[i] > extreme) extreme = m_bidHistory[i];
        } else {
            if (m_bidHistory[i] < extreme) extreme = m_bidHistory[i];
        }
    }

    double movement = MathAbs(priceToPips(extreme - current));
    return movement > retracePips;  // True if price retraced beyond threshold
}
```

## Potential Conflicts

### YES - There IS a conflict between CM_AVERAGE and Retrace Logic

#### Scenario 1: Race Condition
1. **Tick 1**: Retrace detected → Closes individual positions profitably
2. **Tick 1 SAME CALL**: CM_AVERAGE checks and closes ALL remaining positions
3. **Result**: Closing happens twice, but second close may be unnecessary or cause errors

#### Scenario 2: State Inconsistency
1. Grid builds up to 4 positions
2. Retrace logic closes 2 positions (leaving 2)
3. CM_AVERAGE check: `(2 + pendingOrders) > 1` is still TRUE
4. If `balance > expectedGridProfit`: ALL remaining positions close
5. **Result**: Expected to close only at certain balance, but actually closes earlier

#### Scenario 3: Partial Close Before CM_AVERAGE Triggers
1. Grid in normal mode (TR_NONE)
2. Price retraces → retrace logic closes positions A & B individually
3. Same tick: CM_AVERAGE logic may trigger if balance now > expectedGridProfit
4. **Result**: Grid collapses prematurely, defeating the "average" concept

### Why This Matters

The **CM_AVERAGE** method is supposed to:
- Wait for grid to build up (multiple positions)
- Close the ENTIRE grid as an "average" when profit threshold is hit
- Keep positions open longer to accumulate profit

The **Retrace logic** is supposed to:
- Close individual positions that hit TP as price pulls back
- Happen independent of grid profit targets
- Reduce exposure as winning trades come in

**They work against each other:**
- Retrace closes winners → reduces position count → reduces expectedGridProfit
- Reduced expectedGridProfit → easier to trigger CM_AVERAGE → closes grid early
- Grid closes → defeats CM_AVERAGE's purpose of building positions

## Order of Execution (Each Tick)

In `CheckGrid()` (GridManager.mqh, lines 285-404):

1. **Line 289**: UpdateGridMetrics() - counts current positions/orders
2. **Line 379**: CheckRetrace() - detects if price moved back
3. **Lines 381-403**: IF retrace detected → close profitable individual positions
4. **NEXT TICK**: ProcessNormalMode() runs → CM_AVERAGE checks balance and may close all

The issue: **These happen in the same tick**, so CM_AVERAGE sees the grid AFTER retrace has already modified it.

## Questions to Consider

1. **Is CM_AVERAGE needed?** If retrace logic closes winners automatically, why also close on balance?
2. **Should CM_AVERAGE wait for NO retrace?** Could add check: `if (!hasRetrace) { // run CM_AVERAGE }`
3. **Is expectedGridProfit calculation correct?** It uses positions count, but retrace reduces that count
4. **Should there be a "minimum positions" check?** To prevent closing when grid is half-liquidated

## Recommendations

1. **Add explicit check** to prevent CM_AVERAGE and retrace from interfering:
   ```mql5
   // In ProcessNormalMode, add:
   if (g_buyConfig.profitCloseMethod == CM_AVERAGE &&
       (g_buyState.positions + g_buyState.pendingOrders) > g_config.closeAverageTrades &&
       !CheckRetrace(DIR_BUY, g_buyConfig.retracePips)) {  // NEW: Skip if retrace active
       // ... CM_AVERAGE logic
   }
   ```

2. **Log when both trigger**: Add Print statements to track when both mechanisms fire on same tick

3. **Consider alternative**: If retrace is already closing winners, consider using CM_EACH (individual closes) instead of CM_AVERAGE

4. **Update expectedGridProfit**: Recalculate after retrace closes positions, before CM_AVERAGE checks


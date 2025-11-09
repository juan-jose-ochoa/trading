# Quick Reference: CM_AVERAGE vs Retrace Conflict

## TL;DR

YES - Conflict exists. CM_AVERAGE closes ALL positions when it detects profitable balance, while retrace closes individual winners. They interfere with each other.

## Files Involved

| Component | File | Lines |
|-----------|------|-------|
| CM_AVERAGE Logic | JO004_MT5.mq5 | 274-302 |
| CM_AVERAGE Config | Config.mqh | 38-41, 250 |
| Retrace Detection | GridManager.mqh | 409-430 |
| Retrace Closure | GridManager.mqh | 378-403 |

## How They Conflict

```
TICK N:
1. CheckGrid() runs
   - Detects retrace
   - Closes winners (e.g., positions A, B)
   - Reduces position count from 4 to 2
   
2. ProcessNormalMode() runs SAME tick
   - Calculates expectedGridProfit with ORIGINAL count (4)
   - Checks balance > expected (using 4 position math)
   - May close remaining 2 positions
   
RESULT: Grid gets liquidated instead of accumulated
```

## Key Problem Lines

### CM_AVERAGE (JO004_MT5.mq5)
```mql5
Line 274: if (g_buyConfig.profitCloseMethod == CM_AVERAGE &&
Line 275:     (g_buyState.positions + g_buyState.pendingOrders) > g_config.closeAverageTrades) {
Line 282:     g_executor.CloseAllPositions(DIR_BUY, ...)  // <-- ALL positions closed
```

### Retrace (GridManager.mqh)
```mql5
Line 379: bool hasRetrace = CheckRetrace(dir, config.retracePips);
Line 381: if (hasRetrace) {
Line 400:     m_executor.ClosePosition(ticket);  // <-- Individual position closed
```

## The Issue

Both mechanisms can fire on the same tick:
1. Retrace closes position #1, #2 (reduces count)
2. CM_AVERAGE checks with old position count
3. CM_AVERAGE threshold becomes easier to meet
4. Grid collapses prematurely

## Quick Fix

Add this condition to CM_AVERAGE check in `ProcessNormalMode()`:

```mql5
if (g_buyConfig.profitCloseMethod == CM_AVERAGE &&
    (g_buyState.positions + g_buyState.pendingOrders) > g_config.closeAverageTrades &&
    !CheckRetrace(DIR_BUY, g_buyConfig.retracePips)) {  // <-- ADD THIS LINE
    // ... rest of CM_AVERAGE logic
}
```

This prevents CM_AVERAGE from closing when retrace is active.

## Impact Assessment

| Scenario | Likelihood | Impact | Severity |
|----------|-----------|--------|----------|
| Retrace closes winners | HIGH | Reduces position count | MEDIUM |
| CM_AVERAGE triggers after retrace | MEDIUM | May close remaining positions | HIGH |
| Both fire same tick | MEDIUM | Grid liquidates prematurely | CRITICAL |

## What to Monitor

1. Check journal logs for:
   - "Closed BUY grid with profit" (CM_AVERAGE)
   - Retrace closures (individual position closes)
   - Both happening on same bar

2. Compare with expectations:
   - Should grid be fully closed? Or partially?
   - Did retrace close exactly what was expected?
   - Did CM_AVERAGE need to fire?

## Configuration Making It Worse

```mql5
input CloseMethod BuyProfitCloseMethod = CM_AVERAGE;  // Always on
input double BuyRetracePrice = 0.015;                 // Triggers easily
closeAverageTrades = 1;                               // LOW threshold (only 1 position needed)
```

Lower `closeAverageTrades` to 3-4 to require more positions before CM_AVERAGE triggers.

## Related Documents

1. `ANALYSIS_CM_AVERAGE_vs_RETRACE.md` - Full technical analysis
2. `ANALYSIS_CM_AVERAGE_DETAILS.md` - Detailed implementation
3. `ANALYSIS_EXECUTION_FLOW.md` - Execution diagrams

## Action Items

- [ ] Review logs for concurrent closures
- [ ] Implement suggested fix if conflict confirmed
- [ ] Test with modified `closeAverageTrades` value
- [ ] Consider switching to `CM_EACH` method
- [ ] Add logging to track both mechanisms

---

Last Updated: 2025-11-08
Author: Analysis by Claude Code

# Execution Flow Diagram

## Tick-by-Tick Execution Order

```
EVERY TICK (OnTick)
│
├─ UpdateBidHistory()                    [Line 195, JO004_MT5.mq5]
│  └─ Store current BID in rolling history (200 candles)
│
├─ UpdateSignals()                       [Line 198, JO004_MT5.mq5]
│  └─ Calculate MA slopes, trend signals
│
├─ CheckGrid(DIR_BUY, ...)               [Line 225, JO004_MT5.mq5]
│  │
│  ├─ UpdateGridMetrics()                [Line 289, GridManager.mqh]
│  │  └─ Count positions, orders, calculate balance, profit/loss
│  │
│  ├─ CheckRetrace(DIR_BUY, retracePips) [Line 379, GridManager.mqh]
│  │  │
│  │  ├─ Find highest price in 200-candle history
│  │  ├─ Check if retraced beyond threshold
│  │  └─ Return TRUE if price moved back > retracePips
│  │
│  ├─ IF hasRetrace = TRUE               [Line 381, GridManager.mqh]
│  │  │
│  │  └─ FOR each position:
│  │     ├─ Calculate pips profit
│  │     └─ IF pips >= takeProfitPips:
│  │        └─ ClosePosition() <-- INDIVIDUAL CLOSE
│  │
│  ├─ ShouldOpenNewPosition()            [Line 337, GridManager.mqh]
│  │  └─ Open new position if distance > takeProfitPips
│  │
│  └─ ShouldPlacePendingOrder()          [Line 343, GridManager.mqh]
│     └─ Place BUY STOP orders as grid expands downward
│
├─ ProcessNormalMode()                   [Line 212, JO004_MT5.mq5]
│  │
│  ├─ Calculate expectedGridProfit       [Lines 259-271]
│  │  └─ targetProfit × (positions + pendingOrders) × 1.5
│  │
│  ├─ IF profitCloseMethod == CM_AVERAGE [Line 274]
│  │  AND (positions + pendingOrders) > 1 [Line 275]
│  │  AND balance > expectedGridProfit    [Line 277]
│  │  │
│  │  ├─ IF ShouldEnterTrending():
│  │  │  └─ SetTrending(TR_BUY)
│  │  │
│  │  └─ ELSE:
│  │     ├─ CloseAllPositions()          <-- ALL POSITIONS CLOSE
│  │     └─ DeleteAllPendingOrders()     <-- ALL ORDERS DELETE
│  │
│  └─ [SAME for SELL grid]
│
└─ UpdateInfoBox()                       [Line 229, JO004_MT5.mq5]
   └─ Display trading stats on chart
```

## Timeline: Problem Scenario

```
TIME    EVENT                                   STATE
────────────────────────────────────────────────────────────────
T0      Grid builds:                            4 BUY positions
        - Pos A: +50 pips
        - Pos B: +40 pips
        - Pos C: +20 pips
        - Pos D: -10 pips (most recent)
        Balance: +100

T1      Price peaks at 1.0950
        Record in bid history

T2-T50  Price stable                            No change

T51     Price retraces:                         1.0940 (10 pips back)
        CheckRetrace() detects:
        - Extreme: 1.0950
        - Current: 1.0940
        - Movement: 10 pips > retraceThreshold(15)?
        → NO, still holding
        
        RETRACE: FALSE
        CM_AVERAGE check:
        - (4 + 0) > 1? YES
        - 100 > expectedGridProfit(60)?  YES
        → Close all? Check trending first...
           → Not in trending, so YES close all
        
        ✗ PROBLEM: Both active, but not detected yet

T52     Price retraces more:                    1.0935 (15 pips back)
        CheckRetrace() detects:
        - Movement: 15 pips > retraceThreshold(15)?
        → YES, RETRACE TRIGGERED
        
        Retrace logic closes:
        - Closes Pos A (+50 pips)
        - Closes Pos B (+40 pips)
        - Skips Pos C (+20 pips < 30 TP)
        - Skips Pos D (-10 pips)
        
        Grid now: 2 positions
        Balance: 100 (unchanged, winners already taken)
        
        THEN CM_AVERAGE still runs same tick:
        - (2 + 0) > 1? YES
        - Balance(100) > expectedGridProfit(?)?
        
        ✗ PROBLEM: expectedGridProfit was calculated with 4 positions
                   but now only 2 remain. CM_AVERAGE may trigger
                   prematurely because balance doesn't change but
                   position count does!

T53     Grid effectively closed:                0 positions
        Both mechanisms fired on same tick
        Purpose of CM_AVERAGE (wait for multiple
        positions to accumulate) defeated by
        retrace closing winners first
```

## The Conflict Visualized

```
INTENDED BEHAVIOR (CM_AVERAGE alone):

Time      │
          │   Pos1 +50
          │   Pos2 +40  
Profit    │   Pos3 +30
          │   Pos4 +20
          │   Pos5 +10
          │   
          │━━━━━ expectedGridProfit (150)
          │
          └───────────────────────────────→ Time
              Keep holding until profitable


ACTUAL BEHAVIOR (CM_AVERAGE + Retrace):

Time      │
          │   Pos1 +50 ┐
          │   Pos2 +40 ├─ RETRACE closes these
Profit    │   Pos3 +30 ┘
          │   Pos4 +20
          │   Pos5 +10
          │   
          │━━━━━ expectedGridProfit (150)
          │        ↑ But calculated with 5 pos!
          │        ↓ Now only 2 left
          │
          └───────────────────────────────→ Time
              Close grid prematurely!
```

## Root Cause Analysis

```
EXPECTED FLOW:
─────────────
CheckGrid() {
  UpdateMetrics()      // Say 4 positions
  CheckRetrace()       // TRUE
  CloseRetrace()       // Close winners (A, B)
  // State: 2 positions, balance unchanged
}
THEN next tick:
ProcessNormalMode() {
  Calculate expectedGridProfit with 4 positions
  Check balance > expectedGridProfit
  // But now only 2 positions, grid is half-liquidated!
}

ACTUAL PROBLEM:
───────────────
ProcessNormalMode() {
  Calculate expectedGridProfit = 150 (based on 4 positions)
}
THEN CheckGrid() {
  UpdateMetrics()         // See 4 positions
  CheckRetrace()          // TRUE
  CloseRetrace()          // Closes to 2 positions
                          // BUT balance stays same!
}
THEN SAME TICK:
ProcessNormalMode() {
  Check: (2 positions) > 1?     YES
  Check: balance(100) > exp(150)?  Depends...
         
         If balance was already > 150, YES CLOSES
         If balance becomes > 150 due to closed profits, YES CLOSES
         
  RESULT: Closes remaining 2 positions
          Net result: All 4 closed (2 by retrace, 2 by CM_AVERAGE)
          But shouldn't have closed all 2 by CM_AVERAGE!
}
```


# Exact Code Locations: CM_AVERAGE vs Retrace

## File 1: JO004_MT5.mq5 (Main EA)

### CM_AVERAGE Logic
**Location**: Lines 274-302 in `ProcessNormalMode()` function

```mql5
//+------------------------------------------------------------------+
//| Process normal grid mode                                          |
//+------------------------------------------------------------------+
void ProcessNormalMode() {
    // Calculate target profits
    g_buyState.targetProfit = g_buyConfig.takeProfitPips *
        g_executor.GetLotSize(g_buyConfig.risk) *
        g_config.pipsToPriceFactor;

    g_buyState.expectedGridProfit = g_buyState.targetProfit * g_buyState.positions *
        (g_buyConfig.ask50PctMoreOnTrending && g_trendData.trade == TRADE_BUY ? 1.5 : 1.0);

    g_sellState.targetProfit = g_sellConfig.takeProfitPips *
        g_executor.GetLotSize(g_sellConfig.risk) *
        g_config.pipsToPriceFactor;

    g_sellState.expectedGridProfit = g_sellState.targetProfit * g_sellState.positions *
        (g_sellConfig.ask50PctMoreOnTrending && g_trendData.trade == TRADE_SELL ? 1.5 : 1.0);

    // Check if should close with profit or enter trending
    if (g_buyConfig.profitCloseMethod == CM_AVERAGE &&          // Line 274
        (g_buyState.positions + g_buyState.pendingOrders) > g_config.closeAverageTrades) {  // Line 275

        if (g_buyState.balance > g_buyState.expectedGridProfit) {   // Line 277
            if (g_trendingManager.ShouldEnterTrending(DIR_BUY, g_buyState, g_trendData)) {
                g_trendingManager.SetTrending(TR_BUY, g_trendData);
                Print("Entered BUY trending mode");
            } else {
                g_executor.CloseAllPositions(DIR_BUY, g_config.closeSkipLessProfitable, g_buyState.targetProfit);  // Line 282
                g_executor.DeleteAllPendingOrders(DIR_BUY);     // Line 283
                Print("Closed BUY grid with profit: ", g_buyState.balance);
            }
        }
    }

    // Same for SELL (lines 289-302)
    if (g_sellConfig.profitCloseMethod == CM_AVERAGE &&
        (g_sellState.positions + g_sellState.pendingOrders) > g_config.closeAverageTrades) {

        if (g_sellState.balance > g_sellState.expectedGridProfit) {
            if (g_trendingManager.ShouldEnterTrending(DIR_SELL, g_sellState, g_trendData)) {
                g_trendingManager.SetTrending(TR_SELL, g_trendData);
                Print("Entered SELL trending mode");
            } else {
                g_executor.CloseAllPositions(DIR_SELL, g_config.closeSkipLessProfitable, g_sellState.targetProfit);
                g_executor.DeleteAllPendingOrders(DIR_SELL);
                Print("Closed SELL grid with profit: ", g_sellState.balance);
            }
        }
    }
}
```

### Input Parameters
**Location**: Lines 36-48

```mql5
input group "=== BUY GRID ==="
input bool                                BuyEnabled = true;
input Risk                                   BuyRisk = LOW;
input double                           BuyRowPrice = 0.05;
input int                              BuyMaxRows = 6;
input int                              BuyMaxDays = 21;
input double                      BuyRetracePrice = 0.015;     // Line 35
input CloseMethod               BuyProfitCloseMethod = CM_AVERAGE;  // Line 36

input group "=== SELL GRID ==="
input bool                               SellEnabled = true;
input Risk                                  SellRisk = LOW;
input double                          SellRowPrice = 0.05;
input int                             SellMaxRows = 6;
input int                             SellMaxDays = 21;
input double                     SellRetracePrice = 0.015;     // Line 47
input CloseMethod              SellProfitCloseMethod = CM_AVERAGE;  // Line 48
```

### Execution Order in OnTick()
**Location**: Lines 193-230

```mql5
void OnTick() {
    // Update bid history for retrace detection
    g_gridManager.UpdateBidHistory();                           // Line 195

    // Update trend signals
    g_trendingManager.UpdateSignals(g_trendData);               // Line 198

    // Check volatility
    g_trendingManager.IsVolatility(g_trendData);                // Line 201

    // Handle trade direction changes
    static Trade previousTrade = TRADE_BOTH;
    if (g_trendData.trade != previousTrade) {
        OnTradeDirectionChange(previousTrade, g_trendData.trade);
        previousTrade = g_trendData.trade;
    }

    // Process grids based on trending mode
    if (g_trendData.trending == TR_NONE) {
        ProcessNormalMode();                                      // Line 212 - CM_AVERAGE HERE
    } else {
        ProcessTrendingMode();
    }

    // Reduce grid size if conditions are met
    g_gridManager.ReduceGridSize(DIR_BUY, g_buyState, g_buyConfig);
    g_gridManager.ReduceGridSize(DIR_SELL, g_sellState, g_sellConfig);

    // Check and process grids
    bool canBuy = g_trendingManager.CanTrade(DIR_BUY, g_buyConfig, g_trendData);
    bool canSell = g_trendingManager.CanTrade(DIR_SELL, g_sellConfig, g_trendData);

    g_gridManager.CheckGrid(DIR_BUY, g_buyState, g_buyConfig, g_trendData, canBuy);   // Line 225 - RETRACE HERE
    g_gridManager.CheckGrid(DIR_SELL, g_sellState, g_sellConfig, g_trendData, canSell);

    // Update UI
    UpdateInfoBox();                                             // Line 229
}
```

---

## File 2: GridManager.mqh (Grid Management)

### Retrace Detection Function
**Location**: Lines 409-430

```mql5
    //+------------------------------------------------------------------+
    //| Check for price retrace                                           |
    //+------------------------------------------------------------------+
    bool CheckRetrace(Direction dir, double retracePips) {               // Line 409
        double current = (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_BID) :
            SymbolInfoDouble(_Symbol, SYMBOL_ASK);

        double extreme = current;
        int size = ArraySize(m_bidHistory);

        int i;
        for (i = 0; i < size; i++) {
            if (m_bidHistory[i] == 0) continue;

            if (dir == DIR_BUY) {
                if (m_bidHistory[i] > extreme) extreme = m_bidHistory[i];  // Line 422
            } else {
                if (m_bidHistory[i] < extreme) extreme = m_bidHistory[i];  // Line 424
            }
        }

        double movement = MathAbs(priceToPips(extreme - current));
        return movement > retracePips;                                     // Line 429
    }
```

### Retrace Closure Logic
**Location**: Lines 378-403 in `CheckGrid()` function

```mql5
        // Check for profitable closes on retrace (ALWAYS active)
        bool hasRetrace = CheckRetrace(dir, config.retracePips);           // Line 379

        if (hasRetrace) {                                                   // Line 381
            double closePrice = (dir == DIR_BUY) ?
                SymbolInfoDouble(_Symbol, SYMBOL_BID) :
                SymbolInfoDouble(_Symbol, SYMBOL_ASK);

            ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

            for (i = PositionsTotal() - 1; i >= 0; i--) {                 // Line 388
                if (PositionGetSymbol(i) != _Symbol) continue;
                if (PositionGetInteger(POSITION_MAGIC) != m_config.magicNumber) continue;
                if (PositionGetInteger(POSITION_TYPE) != posType) continue;

                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
                double pips = (dir == DIR_BUY) ?
                    priceToPips(closePrice - openPrice) :
                    priceToPips(openPrice - closePrice);

                if (pips >= config.takeProfitPips) {                       // Line 398
                    ulong ticket = PositionGetInteger(POSITION_TICKET);
                    m_executor.ClosePosition(ticket);                      // Line 400 - INDIVIDUAL CLOSE
                }
            }
        }
```

### CheckGrid Function Start
**Location**: Lines 285-404

```mql5
    void CheckGrid(Direction dir, GridState &state, const GridConfig &config, const TrendData &trend, bool canTrade) {
        int i;

        // Update all metrics
        UpdateGridMetrics(dir, state, config);                            // Line 289

        // ... [more code] ...

        // Check for profitable closes on retrace (ALWAYS active)
        bool hasRetrace = CheckRetrace(dir, config.retracePips);          // Line 379

        if (hasRetrace) {
            // ... [retrace closure code] ...
        }
    }
```

---

## File 3: Config.mqh (Configuration)

### CloseMethod Enum
**Location**: Lines 38-41

```mql5
enum CloseMethod {                                                         // Line 38
    CM_EACH,                                                               // Line 39
    CM_AVERAGE                                                             // Line 40
};
```

### EAConfig Class
**Location**: Lines 240-282

```mql5
class EAConfig {
public:
    int               magicNumber;
    int               maPeriodsSlow;
    int               maPeriodsFast;
    ENUM_TIMEFRAMES   maTimeFrame;
    int               trendingSlopeTrending;
    int               trendingSlopeEnter;
    double            retracePips;
    bool              closeSkipLessProfitable;
    int               closeAverageTrades;                                  // Line 250

    // Market info cache
    double            tickValue;
    double            lotSize;
    double            pipsToPriceFactor;

    void Init(
        int _magicNumber,
        int _maPeriodsSlow,
        int _maPeriodsFast,
        ENUM_TIMEFRAMES _maTimeFrame,
        int _trendingSlopeTrending,
        int _trendingSlopeEnter,
        double _retracePips,
        bool _closeSkipLessProfitable
    ) {
        magicNumber = _magicNumber;
        maPeriodsSlow = _maPeriodsSlow;
        maPeriodsFast = _maPeriodsFast;
        maTimeFrame = _maTimeFrame;
        trendingSlopeTrending = _trendingSlopeTrending;
        trendingSlopeEnter = _trendingSlopeEnter;
        retracePips = _retracePips;
        closeSkipLessProfitable = _closeSkipLessProfitable;
        closeAverageTrades = 1;                                            // Line 275 - DEFAULT VALUE
    }
};
```

### GridConfig Class
**Location**: Lines 75-123

```mql5
class GridConfig {
public:
    bool              enabled;
    Risk              risk;
    double            rowPrice;
    int               maxRows;
    int               maxDays;
    double            retracePrice;
    CloseMethod       profitCloseMethod;                                   // Line 83
    bool              filterVolatility;
    bool              ask50PctMoreOnTrending;
    bool              reduceSize;

    double            takeProfitPips;
    int               maxHeightPips;
    int               maxWidthDays;
    double            retracePips;

    void Init(
        bool _enabled,
        Risk _risk,
        double _rowPrice,
        int _maxRows,
        int _maxDays,
        double _retracePrice,
        CloseMethod _profitCloseMethod,                                    // Line 101
        bool _filterVolatility,
        bool _ask50PctMoreOnTrending,
        bool _reduceSize
    ) {
        // ... initialization ...
        retracePips = _retracePrice / _Point;                              // Line 121
    }
};
```

---

## Summary of Key Variables

| Variable | Type | Location | Purpose |
|----------|------|----------|---------|
| `profitCloseMethod` | `CloseMethod` enum | Config.mqh:83 | Determines which close method (CM_EACH or CM_AVERAGE) |
| `closeAverageTrades` | `int` | Config.mqh:250 | Minimum positions to trigger CM_AVERAGE (default = 1) |
| `expectedGridProfit` | `double` | JO004_MT5.mq5:264,271 | Calculated threshold for CM_AVERAGE |
| `balance` | `double` | GridState (global) | Current grid profit/loss |
| `hasRetrace` | `bool` | GridManager.mqh:379 | Result of CheckRetrace() |
| `retracePips` | `double` | GridConfig:92 | How many pips price must retrace to trigger |
| `takeProfitPips` | `double` | GridConfig:89 | TP per position (used by retrace) |

---

## Execution Sequence

```
TICK N: OnTick() [JO004_MT5.mq5, line 193]
  ├─ Line 195: UpdateBidHistory()
  ├─ Line 198: UpdateSignals()
  ├─ Line 201: IsVolatility()
  │
  ├─ Line 212: ProcessNormalMode()
  │  └─ Line 274-302: CM_AVERAGE logic
  │     ├─ Calculates expectedGridProfit (line 259-271)
  │     ├─ Checks profitCloseMethod == CM_AVERAGE
  │     └─ Closes ALL positions if balance > expectedGridProfit
  │
  ├─ Line 225-226: CheckGrid(BUY) and CheckGrid(SELL)
  │  └─ GridManager.mqh CheckGrid() [Line 285]
  │     ├─ Line 289: UpdateGridMetrics()
  │     ├─ Line 379: CheckRetrace() <- Detects retrace
  │     └─ Line 381-403: If hasRetrace, close individual positions
  │
  └─ Line 229: UpdateInfoBox()

PROBLEM: CM_AVERAGE runs BEFORE CheckGrid realizes positions were closed by retrace!
```

---


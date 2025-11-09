//+------------------------------------------------------------------+
//|                                                       Config.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|        JO005: Zone-based grid trading with triangular potential  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#ifndef JO005_CONFIG_MQH
#define JO005_CONFIG_MQH

//+------------------------------------------------------------------+
//| Enumerations                                                      |
//+------------------------------------------------------------------+
enum Direction {
    DIR_BUY,
    DIR_SELL
};

//+------------------------------------------------------------------+
//| Constants                                                         |
//+------------------------------------------------------------------+
#define INFO_BOX_SIZE 20
#define INCUBATION_THRESHOLD 3  // Grid is incubating when positions < this value

//+------------------------------------------------------------------+
//| Grid configuration parameters                                     |
//+------------------------------------------------------------------+
class GridConfig {
public:
    bool              enabled;
    double            rowPrice;          // Grid spacing in currency units (e.g., 0.05 MXN)
    int               maxRowsDown;       // Maximum rows downward (for triangular loss calculation)
    double            maxLoss;           // Maximum allowed loss in USD (calculated: n×(n+1)/2 × targetProfit)

    void Init(
        bool _enabled,
        double _rowPrice,
        int _maxRowsDown
    ) {
        enabled = _enabled;
        rowPrice = _rowPrice;
        maxRowsDown = _maxRowsDown;
        maxLoss = 0;  // Will be calculated after targetProfit is known
    }

    // Calculate triangular loss: n×(n+1)/2 × targetProfit
    void CalculateMaxLoss(double targetProfit) {
        maxLoss = maxRowsDown * (maxRowsDown + 1) / 2.0 * targetProfit;
    }
};

//+------------------------------------------------------------------+
//| Grid state - Runtime data for Buy or Sell grid                   |
//+------------------------------------------------------------------+
class GridState {
public:
    // Counters
    int               positions;

    // Prices
    double            higherPrice;
    double            lowerPrice;
    double            absoluteExtremePrice;

    // Financials
    double            balance;
    double            profit;
    double            loss;
    double            targetProfit;

    // Oldest position
    datetime          olderTime;
    ulong             olderTicket;

    void Reset() {
        positions = 0;
        higherPrice = 0;
        lowerPrice = 0;
        absoluteExtremePrice = 0;
        balance = 0;
        profit = 0;
        loss = 0;
        targetProfit = 0;
        olderTime = 0;
        olderTicket = 0;
    }
};

//+------------------------------------------------------------------+
//| Trend analysis data (for entry signals only)                     |
//+------------------------------------------------------------------+
class TrendData {
public:
    double            maFastPrice;
    double            maSuperFastPrice;

    void Reset() {
        maFastPrice = 0;
        maSuperFastPrice = 0;
    }
};

//+------------------------------------------------------------------+
//| Global EA parameters                                             |
//+------------------------------------------------------------------+
class EAConfig {
public:
    int               magicNumber;
    int               maPeriodsFast;
    ENUM_TIMEFRAMES   maTimeFrame;

    // Market info cache
    double            tickValue;
    double            lotSize;
    double            pipsToPriceFactor;

    void Init(
        int _magicNumber,
        int _maPeriodsFast,
        ENUM_TIMEFRAMES _maTimeFrame
    ) {
        magicNumber = _magicNumber;
        maPeriodsFast = _maPeriodsFast;
        maTimeFrame = _maTimeFrame;

        // Initialize market info
        tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
        lotSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
        pipsToPriceFactor = lotSize * tickValue / 100000;
    }
};

#endif // JO005_CONFIG_MQH

//+------------------------------------------------------------------+
//|                                                       Config.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

//+------------------------------------------------------------------+
//| Enumerations                                                      |
//+------------------------------------------------------------------+
enum Risk {
    LOW,
    MEDIUM,
    HIGH
};

enum Signal {
    UP,
    DOWN,
    SIDE
};

enum Trade {
    TRADE_BUY,
    TRADE_SELL,
    TRADE_BOTH,
    TRADE_NONE
};

enum Trending {
    TR_AUTO,
    TR_BUY,
    TR_SELL,
    TR_NONE
};

enum TrendingCloseMethod {
    TCM_CROSS_FAST,
    TCM_CROSS_SLOW,
    TCM_TREND_FAST,
    TCM_TREND_SLOW,
    TCM_PROFIT_RANGE,
    TCM_B_P_RATIO,
    TCM_B_PP_RATIO
};

enum Direction {
    DIR_BUY,
    DIR_SELL
};

//+------------------------------------------------------------------+
//| Constants                                                         |
//+------------------------------------------------------------------+
const int MIN_POSITIONS_FOR_REDUCE = 3;
const double VOLATILITY_SLOPE_THRESHOLD = 450.0;
const double STDDEV_VOLATILITY_THRESHOLD = 0.20;
const int RETRACE_BUFFER_PIPS = 20;
const int BID_HISTORY_SIZE = 200;
const int INFO_BOX_SIZE = 20;

//+------------------------------------------------------------------+
//| Configuration Structures                                          |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Grid configuration parameters                                     |
//+------------------------------------------------------------------+
class GridConfig {
public:
    bool              enabled;
    Risk              risk;
    double            rowPrice;          // Grid spacing in currency units (e.g., 0.05 MXN)
    int               maxRows;           // Maximum grid height in rows (e.g., 6)
    int               maxDays;           // Maximum grid age in days
    double            retracePrice;      // Retrace threshold in currency units (e.g., 0.01 MXN)
    bool              filterVolatility;
    bool              ask50PctMoreOnTrending;
    bool              reduceSize;

    // Computed fields (backward compatibility)
    double            takeProfitPips;    // = rowPrice / _Point
    int               maxHeightPips;     // = rowPrice * maxRows / _Point
    int               maxWidthDays;      // = maxDays (alias)
    double            retracePips;       // = retracePrice / _Point

    void Init(
        bool _enabled,
        Risk _risk,
        double _rowPrice,
        int _maxRows,
        int _maxDays,
        double _retracePrice,
        bool _filterVolatility,
        bool _ask50PctMoreOnTrending,
        bool _reduceSize
    ) {
        enabled = _enabled;
        risk = _risk;
        rowPrice = _rowPrice;
        maxRows = _maxRows;
        maxDays = _maxDays;
        retracePrice = _retracePrice;
        filterVolatility = _filterVolatility;
        ask50PctMoreOnTrending = _ask50PctMoreOnTrending;
        reduceSize = _reduceSize;

        // Convert to pips for existing logic
        takeProfitPips = _rowPrice / _Point;
        maxHeightPips = (int)(_rowPrice * _maxRows / _Point);
        maxWidthDays = _maxDays;  // Alias
        retracePips = _retracePrice / _Point;
    }
};

//+------------------------------------------------------------------+
//| Grid state - Runtime data for Buy or Sell grid                   |
//+------------------------------------------------------------------+
class GridState {
public:
    // Counters
    int               positions;
    int               pendingOrders;

    // Prices
    double            higherPrice;
    double            lowerPrice;
    double            absoluteExtremePrice;

    // Financials
    double            balance;
    double            profit;
    double            loss;
    double            balanceProfitRatio;
    double            potentialProfit;
    double            balancePotentialProfitRatio;
    double            targetProfit;
    double            expectedGridProfit;

    // Grid dimensions
    int               width;  // days
    int               height; // pips

    // Oldest position
    datetime          olderTime;
    ulong             olderTicket;

    void Reset() {
        positions = 0;
        pendingOrders = 0;
        higherPrice = 0;
        lowerPrice = 0;
        absoluteExtremePrice = 0;
        balance = 0;
        profit = 0;
        loss = 0;
        balanceProfitRatio = 0;
        potentialProfit = 0;
        balancePotentialProfitRatio = 0;
        targetProfit = 0;
        expectedGridProfit = 0;
        width = 0;
        height = 0;
        olderTime = 0;
        olderTicket = 0;
    }
};

//+------------------------------------------------------------------+
//| Trend analysis data                                              |
//+------------------------------------------------------------------+
class TrendData {
public:
    double            slopeSlow;
    double            slopeFast;
    double            slopeSuperFast;
    double            maSlowPrice;
    double            maFastPrice;
    double            maSuperFastPrice;
    Signal            signal;
    Trade             trade;
    Trending          trending;
    bool              volatility;

    void Reset() {
        slopeSlow = 0;
        slopeFast = 0;
        slopeSuperFast = 0;
        maSlowPrice = 0;
        maFastPrice = 0;
        maSuperFastPrice = 0;
        signal = SIDE;
        trade = TRADE_BOTH;
        trending = TR_NONE;
        volatility = false;
    }
};

//+------------------------------------------------------------------+
//| Trending configuration                                           |
//+------------------------------------------------------------------+
class TrendingConfig {
public:
    Trending                direction;
    TrendingCloseMethod     closeMethod;
    double                  minProfit;
    double                  maxProfit;
    double                  minBalanceProfitRatio;
    double                  minBalancePotentialProfitRatio;

    void Init(
        Trending _direction,
        TrendingCloseMethod _closeMethod,
        double _minProfit,
        double _maxProfit,
        double _minBalanceProfitRatio,
        double _minBalancePotentialProfitRatio
    ) {
        direction = _direction;
        closeMethod = _closeMethod;
        minProfit = _minProfit;
        maxProfit = _maxProfit;
        minBalanceProfitRatio = _minBalanceProfitRatio;
        minBalancePotentialProfitRatio = _minBalancePotentialProfitRatio;
    }
};

//+------------------------------------------------------------------+
//| Global EA parameters                                             |
//+------------------------------------------------------------------+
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
    int               closeAverageTrades;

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
        closeAverageTrades = 1;

        // Initialize market info
        tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
        lotSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
        pipsToPriceFactor = lotSize * tickValue / 100000;
    }
};

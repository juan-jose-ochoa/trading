//+------------------------------------------------------------------+
//|                                                       Config.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|          JO006_EUR: EURUSD scalping with pip-based SL/TP         |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#ifndef JO006_EUR_CONFIG_MQH
#define JO006_EUR_CONFIG_MQH

//+------------------------------------------------------------------+
//| Constants                                                         |
//+------------------------------------------------------------------+
#define INFO_BOX_SIZE 19

//+------------------------------------------------------------------+
//| EA Configuration                                                  |
//+------------------------------------------------------------------+
class EAConfig {
public:
    int               magicNumber;
    ENUM_TIMEFRAMES   timeframe;
    int               maPeriodsFast;      // Fast MA (EMA 7)
    int               maPeriodsSlow;      // Slow MA (EMA 14)
    int               rsiPeriods;
    int               atrPeriods;
    double            slToTpRatio;        // SL:TP ratio (1.0 = 1:1)
    double            minTP_Pips;         // Min TP in pips (e.g., 8.0 pips)
    double            maxTP_Pips;         // Max TP in pips (e.g., 10.0 pips)
    double            lotSize;

    // Market info cache
    double            tickValue;
    double            contractSize;
    int               digits;
    double            point;
    double            pipSize;            // EURUSD: 0.0001 (1 pip)

    void Init(
        int _magicNumber,
        ENUM_TIMEFRAMES _timeframe,
        int _maPeriodsFast,
        int _maPeriodsSlow,
        int _rsiPeriods,
        int _atrPeriods,
        double _slToTpRatio,
        double _minTP,
        double _maxTP,
        double _lotSize
    ) {
        magicNumber = _magicNumber;
        timeframe = _timeframe;
        maPeriodsFast = _maPeriodsFast;
        maPeriodsSlow = _maPeriodsSlow;
        rsiPeriods = _rsiPeriods;
        atrPeriods = _atrPeriods;
        slToTpRatio = _slToTpRatio;
        minTP_Pips = _minTP;
        maxTP_Pips = _maxTP;
        lotSize = _lotSize;

        // Initialize market info
        tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
        contractSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
        digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
        point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
        pipSize = 0.0001;  // EURUSD: 1 pip = 0.0001 (4th decimal)
    }
};

//+------------------------------------------------------------------+
//| Signal Data - Indicator values                                   |
//+------------------------------------------------------------------+
class SignalData {
public:
    double            maFastPrice;        // EMA(7)
    double            maSlowPrice;        // EMA(14)
    double            rsiValue;
    double            atrValue;

    void Reset() {
        maFastPrice = 0;
        maSlowPrice = 0;
        rsiValue = 0;
        atrValue = 0;
    }
};

//+------------------------------------------------------------------+
//| Position State - Current open position info                      |
//+------------------------------------------------------------------+
class PositionState {
public:
    bool              hasPosition;
    ENUM_POSITION_TYPE type;
    double            entryPrice;
    double            tpPrice;
    double            slPrice;
    double            currentProfit;
    ulong             ticket;
    datetime          openTime;

    void Reset() {
        hasPosition = false;
        type = POSITION_TYPE_BUY;
        entryPrice = 0;
        tpPrice = 0;
        slPrice = 0;
        currentProfit = 0;
        ticket = 0;
        openTime = 0;
    }
};

//+------------------------------------------------------------------+
//| Daily Statistics                                                  |
//+------------------------------------------------------------------+
class DailyStats {
public:
    int               totalTrades;
    int               winTrades;
    int               lossTrades;
    double            totalProfit;
    double            totalLoss;
    datetime          lastResetDate;

    void Reset() {
        totalTrades = 0;
        winTrades = 0;
        lossTrades = 0;
        totalProfit = 0;
        totalLoss = 0;
        lastResetDate = TimeCurrent();
    }

    void AddWin(double profit) {
        totalTrades++;
        winTrades++;
        totalProfit += profit;
    }

    void AddLoss(double loss) {
        totalTrades++;
        lossTrades++;
        totalLoss += loss;
    }

    double GetWinRate() const {
        if (totalTrades == 0) return 0;
        return (double)winTrades / totalTrades * 100.0;
    }

    double GetNetProfit() const {
        return totalProfit + totalLoss;
    }
};

#endif // JO006_EUR_CONFIG_MQH

//+------------------------------------------------------------------+
//|                                                 ScalpSignals.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|           Entry signal logic: MA crossover + RSI momentum filter |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"

//+------------------------------------------------------------------+
//| Scalp Signals - MA + RSI entry logic                            |
//+------------------------------------------------------------------+
class CScalpSignals {
private:
    int m_maFastHandle;
    int m_maSuperFastHandle;
    int m_rsiHandle;

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CScalpSignals() {
        m_maFastHandle = INVALID_HANDLE;
        m_maSuperFastHandle = INVALID_HANDLE;
        m_rsiHandle = INVALID_HANDLE;
    }

    //+------------------------------------------------------------------+
    //| Initialize indicators                                             |
    //+------------------------------------------------------------------+
    bool Initialize(string symbol, ENUM_TIMEFRAMES timeframe, int maPeriodsFast, int rsiPeriods) {
        // MA Fast (trend direction)
        m_maFastHandle = iMA(symbol, timeframe, maPeriodsFast, 0, MODE_SMMA, PRICE_CLOSE);
        if (m_maFastHandle == INVALID_HANDLE) {
            Print("[SIGNALS] Failed to initialize MA Fast");
            return false;
        }

        // MA SuperFast (momentum)
        m_maSuperFastHandle = iMA(symbol, timeframe, 2, 0, MODE_SMMA, PRICE_CLOSE);
        if (m_maSuperFastHandle == INVALID_HANDLE) {
            Print("[SIGNALS] Failed to initialize MA SuperFast");
            return false;
        }

        // RSI (momentum filter)
        m_rsiHandle = iRSI(symbol, timeframe, rsiPeriods, PRICE_CLOSE);
        if (m_rsiHandle == INVALID_HANDLE) {
            Print("[SIGNALS] Failed to initialize RSI");
            return false;
        }

        return true;
    }

    //+------------------------------------------------------------------+
    //| Update signal data (call every tick)                            |
    //+------------------------------------------------------------------+
    bool UpdateSignals(SignalData &signals) {
        double maFastValues[];
        double maSuperFastValues[];
        double rsiValues[];

        ArrayResize(maFastValues, 1);
        ArrayResize(maSuperFastValues, 1);
        ArrayResize(rsiValues, 1);

        ArraySetAsSeries(maFastValues, true);
        ArraySetAsSeries(maSuperFastValues, true);
        ArraySetAsSeries(rsiValues, true);

        // Get MA Fast
        if (CopyBuffer(m_maFastHandle, 0, 0, 1, maFastValues) != 1) {
            return false;
        }

        // Get MA SuperFast
        if (CopyBuffer(m_maSuperFastHandle, 0, 0, 1, maSuperFastValues) != 1) {
            return false;
        }

        // Get RSI
        if (CopyBuffer(m_rsiHandle, 0, 0, 1, rsiValues) != 1) {
            return false;
        }

        signals.maFastPrice = maFastValues[0];
        signals.maSuperFastPrice = maSuperFastValues[0];
        signals.rsiValue = rsiValues[0];

        return true;
    }

    //+------------------------------------------------------------------+
    //| Check if BUY signal is valid                                     |
    //| Conditions:                                                       |
    //| 1. MA SuperFast > MA Fast (uptrend)                              |
    //| 2. RSI > 50 (bullish momentum)                                   |
    //| 3. RSI < 70 (not overbought)                                     |
    //| 4. Close > MA Fast (price above trend)                           |
    //+------------------------------------------------------------------+
    bool CanBuy(const SignalData &signals) {
        double closePrice = SymbolInfoDouble(_Symbol, SYMBOL_LAST);

        // Check all BUY conditions
        bool maUptrend = (signals.maSuperFastPrice > signals.maFastPrice);
        bool rsiBullish = (signals.rsiValue > 50.0);
        bool rsiNotOverbought = (signals.rsiValue < 70.0);
        bool priceAboveTrend = (closePrice > signals.maFastPrice);

        return (maUptrend && rsiBullish && rsiNotOverbought && priceAboveTrend);
    }

    //+------------------------------------------------------------------+
    //| Check if SELL signal is valid                                    |
    //| Conditions:                                                       |
    //| 1. MA SuperFast < MA Fast (downtrend)                            |
    //| 2. RSI < 50 (bearish momentum)                                   |
    //| 3. RSI > 30 (not oversold)                                       |
    //| 4. Close < MA Fast (price below trend)                           |
    //+------------------------------------------------------------------+
    bool CanSell(const SignalData &signals) {
        double closePrice = SymbolInfoDouble(_Symbol, SYMBOL_LAST);

        // Check all SELL conditions
        bool maDowntrend = (signals.maSuperFastPrice < signals.maFastPrice);
        bool rsiBearish = (signals.rsiValue < 50.0);
        bool rsiNotOversold = (signals.rsiValue > 30.0);
        bool priceBelowTrend = (closePrice < signals.maFastPrice);

        return (maDowntrend && rsiBearish && rsiNotOversold && priceBelowTrend);
    }

    //+------------------------------------------------------------------+
    //| Get signal status string for display                             |
    //+------------------------------------------------------------------+
    string GetSignalStatus(const SignalData &signals) {
        if (CanBuy(signals)) return "BUY READY";
        if (CanSell(signals)) return "SELL READY";
        return "NO SIGNAL";
    }

    //+------------------------------------------------------------------+
    //| Destructor                                                        |
    //+------------------------------------------------------------------+
    ~CScalpSignals() {
        if (m_maFastHandle != INVALID_HANDLE) {
            IndicatorRelease(m_maFastHandle);
        }
        if (m_maSuperFastHandle != INVALID_HANDLE) {
            IndicatorRelease(m_maSuperFastHandle);
        }
        if (m_rsiHandle != INVALID_HANDLE) {
            IndicatorRelease(m_rsiHandle);
        }
    }
};

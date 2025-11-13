//+------------------------------------------------------------------+
//|                                                 ScalpSignals.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|     Entry signal logic: EMA crossover (7/14) + RSI momentum filter |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"

//+------------------------------------------------------------------+
//| Scalp Signals - EMA + RSI entry logic for EURUSD               |
//+------------------------------------------------------------------+
class CScalpSignals {
private:
    int m_maFastHandle;       // EMA(7)
    int m_maSlowHandle;       // EMA(14)
    int m_rsiHandle;

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CScalpSignals() {
        m_maFastHandle = INVALID_HANDLE;
        m_maSlowHandle = INVALID_HANDLE;
        m_rsiHandle = INVALID_HANDLE;
    }

    //+------------------------------------------------------------------+
    //| Initialize indicators                                             |
    //+------------------------------------------------------------------+
    bool Initialize(string symbol, ENUM_TIMEFRAMES timeframe, int maPeriodsFast, int maPeriodsSlow, int rsiPeriods) {
        // MA Fast (EMA 7)
        m_maFastHandle = iMA(symbol, timeframe, maPeriodsFast, 0, MODE_EMA, PRICE_CLOSE);
        if (m_maFastHandle == INVALID_HANDLE) {
            Print("[SIGNALS] Failed to initialize MA Fast (EMA ", maPeriodsFast, ")");
            return false;
        }

        // MA Slow (EMA 14)
        m_maSlowHandle = iMA(symbol, timeframe, maPeriodsSlow, 0, MODE_EMA, PRICE_CLOSE);
        if (m_maSlowHandle == INVALID_HANDLE) {
            Print("[SIGNALS] Failed to initialize MA Slow (EMA ", maPeriodsSlow, ")");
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
        double maSlowValues[];
        double rsiValues[];

        ArrayResize(maFastValues, 1);
        ArrayResize(maSlowValues, 1);
        ArrayResize(rsiValues, 1);

        ArraySetAsSeries(maFastValues, true);
        ArraySetAsSeries(maSlowValues, true);
        ArraySetAsSeries(rsiValues, true);

        // Get MA Fast (EMA 7)
        if (CopyBuffer(m_maFastHandle, 0, 0, 1, maFastValues) != 1) {
            return false;
        }

        // Get MA Slow (EMA 14)
        if (CopyBuffer(m_maSlowHandle, 0, 0, 1, maSlowValues) != 1) {
            return false;
        }

        // Get RSI
        if (CopyBuffer(m_rsiHandle, 0, 0, 1, rsiValues) != 1) {
            return false;
        }

        signals.maFastPrice = maFastValues[0];
        signals.maSlowPrice = maSlowValues[0];
        signals.rsiValue = rsiValues[0];

        return true;
    }

    //+------------------------------------------------------------------+
    //| Check if BUY signal is valid                                     |
    //| Conditions:                                                       |
    //| 1. EMA(7) > EMA(14) (uptrend)                                    |
    //| 2. RSI > 25 (not oversold)                                       |
    //| 3. RSI < 75 (not overbought)                                     |
    //| 4. Close > EMA(7) (price above fast trend)                       |
    //+------------------------------------------------------------------+
    bool CanBuy(const SignalData &signals) {
        double closePrice = SymbolInfoDouble(_Symbol, SYMBOL_LAST);

        // Check all BUY conditions
        bool emaUptrend = (signals.maFastPrice > signals.maSlowPrice);
        bool rsiNotExtreme = (signals.rsiValue > 25.0 && signals.rsiValue < 75.0);
        bool priceAboveFast = (closePrice > signals.maFastPrice);

        return (emaUptrend && rsiNotExtreme && priceAboveFast);
    }

    //+------------------------------------------------------------------+
    //| Check if SELL signal is valid                                    |
    //| Conditions:                                                       |
    //| 1. EMA(7) < EMA(14) (downtrend)                                  |
    //| 2. RSI > 25 (not oversold)                                       |
    //| 3. RSI < 75 (not overbought)                                     |
    //| 4. Close < EMA(7) (price below fast trend)                       |
    //+------------------------------------------------------------------+
    bool CanSell(const SignalData &signals) {
        double closePrice = SymbolInfoDouble(_Symbol, SYMBOL_LAST);

        // Check all SELL conditions
        bool emaDowntrend = (signals.maFastPrice < signals.maSlowPrice);
        bool rsiNotExtreme = (signals.rsiValue > 25.0 && signals.rsiValue < 75.0);
        bool priceBelowFast = (closePrice < signals.maFastPrice);

        return (emaDowntrend && rsiNotExtreme && priceBelowFast);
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
        if (m_maSlowHandle != INVALID_HANDLE) {
            IndicatorRelease(m_maSlowHandle);
        }
        if (m_rsiHandle != INVALID_HANDLE) {
            IndicatorRelease(m_rsiHandle);
        }
    }
};

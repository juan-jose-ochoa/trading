//+------------------------------------------------------------------+
//|                                                ATRCalculator.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|              Dynamic SL/TP calculation based on ATR volatility   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"

//+------------------------------------------------------------------+
//| ATR Calculator - Dynamic SL/TP based on market volatility       |
//+------------------------------------------------------------------+
class CATRCalculator {
private:
    int m_atrHandle;

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CATRCalculator() {
        m_atrHandle = INVALID_HANDLE;
    }

    //+------------------------------------------------------------------+
    //| Initialize ATR indicator                                         |
    //+------------------------------------------------------------------+
    bool Initialize(string symbol, ENUM_TIMEFRAMES timeframe, int atrPeriods) {
        m_atrHandle = iATR(symbol, timeframe, atrPeriods);

        if (m_atrHandle == INVALID_HANDLE) {
            Print("[ATR] Failed to initialize ATR indicator");
            return false;
        }

        return true;
    }

    //+------------------------------------------------------------------+
    //| Get current ATR value in pips                                    |
    //+------------------------------------------------------------------+
    double GetATR() {
        if (m_atrHandle == INVALID_HANDLE) return 0;

        double atrValues[];
        ArrayResize(atrValues, 1);
        ArraySetAsSeries(atrValues, true);

        if (CopyBuffer(m_atrHandle, 0, 0, 1, atrValues) == 1) {
            // Convert from price to pips (EURUSD: divide by 0.0001)
            return atrValues[0] / 0.0001;
        }

        return 0;
    }

    //+------------------------------------------------------------------+
    //| Calculate SL and TP distances in price units                    |
    //| Returns TP distance, SL distance calculated from ratio          |
    //+------------------------------------------------------------------+
    bool CalculateSLTP(
        const EAConfig &config,
        double &tpDistance,   // OUT: TP distance in price
        double &slDistance    // OUT: SL distance in price
    ) {
        double atr_pips = GetATR();
        if (atr_pips <= 0) {
            Print("[ATR] Invalid ATR value: ", atr_pips);
            return false;
        }

        // Base TP on ATR in pips (dynamic with market volatility)
        double tpPips = atr_pips;

        // Apply min/max limits (in pips)
        if (tpPips < config.minTP_Pips) {
            tpPips = config.minTP_Pips;
        }
        if (tpPips > config.maxTP_Pips) {
            tpPips = config.maxTP_Pips;
        }

        // Calculate SL from ratio (1:1 means SL = TP)
        double slPips = tpPips * config.slToTpRatio;

        // Convert from pips to price distance
        tpDistance = tpPips * config.pipSize;
        slDistance = slPips * config.pipSize;

        // Normalize to symbol digits
        tpDistance = NormalizeDouble(tpDistance, config.digits);
        slDistance = NormalizeDouble(slDistance, config.digits);

        return true;
    }

    //+------------------------------------------------------------------+
    //| Calculate actual TP and SL prices for position                  |
    //+------------------------------------------------------------------+
    void CalculatePrices(
        ENUM_POSITION_TYPE type,
        double entryPrice,
        double tpDistance,
        double slDistance,
        int digits,
        double &tpPrice,      // OUT: TP price
        double &slPrice       // OUT: SL price
    ) {
        if (type == POSITION_TYPE_BUY) {
            tpPrice = NormalizeDouble(entryPrice + tpDistance, digits);
            slPrice = NormalizeDouble(entryPrice - slDistance, digits);
        } else {
            tpPrice = NormalizeDouble(entryPrice - tpDistance, digits);
            slPrice = NormalizeDouble(entryPrice + slDistance, digits);
        }
    }

    //+------------------------------------------------------------------+
    //| Destructor                                                        |
    //+------------------------------------------------------------------+
    ~CATRCalculator() {
        if (m_atrHandle != INVALID_HANDLE) {
            IndicatorRelease(m_atrHandle);
        }
    }
};

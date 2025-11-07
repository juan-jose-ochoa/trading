//+------------------------------------------------------------------+
//|                                              TrendingManager.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|        Handles trending mode analysis and signal generation       |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"

//+------------------------------------------------------------------+
//| Trending Manager class                                           |
//+------------------------------------------------------------------+
class CTrendingManager {
private:
    EAConfig*             m_config;
    TrendingConfig*       m_trendingConfig;

    // Indicator handles
    int                   m_maSlowHandle;
    int                   m_maFastHandle;
    int                   m_maSuperFastHandle;
    int                   m_stdDevHandle;

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CTrendingManager(EAConfig &config, TrendingConfig &trendingConfig) {
        m_config = &config;
        m_trendingConfig = &trendingConfig;

        // Create indicator handles
        m_maSlowHandle = iMA(_Symbol, m_config.maTimeFrame, m_config.maPeriodsSlow,
                             0, MODE_SMA, PRICE_CLOSE);
        m_maFastHandle = iMA(_Symbol, m_config.maTimeFrame, m_config.maPeriodsFast,
                             0, MODE_SMA, PRICE_OPEN);
        m_maSuperFastHandle = iMA(_Symbol, m_config.maTimeFrame, 2,
                                   0, MODE_SMMA, PRICE_CLOSE);
        m_stdDevHandle = iStdDev(_Symbol, m_config.maTimeFrame, 10,
                                  0, MODE_SMA, PRICE_CLOSE);

        if(m_maSlowHandle == INVALID_HANDLE || m_maFastHandle == INVALID_HANDLE ||
           m_maSuperFastHandle == INVALID_HANDLE || m_stdDevHandle == INVALID_HANDLE) {
            Print("Error creating indicator handles in CTrendingManager");
        }
    }

    //+------------------------------------------------------------------+
    //| Destructor                                                        |
    //+------------------------------------------------------------------+
    ~CTrendingManager() {
        // Release indicator handles
        if(m_maSlowHandle != INVALID_HANDLE) IndicatorRelease(m_maSlowHandle);
        if(m_maFastHandle != INVALID_HANDLE) IndicatorRelease(m_maFastHandle);
        if(m_maSuperFastHandle != INVALID_HANDLE) IndicatorRelease(m_maSuperFastHandle);
        if(m_stdDevHandle != INVALID_HANDLE) IndicatorRelease(m_stdDevHandle);
    }

    //+------------------------------------------------------------------+
    //| Update trend signals from moving averages                         |
    //+------------------------------------------------------------------+
    void UpdateSignals(TrendData &trend) {
        double maSlowValues[2];
        double maFastValues[2];
        double maSuperFastValues[2];

        // Copy MA values (index 0 = current, index 1 = previous)
        if(CopyBuffer(m_maSlowHandle, 0, 0, 2, maSlowValues) != 2) {
            Print("Error copying Slow MA buffer");
            return;
        }
        if(CopyBuffer(m_maFastHandle, 0, 0, 2, maFastValues) != 2) {
            Print("Error copying Fast MA buffer");
            return;
        }
        if(CopyBuffer(m_maSuperFastHandle, 0, 0, 2, maSuperFastValues) != 2) {
            Print("Error copying SuperFast MA buffer");
            return;
        }

        // Slow MA (main trend)
        trend.maSlowPrice = maSlowValues[0];
        trend.slopeSlow = (maSlowValues[0] - maSlowValues[1]) / _Point;

        // Fast MA
        trend.maFastPrice = maFastValues[0];
        trend.slopeFast = (maFastValues[0] - maFastValues[1]) / _Point;

        // Super Fast MA (volatility detection)
        trend.maSuperFastPrice = maSuperFastValues[0];
        trend.slopeSuperFast = (maSuperFastValues[0] - maSuperFastValues[1]) / _Point;

        // Determine signal
        if (trend.slopeSlow > 1) {
            trend.signal = UP;
        } else if (trend.slopeSlow < -1) {
            trend.signal = DOWN;
        } else {
            trend.signal = SIDE;
        }

        // Determine trade direction (WITH-TREND strategy)
        if (trend.slopeSlow > m_config.trendingSlopeTrending) {
            trend.trade = TRADE_BUY;   // Uptrend → Open BUY grid
        } else if (trend.slopeSlow < -m_config.trendingSlopeTrending) {
            trend.trade = TRADE_SELL;  // Downtrend → Open SELL grid
        } else {
            trend.trade = TRADE_BOTH;  // Sideways → Allow both directions
        }
    }

    //+------------------------------------------------------------------+
    //| Check if market is in high volatility                             |
    //+------------------------------------------------------------------+
    bool IsVolatility(TrendData &trend) {
        bool collapsing = MathAbs(trend.slopeSuperFast) > VOLATILITY_SLOPE_THRESHOLD;

        if (!trend.volatility) {
            trend.volatility = collapsing;
            if (collapsing) {
                PrintFormat("[VOLATILITY] COLLAPSING detected: slopeSuperFast=%.0f > %.0f",
                            MathAbs(trend.slopeSuperFast), VOLATILITY_SLOPE_THRESHOLD);
            }
            return trend.volatility;
        }

        // Already in volatility state
        if (collapsing) {
            PrintFormat("[VOLATILITY] Still COLLAPSING: slopeSuperFast=%.0f > %.0f",
                        MathAbs(trend.slopeSuperFast), VOLATILITY_SLOPE_THRESHOLD);
            return true;
        }

        // Check if can exit volatility state
        double stdDevValues[1];
        if(CopyBuffer(m_stdDevHandle, 0, 0, 1, stdDevValues) != 1) {
            Print("Error copying StdDev buffer");
            return trend.volatility;
        }

        trend.volatility = (stdDevValues[0] > STDDEV_VOLATILITY_THRESHOLD);

        PrintFormat("[VOLATILITY] StdDev=%.5f, Threshold=%.2f, slopeSuperFast=%.0f, volatility=%s",
                    stdDevValues[0], STDDEV_VOLATILITY_THRESHOLD, trend.slopeSuperFast,
                    trend.volatility ? "TRUE" : "FALSE");

        return trend.volatility;
    }

    //+------------------------------------------------------------------+
    //| Check if can trade (considering volatility filter)                |
    //+------------------------------------------------------------------+
    bool CanTrade(Direction dir, const GridConfig &config, const TrendData &trend) {
        // Check if grid is enabled
        bool enabled = config.enabled;
        if (!enabled) return false;

        // Check if trade direction is allowed
        Trade requiredTrade = (dir == DIR_BUY) ? TRADE_BUY : TRADE_SELL;
        bool tradeAllowed = (trend.trade == requiredTrade || trend.trade == TRADE_BOTH);
        if (!tradeAllowed) return false;

        // Check volatility filter
        if (!config.filterVolatility) {
            return true;
        }

        return !trend.volatility;
    }

    //+------------------------------------------------------------------+
    //| Check if should close trending positions (consolidated)           |
    //+------------------------------------------------------------------+
    bool ShouldCloseTrending(Direction dir, const GridState &state, const TrendData &trend) {
        double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

        double minBPP = GetMinBalancePotentialProfitRatio(state);

        switch (m_trendingConfig.closeMethod) {
            case TCM_CROSS_SLOW:
                return (dir == DIR_BUY) ? (bid < trend.maSlowPrice) : (ask > trend.maSlowPrice);

            case TCM_CROSS_FAST:
                return (dir == DIR_BUY) ? (bid < trend.maFastPrice) : (ask > trend.maFastPrice);

            case TCM_TREND_SLOW:
                return (dir == DIR_BUY) ? (trend.slopeSlow < 0) : (trend.slopeSlow > 0);

            case TCM_TREND_FAST:
                return (dir == DIR_BUY) ? (trend.slopeFast < 0) : (trend.slopeFast > 0);

            case TCM_B_P_RATIO:
                return state.balanceProfitRatio < m_trendingConfig.minBalanceProfitRatio;

            case TCM_B_PP_RATIO:
                return state.balancePotentialProfitRatio < minBPP;

            case TCM_PROFIT_RANGE:
                return (state.balance < m_trendingConfig.minProfit ||
                        state.balance >= m_trendingConfig.maxProfit);
        }

        return false;
    }

    //+------------------------------------------------------------------+
    //| Get minimum balance/potential profit ratio for trending           |
    //+------------------------------------------------------------------+
    double GetMinBalancePotentialProfitRatio(const GridState &state) {
        if (m_trendingConfig.minBalancePotentialProfitRatio > 0) {
            return m_trendingConfig.minBalancePotentialProfitRatio;
        }

        int totalPositions = state.positions + state.pendingOrders;
        return (totalPositions <= 6) ? (30.0 + 5.0 * state.positions) : 60.0;
    }

    //+------------------------------------------------------------------+
    //| Set trending mode                                                 |
    //+------------------------------------------------------------------+
    void SetTrending(Trending newTrending, TrendData &trend) {
        if (newTrending == TR_AUTO) {
            trend.trending = TR_NONE;
        } else {
            trend.trending = newTrending;
        }
    }

    //+------------------------------------------------------------------+
    //| Check if should enter trending mode automatically                 |
    //+------------------------------------------------------------------+
    bool ShouldEnterTrending(Direction dir, const GridState &state, const TrendData &trend) {
        // Only consider if in AUTO mode
        if (m_trendingConfig.direction != TR_AUTO) {
            return false;
        }

        // Check if trade direction matches
        Trade requiredTrade = (dir == DIR_BUY) ? TRADE_BUY : TRADE_SELL;
        if (trend.trade != requiredTrade) {
            return false;
        }

        // Check if balance is above expected grid profit
        if (state.balance <= state.expectedGridProfit) {
            return false;
        }

        // Check if NOT already at close trending condition
        if (ShouldCloseTrending(dir, state, trend)) {
            return false;
        }

        return true;
    }
};

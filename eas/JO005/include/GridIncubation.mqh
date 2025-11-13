//+------------------------------------------------------------------+
//|                                              GridIncubation.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|               Grid incubation phase logic (< 3 positions)        |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"
#include "TradeExecutor.mqh"
#include "ZoneManager.mqh"

//+------------------------------------------------------------------+
//| Grid Incubation Manager - Handles grids with < 3 positions      |
//| Strategy: Prevent triangular losses, protect profits            |
//| Three protections (executed in order):                          |
//| 1. Max 1 downward position (prevents 3rd position)              |
//| 2. Profit protection (close with gains if trend reverses)       |
//| 3. Balance limit check (close most losing if > maxLooseTimes)   |
//| Result: Captures profits early OR limits losses to ~1.5X        |
//| Closing most losing position also prevents infinite loops       |
//+------------------------------------------------------------------+
class CGridIncubation {
private:
    CTradeExecutor*   m_executor;
    CZoneManager*     m_zoneManager;

    //+------------------------------------------------------------------+
    //| Count positions away from extreme (downward)                     |
    //| BUY: count positions below higherPrice                           |
    //| SELL: count positions above lowerPrice                           |
    //+------------------------------------------------------------------+
    int CountDownwardPositions(Direction dir, const GridState &state, int magicNumber) {
        if (state.positions == 0) return 0;

        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
        int downwardCount = 0;

        for (int i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != magicNumber) continue;

            if (PositionGetInteger(POSITION_TYPE) == posType) {
                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);

                // BUY: downward = positions below highest (not at higherPrice)
                // SELL: downward = positions above lowest (not at lowerPrice)
                if (dir == DIR_BUY) {
                    if (openPrice < state.higherPrice - 0.00001) {  // Small tolerance
                        downwardCount++;
                    }
                } else {
                    if (openPrice > state.lowerPrice + 0.00001) {  // Small tolerance
                        downwardCount++;
                    }
                }
            }
        }

        return downwardCount;
    }

    //+------------------------------------------------------------------+
    //| Close most losing position (by profit/loss)                      |
    //| Finds the position with the WORST profit (most negative)         |
    //| Strategy: Limit loss to ~1 rowPrice per position (linear, not    |
    //|           triangular). Closing the worst also prevents infinite  |
    //|           loop by updating lowerPrice/higherPrice to current.    |
    //+------------------------------------------------------------------+
    void CloseMostLosingPosition(Direction dir, int magicNumber) {
        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

        ulong targetTicket = 0;
        double targetPrice = 0;
        double worstProfit = 0;  // Start at 0, looking for most negative

        // Find position with WORST profit (most negative = most losing)
        for (int i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != magicNumber) continue;

            if (PositionGetInteger(POSITION_TYPE) == posType) {
                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
                double profit = PositionGetDouble(POSITION_PROFIT);
                ulong ticket = PositionGetInteger(POSITION_TICKET);

                // Find the position with most negative profit (worst loss)
                if (targetTicket == 0 || profit < worstProfit) {
                    targetTicket = ticket;
                    targetPrice = openPrice;
                    worstProfit = profit;
                }
            }
        }

        if (targetTicket > 0) {
            PrintFormat("[INCUBATION-LIFT] %s: Closing most losing position #%I64u at %.5f (profit=%.2f) to limit loss",
                        (dir == DIR_BUY) ? "BUY" : "SELL", targetTicket, targetPrice, worstProfit);
            m_executor.ClosePosition(targetTicket);
        } else {
            PrintFormat("[INCUBATION-LIFT] %s: No positions found to close",
                        (dir == DIR_BUY) ? "BUY" : "SELL");
        }
    }

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CGridIncubation(CTradeExecutor &executor, CZoneManager &zoneManager) {
        m_executor = &executor;
        m_zoneManager = &zoneManager;
    }

    //+------------------------------------------------------------------+
    //| Handle incubation limit (max 1 downward allowed)                |
    //| Predicts if new position at newPrice would be 2nd downward      |
    //| Returns true if handled, false if should proceed with open       |
    //| Strategy: Allow first downward, block second downward           |
    //| Cost per failed attempt: 2X instead of 3X                       |
    //+------------------------------------------------------------------+
    bool HandleLimit(Direction dir, GridState &state, const TrendData &trend, int magicNumber, double newPrice) {
        // Only applies during incubation (positions < INCUBATION_THRESHOLD)
        if (state.positions >= INCUBATION_THRESHOLD) return false;

        // Count CURRENT downward positions
        int currentDownward = CountDownwardPositions(dir, state, magicNumber);

        // Check if NEW position will be downward
        bool newWillBeDownward = false;
        if (dir == DIR_BUY) {
            // BUY: downward if below higherPrice
            newWillBeDownward = (newPrice < state.higherPrice - 0.00001);
        } else {
            // SELL: downward if above lowerPrice
            newWillBeDownward = (newPrice > state.lowerPrice + 0.00001);
        }

        // Calculate FUTURE downward count (after opening new position)
        int futureDownward = currentDownward + (newWillBeDownward ? 1 : 0);

        // MAX 1 DOWNWARD: If new position would be 2nd downward, handle before opening
        // This prevents reaching 3 positions (cost 3X), limiting to 2 positions (cost 2X)
        if (futureDownward >= 2) {
            PrintFormat("[INCUBATION-LIMIT] %s grid: current=%d downward, new @ %.5f would be downward=%s, future=%d/1 limit",
                        (dir == DIR_BUY) ? "BUY" : "SELL",
                        currentDownward, newPrice,
                        newWillBeDownward ? "YES" : "NO",
                        futureDownward);

            // Check if there's favorable trend
            bool hasFavorableTrend = false;
            if (dir == DIR_BUY) {
                hasFavorableTrend = (trend.maSuperFastPrice > trend.maFastPrice);
            } else {
                hasFavorableTrend = (trend.maSuperFastPrice < trend.maFastPrice);
            }

            if (hasFavorableTrend) {
                // Close most losing position to "lift" grid, keep incubating
                PrintFormat("[INCUBATION-LIMIT] Favorable trend detected, lifting grid (close most losing, skip 2nd downward)");
                CloseMostLosingPosition(dir, magicNumber);
            } else {
                // No favorable trend, close entire grid
                PrintFormat("[INCUBATION-LIMIT] No favorable trend, aborting grid (cost: 2X instead of 3X)");
                m_executor.CloseAllPositions(dir, false, 0);
                m_zoneManager.ResetZone(dir);
            }

            return true; // Handled, don't open 2nd downward position
        }

        return false; // Within limit, can proceed
    }

    //+------------------------------------------------------------------+
    //| Get downward count for display                                   |
    //+------------------------------------------------------------------+
    int GetDownwardCount(Direction dir, const GridState &state, int magicNumber) {
        return CountDownwardPositions(dir, state, magicNumber);
    }

    //+------------------------------------------------------------------+
    //| Check profit protection in incubation                            |
    //| Strategy: Take profit when trend reverses to avoid losing gains  |
    //| Called every tick to detect early reversals with profit          |
    //| Returns true if closed with profit, false otherwise              |
    //+------------------------------------------------------------------+
    bool CheckProfitProtection(Direction dir, GridState &state, const GridConfig &config, const TrendData &trend, int magicNumber) {
        // Only applies during incubation (positions < INCUBATION_THRESHOLD)
        if (state.positions >= INCUBATION_THRESHOLD) return false;

        // Need at least 1 position to have profit
        if (state.positions < 1) return false;

        // Must be in profit
        if (state.balance <= 0) return false;

        // Require minimum profit (30% of targetProfit to filter noise)
        double minProfit = state.targetProfit * 0.3;
        if (state.balance < minProfit) return false;

        // Check if trend turned UNFAVORABLE (key indicator of reversal)
        bool trendUnfavorable = false;
        if (dir == DIR_BUY) {
            // BUY: unfavorable when superfast drops below fast
            trendUnfavorable = (trend.maSuperFastPrice < trend.maFastPrice);
        } else {
            // SELL: unfavorable when superfast rises above fast
            trendUnfavorable = (trend.maSuperFastPrice > trend.maFastPrice);
        }

        if (!trendUnfavorable) return false; // Trend still favorable, keep position

        // Confirm reversal: price has retraced from favorable extreme
        double currentPrice = (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_BID) :  // Use BID for valuation
            SymbolInfoDouble(_Symbol, SYMBOL_ASK);

        double retraceDistance = 0;
        if (dir == DIR_BUY) {
            // BUY: retrace = higherPrice - currentPrice (falling from peak)
            retraceDistance = state.higherPrice - currentPrice;
        } else {
            // SELL: retrace = currentPrice - lowerPrice (rising from bottom)
            retraceDistance = currentPrice - state.lowerPrice;
        }

        // Require significant retracement (50% of rowPrice) to confirm reversal
        double minRetracement = config.rowPrice * 0.5;
        if (retraceDistance < minRetracement) return false;

        // All conditions met: In profit, trend reversed, price retracing
        // Close grid with profit to protect gains
        PrintFormat("[INCUBATION-PROFIT-PROTECTION] %s grid: balance=%.2f (>%.2f min), trend REVERSED, retrace=%.5f (>%.5f)",
                    (dir == DIR_BUY) ? "BUY" : "SELL",
                    state.balance, minProfit, retraceDistance, minRetracement);
        PrintFormat("[INCUBATION-PROFIT-PROTECTION] Closing entire grid to lock profit (%.2f) before reversal erases gains",
                    state.balance);

        m_executor.CloseAllPositions(dir, false, 0);
        m_zoneManager.ResetZone(dir);

        PrintFormat("[INCUBATION-PROFIT-PROTECTION] SUCCESS: Closed with profit %.2f instead of waiting for loss",
                    state.balance);

        return true; // Profit protected
    }

    //+------------------------------------------------------------------+
    //| Check balance limit in incubation (configurable maxLooseTimes)  |
    //| Strategy: Linear losses, quadratic gains                         |
    //| Called every tick to ensure losses don't exceed mlt×targetProfit|
    //| Returns true if action taken, false otherwise                    |
    //+------------------------------------------------------------------+
    bool CheckBalanceLimit(Direction dir, GridState &state, const GridConfig &config, const TrendData &trend, int magicNumber) {
        // Only applies during incubation (positions < INCUBATION_THRESHOLD)
        if (state.positions >= INCUBATION_THRESHOLD) return false;

        // Need at least 2 positions for this scenario
        if (state.positions < 2) return false;

        // Calculate loss threshold (configurable multiplier)
        double lossThreshold = config.maxLooseTimes * state.targetProfit;

        // Check if balance has reached -mlt×targetProfit
        if (state.balance <= -lossThreshold) {
            PrintFormat("[INCUBATION-BALANCE-LIMIT] %s grid: positions=%d, balance=%.2f <= -%.2f (%.1fX loss limit reached)",
                        (dir == DIR_BUY) ? "BUY" : "SELL",
                        state.positions, state.balance, lossThreshold, config.maxLooseTimes);

            // Check if there's favorable trend
            bool hasFavorableTrend = false;
            if (dir == DIR_BUY) {
                hasFavorableTrend = (trend.maSuperFastPrice > trend.maFastPrice);
            } else {
                hasFavorableTrend = (trend.maSuperFastPrice < trend.maFastPrice);
            }

            if (hasFavorableTrend) {
                // Close ONLY the most losing position, keep the other
                // This maintains 1 position in incubation (type "a" scenario)
                PrintFormat("[INCUBATION-BALANCE-LIMIT] Favorable trend - closing most losing position, keeping others");
                CloseMostLosingPosition(dir, magicNumber);
                PrintFormat("[INCUBATION-BALANCE-LIMIT] Result: %d position(s) remaining, linear loss limited to ~%.1fX",
                            state.positions - 1, config.maxLooseTimes);
            } else {
                // No favorable trend, close entire grid
                // Loss limited to ~mlt×targetProfit
                PrintFormat("[INCUBATION-BALANCE-LIMIT] No favorable trend - closing entire grid, loss limited to %.1fX",
                            config.maxLooseTimes);
                m_executor.CloseAllPositions(dir, false, 0);
                m_zoneManager.ResetZone(dir);
            }

            return true; // Action taken
        }

        return false; // No action needed
    }
};

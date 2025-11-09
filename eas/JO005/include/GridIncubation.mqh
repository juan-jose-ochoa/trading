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
//| Strategy: Allow max 1 downward position                         |
//| When attempting to open 2nd downward (3rd total position):      |
//| - If MA favorable: Close most losing, skip new downward         |
//| - If no favorable trend: Close entire grid                      |
//| Result: Maximum loss per attempt = 2X, not 3X (triangular)      |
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
    //| Close most losing position (extreme downward)                    |
    //| For BUY: closes LOWEST price position (most loss)                |
    //| For SELL: closes HIGHEST price position (most loss)              |
    //| Strategy: "Lift" the grid upward by removing worst position      |
    //+------------------------------------------------------------------+
    void CloseMostLosingPosition(Direction dir, int magicNumber) {
        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

        ulong targetTicket = 0;
        double targetPrice = 0;
        double worstProfit = DBL_MAX;

        // Find position at extreme downward (most losing)
        for (int i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != magicNumber) continue;

            if (PositionGetInteger(POSITION_TYPE) == posType) {
                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
                double profit = PositionGetDouble(POSITION_PROFIT);
                ulong ticket = PositionGetInteger(POSITION_TICKET);

                // BUY: find LOWEST price (most downward, most loss)
                // SELL: find HIGHEST price (most downward, most loss)
                if (targetTicket == 0) {
                    targetTicket = ticket;
                    targetPrice = openPrice;
                    worstProfit = profit;
                } else {
                    if ((dir == DIR_BUY && openPrice < targetPrice) ||
                        (dir == DIR_SELL && openPrice > targetPrice)) {
                        targetTicket = ticket;
                        targetPrice = openPrice;
                        worstProfit = profit;
                    }
                }
            }
        }

        if (targetTicket > 0) {
            PrintFormat("[INCUBATION-LIFT] %s: Closing most losing position #%I64u at %.5f (profit=%.2f) to lift grid",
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
    //| Check balance limit in incubation (cut losses at -1X)           |
    //| Strategy: Linear losses, quadratic gains                         |
    //| Called every tick to ensure losses don't exceed 1 rowPrice      |
    //| Returns true if action taken, false otherwise                    |
    //+------------------------------------------------------------------+
    bool CheckBalanceLimit(Direction dir, GridState &state, const TrendData &trend, int magicNumber) {
        // Only applies during incubation (positions < INCUBATION_THRESHOLD)
        if (state.positions >= INCUBATION_THRESHOLD) return false;

        // Need at least 2 positions for this scenario
        if (state.positions < 2) return false;

        // Check if balance has reached -1X (equivalent to -1 rowPrice in loss)
        // This ensures linear losses while allowing quadratic gains
        if (state.balance <= -state.targetProfit) {
            PrintFormat("[INCUBATION-BALANCE-LIMIT] %s grid: positions=%d, balance=%.2f <= -%.2f (loss limit reached)",
                        (dir == DIR_BUY) ? "BUY" : "SELL",
                        state.positions, state.balance, state.targetProfit);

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
                PrintFormat("[INCUBATION-BALANCE-LIMIT] Result: %d position(s) remaining, linear loss limited to ~1X",
                            state.positions - 1);
            } else {
                // No favorable trend, close entire grid
                // Loss limited to ~1X total (since balance is at -1 targetProfit)
                PrintFormat("[INCUBATION-BALANCE-LIMIT] No favorable trend - closing entire grid, loss limited to 1X");
                m_executor.CloseAllPositions(dir, false, 0);
                m_zoneManager.ResetZone(dir);
            }

            return true; // Action taken
        }

        return false; // No action needed
    }
};

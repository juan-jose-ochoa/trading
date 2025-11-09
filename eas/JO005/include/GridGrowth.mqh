//+------------------------------------------------------------------+
//|                                                  GridGrowth.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|                Grid growth phase logic (≥ 3 positions)           |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"
#include "TradeExecutor.mqh"
#include "ZoneManager.mqh"

//+------------------------------------------------------------------+
//| Grid Growth Manager - Handles grids with ≥ 3 positions          |
//| Strategy: Zone-based, minimize reopen cost                      |
//+------------------------------------------------------------------+
class CGridGrowth {
private:
    CTradeExecutor*   m_executor;
    CZoneManager*     m_zoneManager;

    //+------------------------------------------------------------------+
    //| Close least profitable position (growth reduce strategy)         |
    //| For BUY: closes highest price position (least profit)            |
    //| For SELL: closes lowest price position (least profit)            |
    //| Strategy: Minimize reopen cost (EA likely reopens similar pos)   |
    //+------------------------------------------------------------------+
    void CloseLeastProfitablePosition(Direction dir, int magicNumber) {
        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

        ulong targetTicket = 0;
        double targetPrice = 0;
        double leastProfit = DBL_MAX;

        // Find position with least profit (closest to current price but in profit)
        for (int i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != magicNumber) continue;

            if (PositionGetInteger(POSITION_TYPE) == posType) {
                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
                double profit = PositionGetDouble(POSITION_PROFIT);
                ulong ticket = PositionGetInteger(POSITION_TICKET);

                // Only consider positions in profit
                if (profit > 0) {
                    // BUY: highest price (below current) = least profit
                    // SELL: lowest price (above current) = least profit
                    if ((dir == DIR_BUY && openPrice > targetPrice) ||
                        (dir == DIR_SELL && (targetPrice == 0 || openPrice < targetPrice))) {
                        targetTicket = ticket;
                        targetPrice = openPrice;
                        leastProfit = profit;
                    }
                }
            }
        }

        if (targetTicket > 0) {
            PrintFormat("[GROWTH-REDUCE] %s: Closing least profitable position #%I64u at %.5f (profit=%.2f)",
                        (dir == DIR_BUY) ? "BUY" : "SELL", targetTicket, targetPrice, leastProfit);
            m_executor.ClosePosition(targetTicket);
        } else {
            PrintFormat("[GROWTH-REDUCE] %s: No profitable positions to close, closing entire grid",
                        (dir == DIR_BUY) ? "BUY" : "SELL");
            m_executor.CloseAllPositions(dir, false, 0);
            m_zoneManager.ResetZone(dir);
        }
    }

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CGridGrowth(CTradeExecutor &executor, CZoneManager &zoneManager) {
        m_executor = &executor;
        m_zoneManager = &zoneManager;
    }

    //+------------------------------------------------------------------+
    //| Process zone-based strategy for growth phase                     |
    //+------------------------------------------------------------------+
    void ProcessZones(Direction dir, GridState &state, const GridConfig &config) {
        if (state.positions == 0) {
            return;  // No grid to process
        }

        // Only applies to growth phase (positions >= INCUBATION_THRESHOLD)
        if (state.positions < INCUBATION_THRESHOLD) {
            m_zoneManager.MarkIncubation(dir);
            return;
        }

        // GROWTH PHASE: Apply full zone-based strategy
        // Get current zone
        GridZone currentZone = m_zoneManager.GetCurrentZone(dir, state.balance, state.positions, state.targetProfit, config.maxLoss);
        GridZone lastZone = m_zoneManager.GetLastZone(dir);

        // First evaluation after leaving incubation - initialize tracking
        if (m_zoneManager.IsFirstMatureEvaluation(dir)) {
            double thAAA, thAA, thAPlus, thB;
            m_zoneManager.GetZoneThresholds(state.positions, state.targetProfit, thAAA, thAA, thAPlus, thB);

            PrintFormat("[GROWTH-START] %s grid entered growth phase with %d positions, zone=%s",
                        (dir == DIR_BUY) ? "BUY" : "SELL", state.positions,
                        m_zoneManager.ZoneToString(currentZone));
            PrintFormat("[GROWTH-START] TP=%.2f Balance=%.2f | AAA≥%.2f AA≥%.2f A+≥%.2f A-≥%.2f B≥%.2f",
                        state.targetProfit, state.balance, thAAA, thAA, thAPlus, thB, 0.0);

            m_zoneManager.UpdateZone(dir, currentZone);
            m_zoneManager.ClearFirstMature(dir);
            return;
        }

        // Check if should close due to zone degradation
        if (m_zoneManager.ShouldCloseGrid(dir, currentZone, state)) {
            // Close entire grid (take profits)
            double thAAA, thAA, thAPlus, thB;
            m_zoneManager.GetZoneThresholds(state.positions, state.targetProfit, thAAA, thAA, thAPlus, thB);

            PrintFormat("[GROWTH-CLOSE] %s grid closing due to zone degradation: %s → %s",
                        (dir == DIR_BUY) ? "BUY" : "SELL",
                        m_zoneManager.ZoneToString(lastZone),
                        m_zoneManager.ZoneToString(currentZone));
            PrintFormat("[GROWTH-CLOSE] TP=%.2f Balance=%.2f | AAA≥%.2f AA≥%.2f A+≥%.2f A-≥%.2f B≥%.2f",
                        state.targetProfit, state.balance, thAAA, thAA, thAPlus, thB, 0.0);

            m_executor.CloseAllPositions(dir, false, 0);
            m_executor.DeleteAllPendingOrders(dir);
            m_zoneManager.ResetZone(dir);
            return;
        }

        // Update tracked zone if transition is allowed
        if (m_zoneManager.IsAllowedTransition(lastZone, currentZone)) {
            // Log zone improvements
            if (currentZone > lastZone) {
                PrintFormat("[GROWTH-IMPROVE] %s grid: %s → %s (positions=%d, balance=%.2f)",
                            (dir == DIR_BUY) ? "BUY" : "SELL",
                            m_zoneManager.ZoneToString(lastZone),
                            m_zoneManager.ZoneToString(currentZone),
                            state.positions, state.balance);
            }
            m_zoneManager.UpdateZone(dir, currentZone);
        }
    }
};

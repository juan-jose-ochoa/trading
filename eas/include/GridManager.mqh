//+------------------------------------------------------------------+
//|                                                  GridManager.mqh |
//|                                  Copyright 2025, Juan Jose Ochoa |
//|      Consolidated grid logic - replaces checkBuy/checkSell       |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Juan Jose Ochoa"
#property strict

#include "Config.mqh"
#include "TradeExecutor.mqh"

//+------------------------------------------------------------------+
//| Helper functions                                                  |
//+------------------------------------------------------------------+
double priceToPips(double price) {
    return NormalizeDouble(price, _Digits) / _Point;
}

double pipsToPrice(double pips) {
    return NormalizeDouble(pips * _Point, _Digits);
}

//+------------------------------------------------------------------+
//| Grid Manager class                                               |
//+------------------------------------------------------------------+
class CGridManager {
private:
    EAConfig*         m_config;
    CTradeExecutor*   m_executor;
    double            m_bidHistory[];

    //+------------------------------------------------------------------+
    //| Update grid metrics from open positions                          |
    //+------------------------------------------------------------------+
    void UpdateGridMetrics(Direction dir, GridState &state, const GridConfig &config) {
        state.Reset();

        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
        ENUM_ORDER_TYPE stopType = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;

        // Count positions and calculate metrics
        int i;
        for (i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != m_config.magicNumber) continue;

            if (PositionGetInteger(POSITION_TYPE) == posType) {
                state.positions++;

                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
                datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
                ulong ticket = PositionGetInteger(POSITION_TICKET);

                // Track price extremes
                if (state.absoluteExtremePrice == 0) {
                    state.absoluteExtremePrice = openPrice;
                    state.higherPrice = openPrice;
                    state.lowerPrice = openPrice;
                } else {
                    if (dir == DIR_BUY) {
                        if (openPrice < state.absoluteExtremePrice) {
                            state.absoluteExtremePrice = openPrice;
                        }
                    } else {
                        if (openPrice > state.absoluteExtremePrice) {
                            state.absoluteExtremePrice = openPrice;
                        }
                    }

                    if (openPrice > state.higherPrice) state.higherPrice = openPrice;
                    if (openPrice < state.lowerPrice || state.lowerPrice == 0) state.lowerPrice = openPrice;
                }

                // Track oldest position
                if (state.olderTime == 0 || openTime < state.olderTime) {
                    state.olderTime = openTime;
                    state.olderTicket = ticket;
                }

                // Calculate profit/loss (commission not available for open positions in MT5)
                double profit = PositionGetDouble(POSITION_PROFIT) +
                                PositionGetDouble(POSITION_SWAP);

                if (profit < 0) {
                    state.loss += profit;
                } else {
                    state.profit += profit;
                }
            }
        }

        // Count pending orders
        for (i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if (ticket == 0) continue;
            if (OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
            if (OrderGetInteger(ORDER_MAGIC) != m_config.magicNumber) continue;

            if (OrderGetInteger(ORDER_TYPE) == stopType) {
                state.pendingOrders++;
            }
        }

        // Calculate derived metrics
        state.balance = state.profit + state.loss;

        if (state.balance > 0 && state.profit > 0) {
            state.balanceProfitRatio = 100.0 * state.balance / state.profit;
        } else {
            state.balanceProfitRatio = 0;
        }

        // Calculate grid dimensions
        if (state.higherPrice > 0 && state.lowerPrice > 0) {
            state.height = (int)priceToPips(state.higherPrice - state.lowerPrice);
        }

        if (state.olderTime > 0) {
            state.width = (int)(TimeCurrent() - state.olderTime) / (60 * 60 * 24);
        }

        // Calculate target profit
        double lots = m_executor.GetLotSize(config.risk);
        state.targetProfit = config.takeProfitPips * lots * m_config.pipsToPriceFactor;
    }

    //+------------------------------------------------------------------+
    //| Calculate potential profit if price reaches extreme               |
    //+------------------------------------------------------------------+
    double CalculatePotentialProfit(Direction dir, double referencePrice) {
        double pp = 0;
        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
        ENUM_ORDER_TYPE stopType = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;

        // Positions
        int i;
        for (i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != m_config.magicNumber) continue;

            if (PositionGetInteger(POSITION_TYPE) == posType) {
                double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
                double lots = PositionGetDouble(POSITION_VOLUME);

                double priceDiff = (dir == DIR_BUY) ?
                    (openPrice - referencePrice) :
                    (referencePrice - openPrice);

                pp += priceToPips(priceDiff) * lots * m_config.pipsToPriceFactor;
            }
        }

        // Pending orders
        for (i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if (ticket == 0) continue;
            if (OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
            if (OrderGetInteger(ORDER_MAGIC) != m_config.magicNumber) continue;

            if (OrderGetInteger(ORDER_TYPE) == stopType) {
                double openPrice = OrderGetDouble(ORDER_PRICE_OPEN);
                double lots = OrderGetDouble(ORDER_VOLUME_CURRENT);

                double priceDiff = (dir == DIR_BUY) ?
                    (openPrice - referencePrice) :
                    (referencePrice - openPrice);

                pp += priceToPips(priceDiff) * lots * m_config.pipsToPriceFactor;
            }
        }

        return pp;
    }

    //+------------------------------------------------------------------+
    //| Check if should open new grid position                            |
    //+------------------------------------------------------------------+
    bool ShouldOpenNewPosition(Direction dir, const GridState &state, const GridConfig &config, const TrendData &trend, double &outPrice) {
        double currentPrice = (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_BID) :
            SymbolInfoDouble(_Symbol, SYMBOL_ASK);

        // First position (WITH-TREND strategy)
        // Requires slopeSlow momentum in the trading direction
        if (state.positions == 0) {
            if ((dir == DIR_BUY && trend.slopeSlow > 0) ||
                (dir == DIR_SELL && trend.slopeSlow < 0)) {
                outPrice = currentPrice;
                return true;
            }
            return false;
        }

        // Calculate distance from last position
        double distance = (dir == DIR_BUY) ?
            priceToPips(currentPrice - state.higherPrice) :
            priceToPips(state.lowerPrice - currentPrice);

        // Check if should open in trending mode
        if (trend.trending == (dir == DIR_BUY ? TR_BUY : TR_SELL)) {
            if (distance > config.takeProfitPips) {
                outPrice = currentPrice;
                return true;
            }
        }
        // Regular grid mode
        else if (trend.trending == TR_NONE) {
            if (distance > config.takeProfitPips) {
                outPrice = currentPrice;
                return true;
            }
        }

        return false;
    }

    //+------------------------------------------------------------------+
    //| Check if should place pending orders                              |
    //+------------------------------------------------------------------+
    bool ShouldPlacePendingOrder(Direction dir, const GridState &state, const GridConfig &config, double &outPrice) {
        if (state.lowerPrice == 0 || state.higherPrice == 0) {
            return false;
        }

        // Use the price that matters for validation:
        // SELL STOP validates against BID (must be below BID)
        // BUY STOP validates against ASK (must be above ASK)
        double currentPrice = (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
            SymbolInfoDouble(_Symbol, SYMBOL_BID);

        // For SELL: use higherPrice, place orders BELOW current price as price rises
        // For BUY: use lowerPrice, place orders ABOVE current price as price falls
        double referencePrice = (dir == DIR_BUY) ? state.lowerPrice : state.higherPrice;
        double distance = (dir == DIR_BUY) ?
            priceToPips(referencePrice - currentPrice) :
            priceToPips(currentPrice - referencePrice);

        if (distance > 0) {
            int times = (int)(distance / config.takeProfitPips);
            double mod = MathMod(distance, config.takeProfitPips);

            // Need extra distance (mod) to ensure STOP order will be valid
            // For SELL: price must be above the SELL STOP level
            // For BUY: price must be below the BUY STOP level
            if (times >= 1 && mod > RETRACE_BUFFER_PIPS) {
                // Calculate level between reference and current price
                // SELL STOP: place at grid level (reference + spacing), below current price
                // BUY STOP: place at adjusted level (reference - spacing + mod), above current price
                outPrice = (dir == DIR_BUY) ?
                    NormalizeDouble(referencePrice - pipsToPrice(config.takeProfitPips * times) + pipsToPrice(mod), _Digits) :
                    NormalizeDouble(referencePrice + pipsToPrice(config.takeProfitPips * times), _Digits);
                return true;
            }
        }

        return false;
    }

public:
    //+------------------------------------------------------------------+
    //| Constructor                                                       |
    //+------------------------------------------------------------------+
    CGridManager(EAConfig &config, CTradeExecutor &executor) {
        m_config = &config;
        m_executor = &executor;
        ArrayResize(m_bidHistory, BID_HISTORY_SIZE);
        ArrayInitialize(m_bidHistory, 0);
    }

    //+------------------------------------------------------------------+
    //| Update bid history for retrace detection                          |
    //+------------------------------------------------------------------+
    void UpdateBidHistory() {
        int count = ArraySize(m_bidHistory);
        if (count >= BID_HISTORY_SIZE) {
            ArrayCopy(m_bidHistory, m_bidHistory, 1, 0, count - 1);
            m_bidHistory[0] = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        }
    }

    //+------------------------------------------------------------------+
    //| Check grid (consolidated checkBuy/checkSell)                      |
    //+------------------------------------------------------------------+
    void CheckGrid(Direction dir, GridState &state, const GridConfig &config, const TrendData &trend, bool canTrade) {
        int i;  // Declare once for all loops in this function

        // Update all metrics
        UpdateGridMetrics(dir, state, config);

        // Calculate potential profit
        state.potentialProfit = CalculatePotentialProfit(dir, state.absoluteExtremePrice);

        if (state.balance <= 0) {
            state.balancePotentialProfitRatio = 0;
        } else if (state.balancePotentialProfitRatio <= 0 || state.balance > state.potentialProfit) {
            state.balancePotentialProfitRatio = 100;
        } else {
            state.balancePotentialProfitRatio = 100.0 * state.balance / state.potentialProfit;
        }

        // Handle overflow (close oldest position)
        if (state.balance < 0 &&
            (state.width > config.maxWidthDays || state.height > config.maxHeightPips)) {

            // Log detailed overflow information
            string reason = (state.width > config.maxWidthDays) ?
                StringFormat("MAX WIDTH (%d > %d days)", state.width, config.maxWidthDays) :
                StringFormat("MAX HEIGHT (%d > %d pips)", state.height, config.maxHeightPips);

            PrintFormat("=== OVERFLOW PROTECTION ===");
            PrintFormat("[LOSS-OVERFLOW] %s - Closing oldest position #%I64u",
                        (dir == DIR_BUY) ? "BUY" : "SELL", state.olderTicket);
            PrintFormat("[LOSS-OVERFLOW] Reason: %s", reason);
            PrintFormat("[LOSS-OVERFLOW] Balance: %.2f | Positions: %d | Pending: %d",
                        state.balance, state.positions, state.pendingOrders);
            PrintFormat("[LOSS-OVERFLOW] Grid size: %d days × %d pips", state.width, state.height);
            PrintFormat("===========================");

            // Create chart marker (X symbol for STOP/LOSS)
            string objName = StringFormat("OVERFLOW_%s_%d", (dir == DIR_BUY) ? "BUY" : "SELL", (int)TimeCurrent());
            double price = (dir == DIR_BUY) ?
                SymbolInfoDouble(_Symbol, SYMBOL_BID) :
                SymbolInfoDouble(_Symbol, SYMBOL_ASK);

            ObjectCreate(0, objName, OBJ_ARROW_STOP, 0, TimeCurrent(), price);
            ObjectSetInteger(0, objName, OBJPROP_COLOR, clrRed);
            ObjectSetInteger(0, objName, OBJPROP_WIDTH, 5);
            ObjectSetString(0, objName, OBJPROP_TEXT, StringFormat("OVERFLOW: %s", reason));

            m_executor.ClosePosition(state.olderTicket);
        }

        // Open new positions if needed
        if (canTrade) {
            double price = 0;
            if (ShouldOpenNewPosition(dir, state, config, trend, price)) {
                double lots = m_executor.GetLotSize(config.risk);
                m_executor.OpenPosition(dir, lots);
            }

            // Place pending orders (with volatility filter)
            if (ShouldPlacePendingOrder(dir, state, config, price)) {
                // Check if order already exists at this price
                bool exists = false;
                ENUM_ORDER_TYPE stopType = (dir == DIR_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
                int totalOrders = OrdersTotal();

                for (i = totalOrders - 1; i >= 0; i--) {
                    ulong ticket = OrderGetTicket(i);
                    if (ticket == 0) continue;

                    string orderSymbol = OrderGetString(ORDER_SYMBOL);
                    long orderMagic = OrderGetInteger(ORDER_MAGIC);
                    long orderType = OrderGetInteger(ORDER_TYPE);

                    if (orderSymbol != _Symbol) continue;
                    if (orderMagic != m_config.magicNumber) continue;
                    if (orderType != stopType) continue;

                    double orderPrice = OrderGetDouble(ORDER_PRICE_OPEN);
                    double priceDiff = MathAbs(priceToPips(orderPrice - price));
                    double buffer = config.takeProfitPips * 1.05;  // 5% margin

                    if (priceDiff <= buffer) {
                        exists = true;
                        break;
                    }
                }

                if (!exists) {
                    double lots = m_executor.GetLotSize(config.risk);
                    m_executor.PlacePendingOrder(dir, price, lots);
                }
            }
        }

        // Check for profitable closes on retrace (ALWAYS active)
        // Unified strategy: Close entire grid when retrace detected AND balance > expectedGridProfit
        bool hasRetrace = CheckRetrace(dir, config.retracePips);

        if (hasRetrace && state.positions > 0) {
            // Calculate expected profit dynamically based on CURRENT position count
            double expectedProfit = state.targetProfit * state.positions;

            // Apply 50% bonus if trending and ask50PctMoreOnTrending is enabled
            if (config.ask50PctMoreOnTrending) {
                Trade requiredTrade = (dir == DIR_BUY) ? TRADE_BUY : TRADE_SELL;
                if (requiredTrade == TRADE_BUY || requiredTrade == TRADE_SELL) {
                    expectedProfit *= 1.5;
                }
            }

            // Close entire grid if total balance exceeds expected profit
            if (state.balance > expectedProfit) {
                PrintFormat("=== RETRACE GRID CLOSE ===");
                PrintFormat("[RETRACE-CLOSE] %s grid - Balance: $%.2f > Expected: $%.2f",
                            (dir == DIR_BUY) ? "BUY" : "SELL", state.balance, expectedProfit);
                PrintFormat("[RETRACE-CLOSE] Positions: %d | Pending: %d | Retrace: %.5f",
                            state.positions, state.pendingOrders, config.retracePrice);
                PrintFormat("==========================");

                // Create chart marker for retrace close
                string objName = StringFormat("RETRACE_%s_%d", (dir == DIR_BUY) ? "BUY" : "SELL", (int)TimeCurrent());
                double price = (dir == DIR_BUY) ?
                    SymbolInfoDouble(_Symbol, SYMBOL_BID) :
                    SymbolInfoDouble(_Symbol, SYMBOL_ASK);

                ObjectCreate(0, objName, OBJ_ARROW_THUMB_UP, 0, TimeCurrent(), price);
                ObjectSetInteger(0, objName, OBJPROP_COLOR, clrGreen);
                ObjectSetInteger(0, objName, OBJPROP_WIDTH, 4);
                ObjectSetString(0, objName, OBJPROP_TEXT,
                                StringFormat("RETRACE CLOSE: $%.2f (%.0f%%)",
                                             state.balance, (state.balance / expectedProfit) * 100));

                // Close all positions and pending orders
                m_executor.CloseAllPositions(dir, false, 0);
                m_executor.DeleteAllPendingOrders(dir);
            }
        }
    }

    //+------------------------------------------------------------------+
    //| Check for price retrace                                           |
    //+------------------------------------------------------------------+
    bool CheckRetrace(Direction dir, double retracePips) {
        double current = (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_BID) :
            SymbolInfoDouble(_Symbol, SYMBOL_ASK);

        double extreme = current;
        int size = ArraySize(m_bidHistory);

        int i;
        for (i = 0; i < size; i++) {
            if (m_bidHistory[i] == 0) continue;

            if (dir == DIR_BUY) {
                if (m_bidHistory[i] > extreme) extreme = m_bidHistory[i];
            } else {
                if (m_bidHistory[i] < extreme) extreme = m_bidHistory[i];
            }
        }

        double movement = MathAbs(priceToPips(extreme - current));
        return movement > retracePips;
    }

    //+------------------------------------------------------------------+
    //| Reduce grid size (consolidated reduceBuySize/reduceSellSize)     |
    //+------------------------------------------------------------------+
    void ReduceGridSize(Direction dir, GridState &state, const GridConfig &config) {
        if (!config.reduceSize) return;
        if (state.positions + state.pendingOrders < MIN_POSITIONS_FOR_REDUCE) return;

        // If balance >= target, close everything
        if (state.balance >= state.targetProfit) {
            m_executor.DeleteAllPendingOrders(dir);
            m_executor.CloseAllPositions(dir, false, 0);
            return;
        }

        // Find winning positions and max losing position
        double totalWinning = 0;
        double maxLosing = 0;
        ulong maxLosingTicket = 0;
        ulong winningTickets[];

        ENUM_POSITION_TYPE posType = (dir == DIR_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

        int i;
        for (i = PositionsTotal() - 1; i >= 0; i--) {
            if (PositionGetSymbol(i) != _Symbol) continue;
            if (PositionGetInteger(POSITION_MAGIC) != m_config.magicNumber) continue;
            if (PositionGetInteger(POSITION_TYPE) != posType) continue;

            double profit = PositionGetDouble(POSITION_PROFIT) +
                            PositionGetDouble(POSITION_SWAP);

            if (profit > 0) {
                totalWinning += profit;
                int size = ArraySize(winningTickets);
                ArrayResize(winningTickets, size + 1);
                winningTickets[size] = PositionGetInteger(POSITION_TICKET);
            } else {
                if (maxLosingTicket == 0 || profit < maxLosing) {
                    maxLosing = profit;
                    maxLosingTicket = PositionGetInteger(POSITION_TICKET);
                }
            }
        }

        // No losing positions, nothing to do
        if (maxLosingTicket == 0) return;

        // Not enough profit to cover max loss + target
        if (MathAbs(maxLosing) + state.targetProfit >= totalWinning) return;

        // Log detailed reduce size information
        int winningCount = ArraySize(winningTickets);
        double netResult = totalWinning + maxLosing;  // maxLosing is negative

        PrintFormat("=== REDUCE GRID SIZE ===");
        PrintFormat("[LOSS-REDUCE] %s - Reducing grid to minimize losses",
                    (dir == DIR_BUY) ? "BUY" : "SELL");
        PrintFormat("[LOSS-REDUCE] Winning positions: %d (Total: $%.2f)", winningCount, totalWinning);
        PrintFormat("[LOSS-REDUCE] Worst losing position #%I64u: $%.2f", maxLosingTicket, maxLosing);
        PrintFormat("[LOSS-REDUCE] Net result after close: $%.2f", netResult);
        PrintFormat("[LOSS-REDUCE] Target profit: $%.2f | Balance before: $%.2f",
                    state.targetProfit, state.balance);
        PrintFormat("[LOSS-REDUCE] Positions: %d → %d", state.positions, state.positions - winningCount - 1);
        PrintFormat("========================");

        // Create chart marker (warning sign)
        string objName = StringFormat("REDUCE_%s_%d", (dir == DIR_BUY) ? "BUY" : "SELL", (int)TimeCurrent());
        double price = (dir == DIR_BUY) ?
            SymbolInfoDouble(_Symbol, SYMBOL_BID) :
            SymbolInfoDouble(_Symbol, SYMBOL_ASK);

        ObjectCreate(0, objName, OBJ_ARROW_THUMB_DOWN, 0, TimeCurrent(), price);
        ObjectSetInteger(0, objName, OBJPROP_COLOR, clrOrange);
        ObjectSetInteger(0, objName, OBJPROP_WIDTH, 3);
        ObjectSetString(0, objName, OBJPROP_TEXT,
                        StringFormat("REDUCE: %d winners + 1 loser = $%.2f", winningCount, netResult));

        // Close all winning positions
        for (i = 0; i < ArraySize(winningTickets); i++) {
            m_executor.ClosePosition(winningTickets[i]);
        }

        // Close max losing position
        m_executor.ClosePosition(maxLosingTicket);

        // Clean up pending orders if no positions left
        if (state.positions == 0) {
            m_executor.DeleteAllPendingOrders(dir);
        }
    }
};
